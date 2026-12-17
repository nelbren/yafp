"""Portable fixtures. Never invoke a real quit request."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/unix/resources"))
import swap
import swap_cli as cli


def reading(t=10, ins=10, outs=20, size=16384, level="1", old=None):
    vm = f"""Mach Virtual Memory Statistics: (page size of {size} bytes)
Pages free: 1.
Pages inactive: 2.
Pages speculative: 3.
Pages occupied by compressor: 512.
Pages stored in compressor: 999.
Pageins: 999999.
Pageouts: 999999.
Swapins: {ins}.
Swapouts: {outs}."""
    row = swap.parse(vm, "total = 0.015625T used = 8192M free = 8388608K (encrypted)",
                     16*1024**3, level)
    return swap.analyze(dict(row, time=t, wall=t), old or {})


class Samples(unittest.TestCase):
    def test_units_and_pages(self):
        for size in (4096, 16384):
            a = reading(size=size)
            self.assertEqual(cli.rates(a), "medición pendiente")
            self.assertEqual(a["compressed"], 512*size)
            self.assertEqual(a["resident"], a["ram"] - 6*size)
            self.assertEqual(a["free"], 8192*swap.MIB)
            self.assertEqual(a["total"], 16*1024**3)
            self.assertEqual(a["used"], 8*1024**3)
            b = reading(12.5, 650, 340, size, old=a)
            self.assertEqual(b["rates"], [256*size/swap.MIB, 128*size/swap.MIB])
            self.assertEqual(b["color"], 92)
            c = reading(17.5, 651, 340, size, old=b)
            self.assertEqual(c["color"], 93)
            d = reading(22.5, 651, 340, size, old=c)
            self.assertEqual(d["color"], 93)
            e = reading(27.5, 651, 340, size, old=d)
            self.assertEqual(e["color"], 92)
            self.assertIn("No se requiere intervención", cli.interpretation(e))

    def test_worker_history_and_watch(self):
        values = ["total = 8G used = 7G free = 1G", "1", "17179869184",
                  "page size of 4096 bytes\nSwapins: 2.\nSwapouts: 9."]
        with tempfile.TemporaryDirectory() as folder, patch.object(swap, "read", side_effect=values*3), \
                patch.object(swap.time, "monotonic", side_effect=[10, 15, 20]), \
                patch.object(swap.time, "time", side_effect=[100, 105, 110]):
            directory = Path(folder)
            initial = swap.sample(directory, worker=True)
            self.assertEqual(swap.worker_lines(initial), "- 16384\n7168 8192\nmac92")
            self.assertEqual(swap.sample(directory)["rates"], [0, 0])
            self.assertEqual(swap.sample(directory)["quiet"], 2)
        with patch.object(cli, "sample", return_value=initial), patch.object(cli, "diagnosis"), \
                patch.object(cli.time, "monotonic", side_effect=[10, 10.5]), \
                patch.object(cli.time, "sleep", side_effect=KeyboardInterrupt) as sleep:
            with self.assertRaises(KeyboardInterrupt):
                cli.main("yafp-swap", ".", "--watch")
            sleep.assert_called_once_with(4.5)

    def test_invalid(self):
        a = reading()
        for opts in (dict(t=10), dict(t=9), dict(t=131), dict(t=10.1),
                     dict(t=20, ins=0), dict(t=20, outs=1), dict(t=20, size=4096)):
            self.assertIsNone(reading(old=a, **opts)["rates"])
        self.assertIsNone(reading(15, old=dict(a, wall=-500))["rates"])
        self.assertIsNone(reading(15, old=dict(a, ins=None))["rates"])

    def test_missing_and_zero(self):
        a = swap.analyze(swap.parse("", "total = 0G used = 0M free = 0K", None, "4"), {})
        self.assertEqual(swap.worker_lines(a), "- -\n0 0\nmac91")
        self.assertEqual(cli.rates(a), "N/D")
        with tempfile.TemporaryDirectory() as folder, patch.object(swap, "read", return_value=""):
            row = swap.sample(Path(folder))
            self.assertEqual(swap.worker_lines(row), "- -\n- -\nmac90")
            self.assertIsNone(row["compressed"])
        self.assertEqual(reading(level="2")["color"], 93)

    def test_diagnostic_icons_and_colors(self):
        first = reading()
        recent = reading(15, 70, old=first)
        sustained = reading(20, 80, old=recent)
        quiet = reading(20, old=reading(15, old=first))
        with patch.object(cli, "frame") as frame, patch.dict(cli.os.environ, NO_COLOR=""), \
                patch.object(sys.stdout, "isatty", return_value=True):
            def report(row):
                cli.diagnosis(row)
                return "\n".join(frame.call_args[0][1])
            self.assertIn("\033[90m", report(first))
            self.assertIn("\033[96m0.188 MiB/s", report(recent))
            self.assertIn("\033[92m0.000 MiB/s", report(recent))
            self.assertIn("\033[93m", report(sustained))
            self.assertIn("\033[92mnormal", report(sustained))
            self.assertIn("\033[92m", report(quiet))
            self.assertIn("\033[91m", report(reading(level="4")))
            self.assertIn("\033[90mN/D", report(reading(level="")))
            with patch.dict(cli.os.environ, NO_COLOR="1"):
                plain = report(recent)
                self.assertNotIn("\033", plain)
                for icon in "":
                    self.assertIn(icon, plain)
                self.assertIn("Entrada a RAM", plain)
                self.assertIn("Salida a SWAP", plain)

    def test_resident_colors(self):
        with patch.object(sys.stdout, "isatty", return_value=True), patch.dict(cli.os.environ, NO_COLOR=""):
            for rss, color in ((299, 92), (300, 93), (799, 93), (800, 91)):
                text = cli.resident_columns(rss, 10000)
                self.assertTrue(text.startswith(f"\033[{color}m"))
                self.assertTrue(text.endswith(f"{rss/100:.2f}%\033[0m"))
            self.assertIn("N/D", cli.resident_columns(1, None))
            self.assertNotIn("\033", cli.resident_columns(1, 0))
            self.assertIn("\033[92m", cli.resident_columns(300, 20000))
            with patch.dict(cli.os.environ, NO_COLOR="1"):
                self.assertNotIn("\033", cli.resident_columns(800, 10000))
            with patch.object(sys.stdout, "isatty", return_value=False):
                self.assertNotIn("\033", cli.resident_columns(800, 10000))

    def test_top_presentation(self):
        rows = {42: (1, 501, 8192, "/Applications/Test App")}
        with patch.object(cli, "processes", return_value=rows), patch.object(cli, "frame") as frame, \
                patch.object(cli, "physical_memory", return_value=102400), \
                patch.object(sys.stdout, "isatty", return_value=True), patch.dict(cli.os.environ, NO_COLOR=""):
            cli.top(10)
            header, data, note = frame.call_args[0][1]
            for icon in "":
                self.assertIn(icon, header)
            self.assertIn("\033[96m      42", data)
            self.assertIn("\033[91m", data)
            self.assertIn("\033[97mTest App", data)
            self.assertIn("\033[96m", note)
            with patch.dict(cli.os.environ, NO_COLOR="1"):
                cli.top(10)
                header, data, note = frame.call_args[0][1]
                self.assertNotIn("\033", header + data + note)
                self.assertEqual(header.index(""), data.index("Test App"))
                self.assertTrue(data.endswith("8.00%   Test App"))
            rows.clear()
            cli.top(10)
            self.assertIn("\033[93m", frame.call_args[0][1][1])

    @patch.object(cli, "read", return_value="9 1 501 999 App A\n2 1 501 10000 /bin/B\n1 0 0 8 C")
    def test_top(self, probe):
        self.assertEqual(cli.ranking(cli.processes(), 2), [2, 9])
        self.assertEqual(probe.call_args[0][-1], "pid=,ppid=,uid=,rss=,comm=")
        with patch.object(cli, "frame") as frame, patch.object(sys.stdout, "isatty", return_value=False), \
                patch.object(cli, "physical_memory", return_value=1024**3):
            cli.main("yafp-swap-top", ".", "-n", "1")
            lines = frame.call_args[0][1]
            self.assertEqual(len(lines), 3)
            self.assertTrue(lines[1].endswith(" B"))
        for n in ("0", "-2", "2.3"):
            with patch("sys.stderr", StringIO()), self.assertRaises(SystemExit):
                cli.main("yafp-swap-top", ".", "-n", n)


def app(pid, name):
    path = f"/Applications/{name}.app"
    return dict(pid=pid, bundle="org." + name, path=path,
                exe=path + "/Contents/MacOS/" + name, launch=123.25)


class Quit(unittest.TestCase):
    def setUp(self):
        self.target = app(12, "Editor")
        self.host = app(10, "Terminal")
        self.rows = {10: (1, 501, 40, self.host["exe"]), 11: (10, 501, 50, "zsh"),
                     12: (1, 501, 60, self.target["exe"]),
                     13: (12, 501, 30, self.target["path"] + "/Contents/Helper"),
                     14: (12, 501, 120, "/unrelated"),
                     15: (1, 502, 100, app(15, "Other")["exe"])}

    def test_host_owner_and_helpers(self):
        apps = [self.host, self.target, app(15, "Other")]
        self.assertEqual(cli.candidates(apps, self.rows, 501, 11), [(self.target, 90)])
        self.assertFalse(cli.candidates(apps, self.rows, 501, 99))
        self.assertFalse(cli.candidates(apps[1:], self.rows, 501, 11))
        self.assertFalse(cli.candidates(apps, self.rows, 0, 11))

    def simulate(self, dry=False, tty=True, answers=(), changed=None, result="denied"):
        before = reading()
        after = reading(15, old=before)
        output = StringIO()
        choices = [(self.target, 90)]
        again = [(changed, 90)] if changed else choices
        with redirect_stdout(output), patch.object(sys.stdin, "isatty", return_value=tty), \
                patch.object(output, "isatty", return_value=tty), \
                patch.object(cli, "frame") as frame, patch.object(cli, "read", return_value=result) as send, \
                patch.object(cli, "sample", side_effect=[before, after]), \
                patch.object(cli, "applications", side_effect=[choices, again]), \
                patch("builtins.input", side_effect=answers):
            cli.clean(None, dry)
        return output.getvalue(), send.call_count, frame.call_count

    def test_clean_colors(self):
        with patch.dict(cli.os.environ, NO_COLOR=""):
            text, sent, _ = self.simulate(dry=True)
            self.assertIn("\033[96m  Simulación", text)
            self.assertEqual(sent, 0)
            for outcome, marker in (("denied", "91m"), ("pending", "93m"), ("closed", "92m")):
                text, sent, _ = self.simulate(answers=["1", "s"], result=outcome)
                self.assertIn("\033[" + marker, text)
                self.assertEqual(sent, 1)
            with patch.object(sys.stdout, "isatty", return_value=True), patch.object(cli, "frame") as frame:
                cli.compare(reading(), dict(reading(), used=0, free=10*1024**3))
                report = "\n".join(frame.call_args[0][1])
                self.assertIn("\033[96m-8.00 GiB", report)
                self.assertIn("\033[95m+2.00 GiB", report)

    def test_decline(self):
        for answers in ([""], ["1", ""], ["1", "n"], ["2"]):
            self.assertEqual(self.simulate(answers=answers)[1], 0)
        for opts in (dict(tty=False), dict(dry=True)):
            text, sent, _ = self.simulate(**opts)
            self.assertIn("Simulación", text)
            self.assertEqual(sent, 0)

    def test_reuse(self):
        for update in (dict(pid=20), dict(launch=125), dict(bundle="org.Other"), dict(exe="other")):
            self.assertEqual(self.simulate(answers=["1", "s"], changed=dict(self.target, **update))[1], 0)

    @unittest.skipUnless(sys.platform == "darwin", "requires JavaScript for Automation")
    def test_appkit_bridge_with_fake_objects(self):
        # Replace the entry point entirely. No workspace lookup or real app.
        source = (cli.HERE / "apps.js").read_text()
        program = source[:source.index("function run(")] + source[source.index("function inspect("):]
        program += """
function run() {
    let calls = 0;
    const fake = {
        activationPolicy: 0, terminated: false, finishedLaunching: true,
        processIdentifier: 12, bundleIdentifier: $("org.Editor"),
        bundleURL: {path: $("/Applications/Editor.app")},
        executableURL: {path: $("/Applications/Editor.app/Contents/MacOS/Editor")},
        launchDate: {timeIntervalSince1970: 100},
        get terminate() { ++calls; return false; }
    };
    const apps = {count: 1, objectAtIndex: () => fake};
    const args = [JSON.stringify(identity(fake)), "501"];
    const denied = inspect(apps, args, () => "501");
    const ownerChanged = inspect(apps, args, () => "502");
    const reused = inspect(apps, args, () => {
        fake.launchDate.timeIntervalSince1970++;
        return "501";
    });
    fake.activationPolicy = 1;
    return [denied, ownerChanged, reused, calls, inspect(apps, [], null)].join(" ");
}
"""
        result = subprocess.check_output(["/usr/bin/osascript", "-l", "JavaScript", "-"],
                                         input=program, text=True)
        self.assertEqual(result.strip(), "denied changed changed 1 []")

    def test_results(self):
        for result, message in (("denied", "permisos"), ("pending", "Sigue abierta"),
                                ("closed", "salió"), ("", "permisos")):
            text, sent, frames = self.simulate(answers=["1", "s"], result=result)
            self.assertIn(message, text)
            self.assertEqual((sent, frames), (1, 3))


if __name__ == "__main__":
    unittest.main()

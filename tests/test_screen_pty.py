import errno
import os
import re
import select
import shlex
import signal
import struct
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

try:
    import fcntl
    import pty
    import shutil
    import termios
except ImportError:
    fcntl = pty = shutil = termios = None


ROOT = Path(__file__).resolve().parents[1]
RENDERER = ROOT / "scripts/unix/screen/render.py"


class ScreenPtyTests(unittest.TestCase):
    @unittest.skipIf(pty is None, "Unix shells are unavailable on this platform")
    def test_screen_shortcuts_delegate_to_their_views(self):
        context = shlex.quote(str(ROOT / "scripts/unix/screen/context.bash"))
        for shell, options in (("bash", ["--noprofile", "--norc"]), ("zsh", ["-df"])):
            if not shutil.which(shell):
                continue
            with self.subTest(shell=shell):
                output = subprocess.check_output(
                    [shell, *options, "-c", f"""
                        . {context}
                        yafp-screen() {{ printf '%s\\n' "$@"; }}
                        yafp-screen-ia
                        yafp-screen-codex
                        yafp-screen-antigravity
                        yafp-screen-git
                        yafp-screen-resources
                        yafp-screen-themes
                    """],
                    text=True, timeout=5,
                )
                self.assertEqual(output.splitlines(), ["ia", "codex", "antigravity", "git", "resources", "themes"])

    @unittest.skipIf(pty is None, "Unix shells are unavailable on this platform")
    def test_theme_list_frames_the_renderer_catalog(self):
        catalog = subprocess.check_output(["python3", str(RENDERER), "--list-themes"], text=True)
        for shell in ("bash", "zsh"):
            if not shutil.which(shell):
                continue
            with self.subTest(shell=shell):
                output = subprocess.check_output(
                    [shell, "-c", '. "$YAFP_ROOT/scripts/unix/screen/context.bash"; yafp-screen-themes'],
                    env={**os.environ, "YAFP_ROOT": str(ROOT), "COLUMNS": "80", "YAFP_SCREEN_BACKGROUND": "tron", "NO_COLOR": ""}, text=True,
                )
                rows = re.sub(r"\x1b\[[0-9;]*m", "", output).strip().splitlines()
                self.assertTrue(rows[0].startswith("┌") and rows[-1].endswith("┘"))
                self.assertIn(" yafp-screen-themes", rows[1])
                self.assertEqual(len(set(map(len, rows))), 1)
                self.assertEqual([row[1:-1].split()[-1] for row in rows[3:-1]], catalog.splitlines())
                self.assertEqual(output.count(""), 1)
                self.assertIn("    tron", "".join(rows))
                self.assertIn("\033[96m  tron", output)

    @unittest.skipIf(pty is None, "pseudo-terminals are unavailable on this platform")
    def test_screen_switches_quota_format_when_the_cached_sample_changes(self):
        self.check_quota_updates("codex", "0 ok 25 25 - 0\n", (
            ("Codex ⣄0s", "0 ok 24 24 - 0\n"),
            ("Codex 24% 0s", "0 ok 25 25 - 0\n"),
            ("Codex ⣄0s", None),
        ))

    @unittest.skipIf(pty is None, "pseudo-terminals are unavailable on this platform")
    def test_antigravity_screen_tracks_both_groups(self):
        self.check_quota_updates("antigravity", "ok 1\n25 0 25 -\n24 - - 24\n", (
            ("Gemini ⣄0s", "ok 2\n24 0 24 -\n90 - - 90\n"),
            ("Claude/GPT ⣿", None),
        ))

    @unittest.skipIf(pty is None, "pseudo-terminals are unavailable on this platform")
    def test_ia_screen_includes_codex_and_antigravity(self):
        self.check_quota_updates("antigravity", "ok 1\n25 0 25 -\n24 - - 24\n", (
            ("Codex OFF", None),
            ("Gemini ⣄0s", None),
            ("Claude/GPT 24%", None),
        ), view="ia")

    def check_quota_updates(self, provider, initial, updates, view=None):
        shells = [shell for shell in ("bash", "zsh") if shutil.which(shell)]
        for shell in shells:
            with self.subTest(shell=shell), tempfile.TemporaryDirectory() as directory:
                sample = Path(directory) / "sample"
                sample.write_text(initial)
                master, slave = pty.openpty()
                # Force the compact text view so the actual token is visible.
                fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 4, 24, 0, 0))
                script = f"""
                    YAFP_ROOT={shlex.quote(str(ROOT))}
                    . "$YAFP_ROOT/scripts/unix/codex/context.bash"
                    . "$YAFP_ROOT/scripts/unix/screen/context.bash"
                    . "$YAFP_ROOT/scripts/unix/antigravity/context.bash"
                    YAFP_ANTIGRAVITY_GROUP=all
                    YAFP_{provider.upper()}_CHECK_INTERVAL=300 YAFP_{provider.upper()}_ATTEMPT=$SECONDS
                    YAFP_{provider.upper()}_DIR={shlex.quote(directory)}
                    YAFP_{provider.upper()}_VALUE_STYLE=symbols YAFP_{provider.upper()}_PERCENT_AT_OR_BELOW=24
                    yafp_resources_context() {{ exit 99; }}
                    yafp-screen-{view or provider}
                """
                shell_options = ["--noprofile", "--norc"] if shell == "bash" else ["-df"]
                environment = {**os.environ, "TERM": "xterm-256color", "COLUMNS": "24", "LINES": "4"}

                try:
                    with subprocess.Popen(
                        [shell, *shell_options, "-c", script],
                        stdin=slave, stdout=slave, stderr=slave, env=environment,
                    ) as process:
                        output = bytearray()
                        try:
                            for expected, next_sample in updates:
                                output.clear()
                                deadline = time.monotonic() + 5
                                while expected.encode() not in output and time.monotonic() < deadline:
                                    ready, _, _ = select.select([master], [], [], 0.2)
                                    if ready:
                                        output.extend(os.read(master, 8192))
                                self.assertIn(expected.encode(), output)
                                if next_sample:
                                    replacement = sample.with_suffix(".new")
                                    replacement.write_text(next_sample)
                                    replacement.replace(sample)
                        finally:
                            if process.poll() is None:
                                process.kill()
                finally:
                    os.close(slave)
                    os.close(master)

    @unittest.skipIf(pty is None, "pseudo-terminals are unavailable on this platform")
    def test_resize_exit_keys_and_terminal_restoration(self):
        for key, expected_code in ((b"q", 0), (b"\x1b", 0), (b"\x03", 0)):
            with self.subTest(key=key):
                self._run_screen(key, expected_code)

    @unittest.skipIf(pty is None or shutil.which("bash") is None, "Bash PTY is unavailable")
    def test_bash_command_loads_and_renders_disabled_samples(self):
        self._run_installed_screen("bash", ["--noprofile", "--norc"])

    @unittest.skipIf(pty is None or shutil.which("zsh") is None, "zsh PTY is unavailable")
    def test_zsh_command_loads_and_renders_disabled_samples(self):
        self._run_installed_screen("zsh", ["-df"])

    @unittest.skipIf(pty is None, "requires Unix pseudo-terminal")
    def test_live_shine_advances_in_bash_and_zsh(self):
        for shell, options, mode in (("bash", ["--noprofile", "--norc"], "point"),
                                     ("zsh", ["-df"], "diagonal"),
                                     ("bash", ["--noprofile", "--norc"], "random"),
                                     ("zsh", ["-df"], "random")):
            if shutil.which(shell):
                with self.subTest(shell=shell, mode=mode):
                    self._run_installed_screen(shell, options, mode)

    @unittest.skipIf(pty is None or shutil.which("zsh") is None, "zsh PTY is unavailable")
    def test_tron_resource_refresh_is_silent_in_zsh(self):
        self._run_installed_screen("zsh", ["-df"], background="tron")

    @unittest.skipIf(pty is None, "Unix shells are unavailable on this platform")
    def test_layout_toggle_redraws_in_both_shells(self):
        for shell, options in (("bash", ["--noprofile", "--norc"]), ("zsh", ["-df"])):
            if shutil.which(shell):
                with self.subTest(shell=shell):
                    self._run_installed_screen(shell, options, toggle=True)

    def _run_installed_screen(self, shell, options, mode="off", background="off", toggle=False):
        with tempfile.TemporaryDirectory() as directory:
            install = Path(directory)
            entrypoint = install / f"yafp-ps1.{shell}"
            config = install / f"yafp-cfg.{shell}"
            # Bash finds its config next to the entrypoint. Copy the script
            # so neither shell can resolve it back to a developer checkout.
            shutil.copyfile(ROOT / entrypoint.name, entrypoint)
            config.write_text(
                (ROOT / f"{config.name}.example").read_text()
                + "\nYAFP_REPOS=0 YAFP_REMOTE_CHECK_INTERVAL=0 YAFP_STATS_ON_EXIT=0\n"
                + f"YAFP_SCREEN_SHINE={mode}\nYAFP_SCREEN_BACKGROUND={background}\n"
                + ("YAFP_SCREEN_BACKGROUND=matrix\nYAFP_SCREEN_MATRIX_COLOR=cyan\n"
                   "YAFP_SCREEN_MATRIX_DENSITY=medium\n" if mode == "random" else "")
            )
            for name in ("scripts", "themes"):
                (install / name).symlink_to(ROOT / name, target_is_directory=True)

            cols, rows = (18, 8) if mode == "off" and background == "off" else (80, 24)
            if toggle:
                cols, rows = 120, 40
            if background == "tron":
                # Leave visible lanes between the four full-height percentage tiles.
                cols = 180
            environment = {
                **os.environ, "YAFP_NO_INSTALL_HOOKS": "1", "TERM": "xterm-256color",
                "YAFP_CONFIG_FILE": str(config), "YAFP_METRICS_DISABLED": "1",
                "COLUMNS": str(cols), "LINES": str(rows),
            }
            environment.pop("NO_COLOR", None)
            script = f"source {shlex.quote(str(entrypoint))} && yafp-screen"
            if background == "tron":
                script = f"""source {shlex.quote(str(entrypoint))}
                    yafp_resources_context() {{
                        yafp_ctx_resource_state=ok
                        yafp_ctx_resource_tokens=(C1% R2% S3% D4%)
                        yafp_ctx_resource_colors=(92 92 92 92)
                    }}
                    yafp-screen-resources --fill"""
            if toggle:
                script = f"source {shlex.quote(str(entrypoint))} && YAFP_SCREEN_LAYOUT=fill yafp-screen-resources --center"
            pid, master = pty.fork()
            if pid == 0:
                fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, 0, 0))
                os.execvpe(shell, [shell, *options, "-ic", script], environment)

            output = bytearray()
            reaped = False

            def read_until(expected):
                deadline = time.monotonic() + 8
                while expected not in output and time.monotonic() < deadline:
                    ready, _, _ = select.select([master], [], [], 0.2)
                    if not ready:
                        continue
                    try:
                        chunk = os.read(master, 8192)
                    except OSError as error:
                        if error.errno != errno.EIO:  # Linux reports EIO on PTY EOF.
                            raise
                        break
                    if not chunk:
                        break
                    output.extend(chunk)
                self.assertIn(expected, output)

            try:
                read_until(b"?1049h")
                if toggle:
                    for key, full in ((b"", False), (b"f", True), (b"f", False)):
                        if key:
                            output.clear()
                            os.write(master, key)
                        read_until(b"\x1b[J")
                        if key:
                            read_until(b"\x1b[40;116H\x1b[0mfill" if full else b"\x1b[40;114H\x1b[0mcenter")
                        else:
                            self.assertNotIn(b"center", output)
                        self.assertEqual(b"\x1b[39;1H" in output, full)
                        self.assertIn("█".encode(), output)
                    output.clear()
                    os.write(master, b"b")
                    read_until("off · center".encode())
                    output.clear()
                    os.write(master, b"f")
                    read_until("off · fill".encode())
                    start = time.monotonic()
                    output.clear()
                    read_until(b"\x1b[40;117H\x1b[0moff")
                    self.assertGreaterEqual(time.monotonic() - start, 2.8)
                    self.assertLess(time.monotonic() - start, 4.5)
                elif background == "tron":
                    read_until("◆".encode())
                    output.clear()
                    # A full repaint marks the next resource sample.
                    read_until(b"\x1b[H")
                    self.assertNotIn(b"i=3", output)
                    os.write(master, b"b")
                    read_until(b"\x1b[0mtron")
                    os.write(master, b"B")
                    output.clear()
                    read_until(b"\x1b[H")
                    read_until(b"\x1b[J")
                    read_until("◆".encode())
                    self.assertNotIn(b"\x1b[0mtron", output)
                elif mode == "off":
                    for expected in (b"Codex OFF", b"CPU OFF", b"RAM OFF", b"SWAP OFF", b"DISK OFF"):
                        read_until(expected)
                else:
                    if mode == "random":
                        read_until(b"\x1b[36m")
                    read_until(b"\x1b[97m")
                    output.clear()
                    read_until(b"\x1b[97m")
                os.write(master, b"q")
                read_until(b"?1049l")
                deadline = time.monotonic() + 5
                while time.monotonic() < deadline:
                    exited, status = os.waitpid(pid, os.WNOHANG)
                    if exited:
                        reaped = True
                        self.assertEqual(os.waitstatus_to_exitcode(status), 0)
                        break
                    time.sleep(0.02)
                self.assertTrue(reaped, "shell did not exit after restoring the screen")
            finally:
                os.close(master)
                if not reaped:
                    try:
                        os.kill(pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    os.waitpid(pid, 0)

    def _run_screen(self, exit_key, expected_code):
        master, slave = pty.openpty()
        original = termios.tcgetattr(slave)
        pid = os.fork()
        if pid == 0:
            os.setsid()
            fcntl.ioctl(slave, termios.TIOCSCTTY, 0)
            os.dup2(slave, 0)
            os.dup2(slave, 1)
            os.dup2(slave, 2)
            executable = shutil.which(os.environ.get("PYTHON", "python3"))
            os.execv(executable, [
                executable, str(RENDERER), "--view", "all",
                "--codex", "֍⣄3d4h", "--resources", "⣀", "▦⣶", "⡀", "⣷",
            ])
        output = bytearray()
        try:
            fcntl.ioctl(master, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 120, 0, 0))
            deadline = time.monotonic() + 5
            while (b"?1049h" not in output or b"\x1b[H" not in output) and time.monotonic() < deadline:
                ready, _, _ = select.select([master], [], [], 0.2)
                if ready:
                    output.extend(os.read(master, 8192))
            self.assertIn(b"?1049h", output)
            initial_frame = bytes(output).split(b"\x1b[H", 1)[1]
            fcntl.ioctl(master, termios.TIOCSWINSZ, struct.pack("HHHH", 10, 20, 0, 0))
            deadline = time.monotonic() + 3
            while bytes(output).count(b"\x1b[H") < 2 and time.monotonic() < deadline:
                ready, _, _ = select.select([master], [], [], 0.2)
                if ready:
                    output.extend(os.read(master, 8192))
            resized_frame = bytes(output).split(b"\x1b[H", 2)[2]
            self.assertNotEqual(initial_frame, resized_frame)
            os.write(master, exit_key)
            deadline = time.monotonic() + 5
            while b"?1049l" not in output and time.monotonic() < deadline:
                ready, _, _ = select.select([master], [], [], 0.2)
                if not ready:
                    continue
                try:
                    output.extend(os.read(master, 8192))
                except OSError:
                    break
            self.assertIn(b"?1049l", output)
            self.assertIn(b"\x1b[0m", output)
            restored = termios.tcgetattr(slave)
            mode_bits = termios.ECHO | termios.ICANON
            self.assertEqual(original[3] & mode_bits, restored[3] & mode_bits)
            _, status = os.waitpid(pid, 0)
            self.assertEqual(os.waitstatus_to_exitcode(status), expected_code)
        finally:
            os.close(slave)
            os.close(master)


if __name__ == "__main__":
    unittest.main()

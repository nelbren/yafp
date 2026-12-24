import importlib.util
import io
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True
SPEC = importlib.util.spec_from_file_location(
    "yafp_screen_renderer", ROOT / "scripts/unix/screen/render.py"
)
RENDER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RENDER)


class ScreenRendererTests(unittest.TestCase):
    def test_corner_label_combines_background_and_layout_without_wrapping(self):
        size = os.terminal_size((80, 24))
        self.assertEqual(RENDER.corner_label(size), "")
        self.assertEqual(RENDER.corner_label(size, "tron"), "\x1b[24;76H\x1b[0mtron")
        self.assertEqual(RENDER.corner_label(size, "tron", "fill"), "\x1b[24;69H\x1b[0mtron · fill")
        self.assertEqual(RENDER.corner_label(os.terminal_size((7, 3)), "tron", "center"),
                         "\x1b[3;1H\x1b[0mcenter")
        self.assertEqual(RENDER.corner_label(os.terminal_size((1, 3)), "", "fill"), "")

    def test_layout_expires_independently_of_background_and_animation(self):
        size = os.terminal_size((80, 24))
        for name in ("", "tron"):
            for count in (1, 10):
                frames = ["frame"] * count
                deadline = RENDER.timed_layout(frames, size, name, "center", 0, 10)
                self.assertEqual(float(deadline), 13)
                self.assertTrue(frames[0].endswith("center"))
                frames = ["frame"] * count
                self.assertEqual(RENDER.timed_layout(frames, size, name, "fill", 13, 12.5), "off")
                self.assertTrue(frames[0].endswith("fill"))
                self.assertEqual(frames[5].split("\x1b[2K")[-1], RENDER.corner_label(size, name))
                frames = ["frame"]
                self.assertEqual(RENDER.timed_layout(frames, size, name, "fill", 13, 13), "off")
                self.assertEqual(frames, ["frame" + RENDER.corner_label(size, name)])

    def test_layout_modes_across_views(self):
        from argparse import Namespace
        args = Namespace(codex="֍20%", antigravity=[("✦80%", "92")],
                         resources=["⣀", "⣶", "⡀", "⣷"])
        with patch.object(RENDER, "git_sample", return_value=(12, 1, 0, 0, 0, 0)):
            for view in ("all", "ia", "codex", "antigravity", "resources", "git"):
                args.view = view
                for cols, lines in ((680, 24), (90, 66), (18, 4)):
                    with self.subTest(view=view, cols=cols):
                        size = os.terminal_size((cols, lines))
                        args.layout = "center"
                        centered = RENDER.sample_art(args, size, (None,) * 5)
                        args.layout = "fill"
                        expanded = RENDER.sample_art(args, size, (None,) * 5)
                        for art in (centered, expanded):
                            self.assertLess(len(art), lines)
                            self.assertLess(max(map(len, art)), cols)
                        if cols == 680:
                            self.assertTrue(any(row.startswith("█") for row in expanded))
                            self.assertLess(max(map(len, centered)), cols - 1)
                            left = min(len(r) - len(r.lstrip()) for r in centered if r.strip())
                            self.assertLessEqual(abs(left - (cols - max(map(len, centered)))), 2)
                        if lines == 66:
                            self.assertTrue(centered[0] == "" and expanded[0] != "")

    def test_layout_option_overrides_environment(self):
        command = [sys.executable, SPEC.origin, "--view", "resources", "--plain",
                   "--columns", "90", "--lines", "60"]

        def render(setting, *flags):
            env = {**os.environ, "NO_COLOR": "", "PYTHONIOENCODING": "utf-8", "YAFP_SCREEN_LAYOUT": setting}
            return subprocess.check_output(command + list(flags), env=env)

        center = render("center")
        fill = render("fill")
        self.assertNotEqual(center, fill)
        self.assertEqual(render("invalid"), center)
        self.assertEqual(render("fill", "--center"), center)
        self.assertEqual(render("center", "--fill"), fill)

    def test_dashboard_fills_each_row_and_resizes(self):
        from argparse import Namespace
        args = Namespace(layout="fill", view="all", codex="֍⣀3d1h",
                         resources=["⣀", "▦⣦", "⡀", "⣶"])
        for groups in ([], [("✦⣿4h57m", "92")], [("✦80%", "92"), ("🤖25%", "93")]):
            args.antigravity = groups
            for sample in (None, (129, 0, 0, 0, 0, 0), (129, 38, 8, 1, 0, 0)):
                count = 2 + bool(groups) + (sample is not None)
                for cols, lines in ((80, 24), (160, 50), (1024, 136), (80, 24)):
                    with self.subTest(cols=cols, groups=groups, sample=sample):
                        with patch.object(RENDER, "git_sample", return_value=sample) as git:
                            art = RENDER.sample_art(args, os.terminal_size((cols, lines)), (None,) * 5)
                        git.assert_called_once_with()
                        self.assertEqual(len(art), lines - 1)
                        for i in range(count):
                            band = art[i * lines // count:(i + 1) * lines // count - 1]
                            self.assertEqual(max(map(len, band)), cols - 1)
                            self.assertTrue(any(row.startswith("█") for row in band))
                            self.assertNotIn("\033", "".join(band))
                            if i:
                                self.assertEqual(art[i * lines // count - 1], "")

    def test_ia_only_uses_quota_panels(self):
        from argparse import Namespace
        args = Namespace(view="ia", codex="֍20%", antigravity=[("✦80%", "92"), ("🤖35%", "93")])
        with patch.object(RENDER, "git_sample", side_effect=AssertionError):
            for cols, lines in ((24, 4), (80, 24), (512, 68), (1024, 136)):
                rows = RENDER.sample_art(args, os.terminal_size((cols, lines)), (91,) * 5)
                text = "\n".join(rows)
                self.assertLess(len(rows), lines)
                self.assertTrue(all(len(re.sub(r"\033\[[0-9;]*m", "", row)) < cols for row in rows))
                self.assertLess(text.index("\033[91m"), text.index("\033[92m"))
                self.assertIn("\033[93m", text)
                if lines == 4:
                    for label in ("Codex 20%", "Gemini 80%", "Claude/GPT 35%"):
                        self.assertIn(label, text)
                else:
                    self.assertIn("█", text)
                    self.assertNotIn("Gemini", text)
            args.codex = "֍OFF"
            args.antigravity = []
            rows = RENDER.sample_art(args, os.terminal_size((80, 24)), (None,) * 5)
            self.assertEqual([row.strip() for row in rows if row.strip()], ["Codex OFF", "Antigravity OFF"])
            self.assertEqual(RENDER.MATRIX_WORDS["ia"], ("CODEX", "ANTIGRAVITY"))

    def test_ia_uses_equal_full_width_rows_after_resize(self):
        groups = [("✦⣿4h57m", "92"), ("🤖35%", "93")]
        for cols, lines in ((1024, 136), (80, 24), (160, 50), (512, 68)):
            for count in (1, 2):
                with self.subTest(cols=cols, lines=lines, groups=count):
                    rows = RENDER.compose_ia("֍⣀3d1h", groups[:count], cols, lines, (None,) * 5)
                    bands = "\n".join(rows).strip("\n").split("\n\n")
                    self.assertEqual(len(bands), count + 1)
                    for band in bands:
                        self.assertEqual(len(band.splitlines()), lines // (count + 1) - 1)
                        self.assertEqual(max(map(len, band.splitlines())), cols - 1)
                        self.assertEqual(set(band) - set("\n "), {"█"})
                    self.assertLess(len(rows), lines)

    def test_ia_switches_to_text_together(self):
        rows = RENDER.compose_ia("֍20%", [("✦100% 4h57m", "92")], 32, 24, (None,) * 5)
        self.assertEqual([row.strip() for row in rows if row.strip()],
                         ["Codex 20%", "Gemini 100% 4h57m"])

    def test_antigravity_dashboard_and_dedicated_layout(self):
        from argparse import Namespace
        args = Namespace(view="all", codex="֍75%", resources=["OFF"] * 4,
                         antigravity=[("✦80% 1h2m", "92"), ("🤖20%", "91")])
        colors = (93, 90, 90, 90, 90)
        with patch.object(RENDER, "git_sample", return_value=None):
            art = RENDER.sample_art(args, os.terminal_size((110, 24)), colors)
            start = next(i for i, row in enumerate(art) if "█" in row)
            for row in art[start:start + 5]:
                self.assertIn("\033[92m", row)
                self.assertIn("\033[91m", row)
                self.assertIn("█", row)
            self.assertIn("\033[93m", "".join(art[start + 5:]))
            for view in ("all", "antigravity"):
                args.view = view
                for cols, lines in ((24, 4), (40, 16), (110, 24), (160, 50)):
                    rows = RENDER.sample_art(args, os.terminal_size((cols, lines)), (None,) * 5)
                    self.assertLess(len(rows), lines)
                    self.assertTrue(all(len(row) < cols for row in rows))
                    self.assertNotIn("\033", "".join(rows))
                    text = "".join(rows)
                    if cols >= 110:
                        self.assertIn("█", text)
                        for caption in ("Antigravity", "Gemini", "Claude/GPT", "1h2m"):
                            self.assertNotIn(caption, text)
                    else:
                        self.assertIn("Gemini 80% 1h2m", text)
                        self.assertIn("Claude/GPT 20%", text)
        args.antigravity = []
        with patch.object(RENDER, "git_sample", side_effect=AssertionError):
            rows = RENDER.sample_art(args, os.terminal_size((80, 24)), colors)
            self.assertIn("Antigravity OFF", "".join(rows))
            self.assertIn("YAFP_ANTIGRAVITY_CHECK_INTERVAL", "".join(rows))

    def test_antigravity_fullscreen_scales_with_terminal(self):
        from argparse import Namespace
        args = Namespace(layout="fill", view="antigravity", antigravity=[("✦⣿4h2m", "92")])
        for cols, lines in ((1024, 136), (512, 68), (1024, 136)):
            art = RENDER.sample_art(args, os.terminal_size((cols, lines)), (None,) * 5)
            ink = [row for row in art if row.strip()]
            width = max(len(row.strip()) for row in ink)
            self.assertGreater(width, cols * .90)
            self.assertGreater(len(ink), lines * .70)
            self.assertLessEqual(abs(2 * art.index(ink[0]) + len(ink) - lines), 1)
            self.assertLess(max(map(len, art)), cols)
            self.assertLess(len(art), lines)
            self.assertNotIn("Gemini", "".join(art))

    def test_antigravity_two_groups_choose_larger_layout(self):
        groups = [("✦⣿4h2m", "92"), ("🤖20%", "91")]
        for cols, lines, stacked in ((512, 40, False), (256, 80, True)):
            rows = RENDER.antigravity_panel(groups, cols, lines - 1, True, fullscreen=True)
            self.assertEqual("" in rows, stacked)
            self.assertIn("\033[92m", "".join(rows))
            self.assertIn("\033[91m", "".join(rows))
            self.assertLess(len(rows), lines)
            for row in rows:
                self.assertLess(len(re.sub(r"\033\[[0-9;]*m", "", row)), cols)

    def test_antigravity_countdown_without_caption(self):
        groups = [("✦⣿4h59m", "92")]
        pixels = RENDER.tile("⣿4h59m", "Gemini")
        cols = len(pixels[0]) + 1
        self.assertEqual(RENDER.antigravity_panel(groups, cols, 5, False),
                         [row.rstrip() for row in pixels])
        for width, height in ((cols - 1, 5), (cols, 4)):
            compact = RENDER.antigravity_panel(groups, width, height, False)
            self.assertEqual(compact[0].strip(), "Antigravity Gemini ⣿4h59m")

    def test_live_git_screen_from_a_worktree(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            env = {**os.environ, "NO_COLOR": "1", "GIT_CONFIG_GLOBAL": os.devnull,
                   "GIT_CONFIG_NOSYSTEM": "1", "GIT_CEILING_DIRECTORIES": str(root.parent)}

            def git(*args):
                subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.org",
                                *args], cwd=root, env=env, capture_output=True, check=True)

            def screen(path=root, view="git", **overrides):
                output = subprocess.check_output(
                    [sys.executable, SPEC.origin, "--view", view, "--plain", "--columns", "40",
                     "--lines", "4"], cwd=path, env={**env, **overrides}, text=True,
                )
                return [row.strip() for row in output.splitlines() if row.strip()]

            self.assertEqual(screen(), [" ✕"])
            outside = screen(view="all")
            self.assertFalse(any("Git" in row or "" in row for row in outside))
            git("init")
            self.assertEqual(screen(view="all")[-1], " 0")
            self.assertEqual(screen(), [" 0"])
            color_env = env.copy()
            color_env.pop("NO_COLOR")
            for view in ("git", "all"):
                output = subprocess.check_output(
                    [sys.executable, SPEC.origin, "--view", view, "--plain", "--columns", "40",
                     "--lines", "4"], cwd=root, env=color_env, text=True,
                )
                self.assertIn("\x1b[92m 0\x1b[0m", output)
            for name in ("edit", "remove", "rename"):
                (root / name).write_text(name)
            git("add", ".")
            self.assertEqual(screen(), [" 0", "3"])
            git("commit", "-m", "first")
            git("commit", "--allow-empty", "-m", "second")
            self.assertEqual(screen(), [" 2"])
            with tempfile.TemporaryDirectory() as remote:
                git("init", "--bare", remote)
                git("remote", "add", "origin", remote)
                git("push", "-u", "origin", "HEAD")
                for _ in range(2):
                    git("commit", "--allow-empty", "-m", "local")
                self.assertEqual(screen(), [" 4", "⇡2"])
                self.assertEqual(screen(view="all")[-1], " 4  ⇡2")
                git("push", "origin", "HEAD")
                self.assertEqual(screen(), [" 4"])
                self.assertEqual(screen(view="all")[-1], " 4")
                # Rewind only the test branch, retaining the upstream tip.
                git("checkout", "-b", "pending-pull", "--track", "@{upstream}")
                git("reset", "--keep", "HEAD~2")
                self.assertEqual(screen(), [" 2", "⇣2"])
                self.assertEqual(screen(view="all")[-1], " 2  ⇣2")
                git("commit", "--allow-empty", "-m", "diverged")
                self.assertEqual(screen(), [" 3", "⇡1  ⇣2"])
                self.assertEqual(screen(view="all")[-1], " 3  ⇡1  ⇣2")
                git("pull", "--no-rebase", "--no-edit")
                self.assertNotIn("⇣", "".join(screen()))
                self.assertNotIn("⇣", "".join(screen(view="all")))
                git("checkout", "-")
            git("checkout", "--detach", "HEAD~3")
            git("mv", "rename", "renamed")
            (root / "edit").write_text("staged")
            git("add", "edit")
            (root / "edit").write_text("edited again")
            git("rm", "remove")
            subdir = root / "new files"
            subdir.mkdir()
            (subdir / "one").touch()
            (subdir / "two").touch()
            self.assertEqual(screen(subdir), [" 1", "2  2  1"])
            self.assertEqual(screen(subdir, view="all")[-1], " 1  2  2  1")
            self.assertEqual(screen(subdir, view="all", PATH=""), outside)
            output = subprocess.check_output(
                [sys.executable, SPEC.origin, "--plain", "--fill", "--columns", "100", "--lines", "24"],
                cwd=subdir, env=env, text=True,
            )
            footer = output.splitlines()[-7:]
            self.assertEqual(max(map(len, footer)), 99)
            self.assertEqual(footer, RENDER.dashboard_band(
                [(RENDER.tile(text), None) for text in ("1", "2", "2", "1")], 99, 7))
            self.assertEqual(screen(PATH=""), [" ✕"])

    def test_git_file_counters_match_prompt_colors(self):
        sample = (122, 5, 2, 1, 0, 0)
        self.assertEqual(RENDER.git_counters(sample, True),
                         [("5", "93"), ("2", "96"), ("1", "91")])

    def test_unavailable_git_fork_has_a_red_cross_in_its_lower_right_corner(self):
        colored = RENDER.compose_git(None, 11, 12, True)
        plain = RENDER.compose_git(None, 11, 12, False)
        self.assertEqual([re.sub(r"\x1b\[\d+m", "", row).rstrip() for row in colored], plain)
        self.assertIn("\x1b[90m", colored[0])
        self.assertTrue(all("\x1b[91m" not in row for row in colored[:-5]))
        self.assertTrue(all("\x1b[91m" in row for row in colored[-5:]))
        self.assertEqual([row.ljust(10)[5:] for row in plain[-5:]],
                         ["█   █", " █ █ ", "  █  ", " █ █ ", "█   █"])

    def test_git_art_centers_the_fork_and_count_with_optional_footer(self):
        for cols, lines in ((80, 24), (140, 44)):
            art = RENDER.compose_git((246, 0, 0, 0, 0, 0), cols, lines, False)
            pixels = [(x, y) for y, row in enumerate(art) for x, c in enumerate(row) if c == "█"]
            xs, ys = zip(*pixels)
            self.assertLessEqual(abs(min(xs) - (cols - 1 - max(xs))), 1)
            self.assertLessEqual(abs(min(ys) - (lines - 1 - max(ys))), 1)
        art = RENDER.compose_git((246, 0, 12, 0, 0, 0), 80, 24, False)
        self.assertIn("█", "".join(art))
        self.assertEqual(art[-11:], RENDER.dashboard_band([(RENDER.tile("12"), None)], 79, 11))
        modified = RENDER.compose_git((126, 12, 0, 0, 0, 0), 80, 24, False)
        self.assertEqual(modified[-11:], RENDER.dashboard_band([(RENDER.tile("12"), None)], 79, 11))
        compact = RENDER.compose_git((126, 12, 0, 0, 0, 0), 40, 4, False)
        self.assertEqual(compact[-1].strip(), "12")
        self.assertNotIn("", "".join(art))
        self.assertNotIn("", "".join(art))
        frames = RENDER.matrix_frames(art, ["frame"], 80, 24, 0, text="labels", view="git")
        self.assertTrue(frames)

    def test_themed_backgrounds_preserve_art_and_animate_in_each_view(self):
        with patch.dict(RENDER.os.environ, clear=True):
            for view in ("all", "codex", "resources"):
                art = RENDER.compose(view, "֍⣶3d4h", ("⣀", "⣶", "⡀", "⣷"), 120, 32)
                protected = RENDER.matrix_margins(art)
                base = RENDER.shine_frames(art, "point", 85)
                scenes = set()
                for name in RENDER.SCENES:
                    with self.subTest(view=view, name=name):
                        frames = RENDER.scene_frames(name, art, base, 120, 32, 85, view)
                        self.assertEqual(len(frames), 10)
                        scenes.add(tuple(frames))
                        # Full-window glyphs can obscure a scene for part of its cycle.
                        self.assertTrue(any("H" in frame[len(fg):] for fg, frame in zip(base, frames)))
                        for foreground, frame in zip(base, frames):
                            self.assertTrue(frame.startswith(foreground))
                            updates = re.findall(r"\x1b\[(\d+);(\d+)H", frame[len(foreground):])
                            if view != "resources":
                                self.assertTrue(updates)
                            for row, col in updates:
                                pos = int(row), int(col)
                                self.assertNotIn(pos, protected)
                                self.assertTrue(1 <= pos[0] < 32 and 1 <= pos[1] < 120)
                self.assertEqual(len(scenes), len(RENDER.SCENES))

    def test_random_background_cycles_through_every_scene(self):
        choices = {"matrix", *RENDER.SCENES}
        picks = [RENDER.active_background("random", 42, turn) for turn in range(len(choices))]
        self.assertEqual(set(picks), choices)
        self.assertEqual(RENDER.active_background("random", 42, len(choices)), picks[0])

    def test_themed_backgrounds_respect_static_modes(self):
        for name in RENDER.SCENES:
            base = ["frame"]
            self.assertEqual(RENDER.scene_frames(name, ["Codex 70%"], base, 20, 4, 0, "all"), base)
            with patch.dict(RENDER.os.environ, {"NO_COLOR": ""}):
                self.assertEqual(RENDER.scene_frames(name, ["█"], base, 80, 24, 0, "all"), base)

    def test_matrix_rain_preserves_holes_margins_and_shine(self):
        art = [""] * 4 + ["          \x1b[93m█████\x1b[0m"] + [
            "          \x1b[93m█   █\x1b[0m"] * 3 + ["          \x1b[93m█████\x1b[0m"]
        with patch.dict(RENDER.os.environ, clear=True):
            foreground = RENDER.shine_frames(art, "random", 0, ["", 0])
            records = RENDER.matrix_frames(art, foreground, 65, 24, 0)
            static = RENDER.shine_frames(art, "off", 0)
            rain_only = RENDER.matrix_frames(art, static, 65, 24, 0)
        self.assertEqual(len(records), 10)
        self.assertEqual(len(rain_only), 10)
        self.assertTrue(any("\x1b[92m" in frame for frame in rain_only))
        self.assertTrue(any("\x1b[32m" in frame for frame in rain_only))
        for index, (frame, shine) in enumerate(zip(records, foreground)):
            self.assertTrue(frame.startswith(shine))
            rain = frame[len(shine):]
            self.assertEqual(rain, rain_only[index][len(static[0]) if index == 0 else 0:])
            for row, col in re.findall(r"\x1b\[(\d+);(\d+)H", rain):
                y, x = int(row), int(col)
                self.assertTrue(1 <= y < 24 and 1 <= x < 65)
                self.assertFalse(4 <= y <= 10 and 9 <= x <= 17)
        self.assertTrue(any(re.search(r"H ", frame) for frame in rain_only[1:]))

    def test_matrix_density_color_and_fallbacks(self):
        args = (["█"], ["base"], 121, 40, 0)
        with patch.dict(RENDER.os.environ, clear=True):
            original = RENDER.matrix_frames(*args)
            self.assertEqual(original, RENDER.matrix_frames(*args, "low", "green"))
            self.assertEqual(original, RENDER.matrix_frames(*args, "unknown", "unknown"))
            lanes = []
            for density in ("low", "medium", "high"):
                batch = "".join(RENDER.matrix_frames(*args, density, "green"))
                lanes.append(len(set(re.findall(r"\x1b\[\d+;(\d+)H\x1b\[", batch))))
            self.assertLess(lanes[0], lanes[1])
            self.assertLess(lanes[1], lanes[2])
            for hue, head, trail in (("cyan", 96, 36), ("blue", 94, 34),
                                     ("magenta", 95, 35), ("yellow", 93, 33), ("red", 91, 31)):
                with self.subTest(hue=hue):
                    expected = [frame.replace("\x1b[92m", f"\x1b[{head}m")
                                .replace("\x1b[32m", f"\x1b[{trail}m") for frame in original]
                    self.assertEqual(expected, RENDER.matrix_frames(*args, "low", hue))

    def test_matrix_speed_scales_only_elapsed_rain_time(self):
        args = (["█"], ["base"], 121, 40)
        with patch.dict(RENDER.os.environ, clear=True):
            normal = RENDER.matrix_frames(*args, 12)
            self.assertEqual(normal, RENDER.matrix_frames(*args, 12, speed="unknown"))
            self.assertEqual(normal[0], RENDER.matrix_frames(*args, 24, speed="slow")[0])
            self.assertEqual(normal[0], RENDER.matrix_frames(*args, 6, speed="fast")[0])
            self.assertNotEqual(normal[0], RENDER.matrix_frames(*args, 12, speed="fast")[0])

    def test_matrix_labels_match_view_and_keep_word_order(self):
        vocabularies = {"codex": {"CODEX"}, "resources": {"CPU", "MEMORY", "SWAP", "DISK"},
                        "all": {"CODEX", "CPU", "MEMORY", "SWAP", "DISK"}}
        args = (["█"], ["base"], 121, 40)
        cell = re.compile(r"\x1b\[(\d+);(\d+)H\x1b\[(92|32)m(.)")
        with patch.dict(RENDER.os.environ, clear=True):
            original = RENDER.matrix_frames(*args, 0)
            for setting in ("random", "unknown"):
                self.assertEqual(original, RENDER.matrix_frames(*args, 0, text=setting))
            for view, words in vocabularies.items():
                seen = set()
                for step in (0, 10, 20):
                    frame = RENDER.matrix_frames(*args, step, text="labels", view=view)[0]
                    lanes = {}
                    for y, x, color, char in cell.findall(frame):
                        lanes.setdefault(x, []).append((int(y), color, char))
                    for lane in lanes.values():
                        lane.sort()
                        if lane[0][0] <= 2 or lane[-1][0] == 39:
                            continue  # Ignore partially clipped words.
                        self.assertEqual([c for _, c, _ in lane], ["32"] * (len(lane) - 1) + ["92"])
                        seen.add("".join(char for _, _, char in lane))
                self.assertEqual(seen, words)

    def test_matrix_respects_compact_text_and_no_color(self):
        base = ["static frame"]
        self.assertEqual(RENDER.matrix_frames(["CPU OFF"], base, 15, 4, 0), base)
        with patch.dict(RENDER.os.environ, {"NO_COLOR": ""}):
            self.assertEqual(RENDER.matrix_frames(["█"], base, 80, 24, 0), base)

    def test_matrix_ai_words_fall_in_every_view(self):
        args = (["█"], ["base"], 121, 40, 0)
        with patch.dict(RENDER.os.environ, clear=True):
            frames = RENDER.matrix_frames(*args, text="ai")
            for view in ("codex", "resources"):
                self.assertEqual(frames, RENDER.matrix_frames(*args, text="ai", view=view))
        lanes = {}
        for y, x, color, char in re.findall(r"\x1b\[(\d+);(\d+)H\x1b\[(92|32)m(.)", frames[0]):
            lanes.setdefault(x, []).append((int(y), color, char))
        words = set()
        for lane in lanes.values():
            lane.sort()
            if lane[0][0] <= 2 or lane[-1][0] == 39:
                continue
            self.assertEqual(lane[-1][1], "92")
            words.add("".join(char for _, _, char in lane))
        self.assertGreater(len(words), 1)
        self.assertTrue(words.issubset(RENDER.AI_WORDS))
        self.assertIn("TOKENS", RENDER.AI_WORDS)

    def test_point_moves_across_rows_and_restores_each_color(self):
        art = ["\x1b[91m██\x1b[0m", " \x1b[93m█\x1b[0m"]
        with patch.dict(RENDER.os.environ, clear=True):
            frames = RENDER.shine_frames(art, "point", 0)
            next_batch = RENDER.shine_frames(art, "point", len(frames))
        self.assertEqual(len(frames), 10)
        self.assertTrue(all(frame.count("\x1b[97m") == 1 for frame in frames))
        self.assertIn("\x1b[1;1H\x1b[91m█\x1b[1;2H\x1b[97m█", frames[1])
        self.assertIn("\x1b[2;2H\x1b[97m█", frames[2])
        self.assertIn("\x1b[2;2H\x1b[93m█", frames[3])
        self.assertIn("\x1b[1;2H\x1b[97m█", next_batch[0])

    def test_diagonal_highlights_only_ink_then_pauses(self):
        art = ["\x1b[92m███\x1b[0m", " \x1b[91m█ █\x1b[0m"]
        with patch.dict(RENDER.os.environ, clear=True):
            frames = RENDER.shine_frames(art, "diagonal", 0)
            self.assertEqual(len(RENDER.shine_frames(art, "off", 0)), 1)
            self.assertEqual(len(RENDER.shine_frames(["CPU OFF"], "point", 0)), 1)
        self.assertIn("\x1b[1;1H\x1b[97m█\x1b[2;2H\x1b[97m█", frames[0])
        self.assertIn("\x1b[2;2H\x1b[91m█", frames[1])
        self.assertEqual(frames[1].count("\x1b[97m"), 1)
        self.assertTrue(all("\x1b[97m" not in frame for frame in frames[3:]))
        with patch.dict(RENDER.os.environ, {"NO_COLOR": ""}):
            self.assertEqual(len(RENDER.shine_frames(art, "diagonal", 0)), 1)

    def test_stripe_orientation_and_travel(self):
        art = ["██", "██"]
        expected = {
            "diagonal-45": [["11"], ["12", "21"], ["22"]],
            "diagonal-135": [["21"], ["11", "22"], ["12"]],
            "vertical-right": [["11", "21"], ["12", "22"]],
            "vertical-left": [["12", "22"], ["11", "21"]],
            "horizontal-down": [["11", "12"], ["21", "22"]],
            "horizontal-up": [["21", "22"], ["11", "12"]],
        }
        with patch.dict(RENDER.os.environ, clear=True):
            for mode, sweep in expected.items():
                with self.subTest(mode=mode):
                    frames = RENDER.shine_frames(art, mode, 0)
                    positions = [
                        [y + x for y, x in re.findall(r"\x1b\[(\d+);(\d+)H\x1b\[97m█", frame)]
                        for frame in frames
                    ]
                    self.assertEqual(positions, sweep + [[]] * (len(frames) - len(sweep)))
            self.assertEqual(RENDER.shine_frames(art, "diagonal", 0),
                             RENDER.shine_frames(art, "diagonal-135", 0))

    def test_random_finishes_sweep_and_pause_across_batches(self):
        art = ["██", "██"]
        state = ["", 0]
        with patch.dict(RENDER.os.environ, clear=True), patch.object(
            RENDER.random, "choice", side_effect=["vertical-right", "horizontal-up"]
        ) as choose:
            first = RENDER.shine_frames(art, "random", 0, state)
            self.assertEqual(first, RENDER.shine_frames(art, "vertical-right", 0))
            self.assertEqual(state, ["vertical-right", 10])
            second = RENDER.shine_frames(art, "random", 10, state)
            self.assertTrue(all("\x1b[97m" not in frame for frame in second[:2]))
            self.assertIn("\x1b[2;1H\x1b[97m█", second[2])
            self.assertEqual(state, ["horizontal-up", 8])
            options = set(RENDER.SHINE_SWEEPS) - {"diagonal"}
            self.assertEqual(set(choose.call_args_list[0][0][0]), options)
            self.assertEqual(set(choose.call_args_list[1][0][0]), options - {"vertical-right"})

    def test_single_console_frame(self):
        output = io.StringIO()
        with patch.object(sys, "argv", ["render.py", "--frame", "--columns", "80",
                                        "--lines", "24"]), patch.object(sys, "stdout", output), \
                patch.object(sys.stdin, "isatty", return_value=True), \
                patch.object(output, "isatty", return_value=True):
            self.assertEqual(RENDER.main(), 0)
        frame = output.getvalue()
        self.assertTrue(frame.startswith("\x1b[H\x1b[2K"))
        self.assertIn("█", frame)
        self.assertTrue(frame.endswith("\x1b[J"))
        self.assertLess(frame.count("\n"), 24)

    def test_braille_cells_use_bottom_row_positions(self):
        expected = {
            "⡀": ("  ", "  ", "  ", "█ "),
            "⣀": ("  ", "  ", "  ", "██"),
            "⣄": ("  ", "  ", "█ ", "██"),
            "⣤": ("  ", "  ", "██", "██"),
            "⣦": ("  ", "█ ", "██", "██"),
            "⣶": ("  ", "██", "██", "██"),
            "⣷": ("█ ", "██", "██", "██"),
            "⣿": ("██", "██", "██", "██"),
        }
        self.assertEqual({char: RENDER.braille(char) for char in expected}, expected)

    def test_three_views(self):
        values = ("⣀", "▦⣶", "⡀", "⣷")
        resources = RENDER.compose("resources", "֍⣄3d4h", values, 120, 40)
        codex = RENDER.compose("codex", "֍⣄3d4h", values, 120, 40)
        combined = RENDER.compose("all", "֍⣄3d4h", values, 120, 40)
        self.assertNotEqual(resources, codex)
        self.assertNotEqual(combined, resources)

    def test_block_pixels_use_single_cells_and_stay_centered(self):
        art = RENDER.compose("all", "֍⣄3d4h", ("⣀", "▦⣶", "⡀", "⣷"), 120, 40)
        self.assertTrue(all(len(line) < 120 for line in art))
        self.assertTrue(all(line.startswith(" ") for line in art if line))

    def test_hourglass_precedes_countdown_in_both_pixel_fonts(self):
        small = RENDER.glyph_tiles(" 3")
        self.assertFalse(any(row.strip() for row in small[0]))
        self.assertEqual(small[1], ("█████", "█ █ █", "  █  ", " █ █ ", "█████"))
        large = RENDER.codex_detail_tiles(" 3")
        self.assertFalse(any(row.strip() for row in large[1]))
        self.assertEqual(large[2][1], "███████")
        self.assertEqual(large[2][6], "   █   ")
        self.assertEqual(large[2][11], "███████")

    def test_countdown_uses_pixelfont_and_keeps_columns_at_each_scale(self):
        expected_three = ("█████", "    █", " ████", "    █", "█████")
        expected_four = ("█   █", "█   █", "█████", "    █", "    █")
        for wide, tall, columns, lines in ((1, 1, 39, 10), (2, 1, 78, 24),
                                           (4, 2, 146, 13), (4, 2, 218, 11)):
            art = RENDER.compose("codex", "֍⣄3d4h", (), columns, lines)
            top = (lines - 5 * tall) // 2
            left = (columns - 34 * wide) // 2
            self.assertEqual(art[:top], [""] * top)
            self.assertEqual(len(art), top + 5 * tall)
            self.assertTrue(all(len(line) < columns for line in art))
            for offset, digit in ((11, expected_three), (23, expected_four)):
                start = left + offset * wide
                for row, pattern in enumerate(digit):
                    enlarged = "".join(pixel * wide for pixel in pattern)
                    for line in art[top + row * tall:top + (row + 1) * tall]:
                        self.assertEqual(line[start:start + 5 * wide].ljust(5 * wide), enlarged)

    def test_detailed_codex_has_separate_braille_dots_and_dotted_zero(self):
        rows = ["  ".join(row) for row in zip(*RENDER.codex_detail_tiles("⣷4d0h"))]
        self.assertEqual(len(rows), 14)
        self.assertEqual([row[9:16] for row in rows[::2]],
                         ["██     ", "       ", "██   ██", "       ",
                          "██   ██", "       ", "██   ██"])
        self.assertEqual(rows[6][36:43], "█  █  █")
        art = RENDER.compose("codex", "֍⣷4d0h", (), 156, 26)
        self.assertEqual(art[:6], [""] * 6)
        self.assertEqual(len(art), 20)
        self.assertEqual(art[6].count("█"), 4)
        self.assertEqual(len(RENDER.compose("codex", "֍⣷4d0h", (), 156, 14)), 12)

    def test_codex_swirl_is_smaller_and_centered_beside_digits(self):
        rows = ["  ".join(row) for row in zip(*RENDER.codex_detail_tiles("⣷4d0h"))]
        swirl = [row[:7] for row in rows]
        digit = [row[18:25] for row in rows]
        self.assertEqual([i for i, row in enumerate(swirl) if row.strip()], list(range(3, 10)))
        self.assertEqual([i for i, row in enumerate(digit) if row.strip()], list(range(1, 12)))
        self.assertEqual(swirl[5], "   █ ██")
        self.assertEqual(swirl[7], "██ █   ")

    def test_codex_uses_the_largest_logo_that_fits_without_shrinking_text(self):
        for columns, lines, scale, mask in (
            (109, 19, 1, RENDER.CODEX_LOGO_MASKS[2]),
            (213, 29, 2, RENDER.CODEX_LOGO_MASKS[1]),
            (319, 43, 3, RENDER.CODEX_LOGO_MASKS[0]),
        ):
            with self.subTest(columns=columns, lines=lines):
                art = RENDER.compose("codex", "֍⣷4d0h", (), columns, lines)
                bitmap = RENDER.bitmap(mask)
                left = (columns - len(bitmap[0]) - 90 * scale) // 2
                top = (lines - 14 * scale) // 2 + (14 * scale - len(bitmap)) // 2
                self.assertEqual(
                    tuple(line[left:left + len(bitmap[0])] for line in art[top:top + len(bitmap)]),
                    bitmap,
                )
                self.assertTrue(all(len(line) < columns for line in art))

    def test_codex_keeps_the_small_swirl_when_the_logo_cannot_fit(self):
        art = RENDER.compose("codex", "֍⣷4d0h", (), 108, 19)
        self.assertEqual(art[5][2:16], "  ████    ██  ")

    def test_codex_logo_grows_past_the_largest_native_mask(self):
        columns, lines, scale = 550, 76, 5
        art = RENDER.compose("codex", "֍⣷4d0h", (), columns, lines)
        logo = RENDER.codex_logo(9 * scale)
        left = (columns - 108 * scale) // 2
        top = (lines - 14 * scale) // 2 + (14 * scale - len(logo)) // 2
        self.assertEqual(len(logo), 45)
        self.assertEqual(tuple(row[left:left + 90] for row in art[top:top + 45]), logo)
        self.assertTrue(all(len(row) < columns for row in art))

    def test_combined_centers_the_detailed_logo_above_all_resources(self):
        values = ("⣀", "⣶", "⣄", "⣷")
        colors = ("93", "92", "92", "91", "92")
        for columns, lines, scale, resource_height in ((109, 24, 1, 5), (272, 54, 2, 9)):
            with self.subTest(columns=columns, lines=lines):
                art = RENDER.compose("all", "֍⣷4d0h", values, columns, lines, colors)
                plain = [re.sub(r"\x1b\[\d+m", "", row).rstrip() for row in art]
                top = (lines - (15 + resource_height) * scale) // 2
                separator = top + 14 * scale
                self.assertEqual(art[:top], [""] * top)
                self.assertEqual(art[separator:separator + scale], [""] * scale)
                self.assertEqual(len(art), top + (15 + resource_height) * scale)
                logo = RENDER.codex_logo(9 * scale)
                upper = [row for row in plain[top:separator] if row]
                lower = [row for row in plain[separator + scale:] if row]
                x = min(len(row) - len(row.lstrip()) for row in upper)
                self.assertEqual(x, min(len(row) - len(row.lstrip()) for row in lower))
                self.assertEqual(max(map(len, upper)), max(map(len, lower)))
                y = top + (14 * scale - len(logo)) // 2
                self.assertEqual(
                    tuple(row[x:x + len(logo[0])] for row in plain[y:y + len(logo)]),
                    logo,
                )
                self.assertTrue(all(len(row) < columns for row in plain))
                self.assertTrue(all(
                    set(re.findall(r"\x1b\[(9[0-3])m", row)) <= {"93"}
                    for row in art[top:separator]
                ))
                self.assertIn(list(colors[1:]), [
                    re.findall(r"\x1b\[(9[0-3])m", row) for row in art[separator + scale:]
                ])

    def test_combined_distributes_gap_cells_evenly_between_visible_tiles(self):
        upper = [(("██", None), (" █ ", None), ("███", None))]
        lower = [(("█", None), ("██", None), ("██", None), ("█", None))]
        art = RENDER.draw_combined(upper, lower, 20, 4, 1, 1, 2)
        self.assertEqual(art, ["  ██    █     ███", "", "  █   ██   ██   █"])

    def test_centered_codex_retains_its_color_after_empty_rows(self):
        colored = RENDER.compose("codex", "֍⣷4d0h", (), 120, 24,
                                 ("93", "90", "90", "90", "90"))
        self.assertEqual(colored[0], "")
        self.assertTrue(all(line.lstrip().startswith("\x1b[93m") for line in colored if line))

    def test_resource_label_does_not_shift_its_level(self):
        values = ("⣀", "⣶", "⡀", "⣷")
        art = RENDER.compose("resources", "", values, 49, 6)
        tagged = ("⣀", "R⣶", "⡀", "D⣷")
        self.assertEqual(art, RENDER.compose("resources", "", tagged, 49, 6))
        # At native scale SWAP's empty right dot column is part of the gap.
        for column, char in zip((8, 21, 34, 46), values):
            pixels = tuple(line[column:column + 2].ljust(2) for line in art[1:])
            self.assertEqual(pixels, RENDER.braille(char))

    def test_tile_does_not_double_empty_pixel_spacing(self):
        art = RENDER.tile("⣿")
        self.assertEqual(art, ["  ", "██", "██", "██", "██"])

    def test_missing_values_remain_visible_and_layouts_fit(self):
        missing = ("", "", "", "")
        self.assertTrue(any("█" in line for line in RENDER.tile("")))
        self.assertTrue(any("█" in line for line in RENDER.tile("⟳")))
        self.assertTrue(any("█" in line for line in RENDER.tile("OFF")))
        for width in (14, 28, 120):
            art = RENDER.compose("all", "֍dh", missing, width, 24)
            self.assertTrue(all(len(line) <= width for line in art))
        wide = RENDER.compose("resources", "", missing, 120, 40)
        narrow = RENDER.compose("resources", "", missing, 28, 40)
        self.assertTrue(all(len(line) <= 120 for line in wide))
        self.assertTrue(all(len(line) <= 28 for line in narrow))

    def test_dedicated_screens_fill_the_viewport_after_resize(self):
        for cols, lines in ((80, 24), (1024, 136), (31, 21), (80, 24)):
            resources = RENDER.compose("resources", "", "⣀⣶⡀⣷", cols, lines)
            for art, split in (
                (resources, cols == 31),
                (RENDER.compose_git(None, cols, lines, False), False),
                (RENDER.compose_git((0, 0, 0, 0, 0, 0), cols, lines, False), False),
                (RENDER.compose_git((12, 1, 0, 0, 0, 0), cols, lines, False), True),
            ):
                with self.subTest(cols=cols, lines=lines, split=split):
                    self.assertEqual(len(art), lines - 1)
                    bands = [art]
                    if split:
                        gap = art.index("")
                        bands = [art[:gap], art[gap + 1:]]
                    for band in bands:
                        self.assertEqual(max(map(len, band)), cols - 1)
                        self.assertTrue(any(row.startswith("█") for row in band))

    def test_resource_pairs_change_rows_at_terminal_width_threshold(self):
        values = ("⣀", "▦⣶", "⡀", "⣷")
        wide = RENDER.compose("resources", "", values, 240, 6)
        narrow = RENDER.compose("resources", "", values, 30, 12)
        compact = RENDER.compose("resources", "", values, 14, 12)
        self.assertEqual(len(wide), 5)
        self.assertEqual(len(narrow), 11)
        self.assertEqual([line.strip() for line in compact if line],
                         ["CPU ⣀", "RAM ⣶", "SWAP ⡀", "DISK ⣷"])

    def test_resources_center_color_each_metric_and_separate_dots(self):
        values = ("⣀", "⣶", "⣄", "⣷")
        colors = (None, "92", "93", "91", "90")
        art = RENDER.compose("resources", "", values, 160, 24, colors)
        self.assertEqual(len(art), 23)
        plain = [re.sub(r"\[\d+m", "", row).rstrip() for row in art]
        self.assertEqual(plain, RENDER.compose("resources", "", values, 160, 24))
        self.assertEqual(max(map(len, plain)), 159)
        self.assertEqual(re.findall(r"\x1b\[(9[0-3])m", art[8]), list(colors[1:]))
        cpu = RENDER.resource_tile("CPU", "⣀")
        self.assertEqual([row[-3:] for row in cpu], ["   "] * 7 + ["█ █", "   "])

    def test_short_resource_window_packs_all_four_samples(self):
        values = ("⣀", "⣶", "⣄", "⣷")
        packed = RENDER.compose("resources", "", values, 10, 3)
        self.assertEqual([line.strip() for line in packed], ["C⣀  R⣶", "S⣄  D⣷"])
        labels = RENDER.compose("resources", "", values, 5, 2)
        self.assertEqual(labels, ["CRSD"])


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Render block-character art for yafp-screen."""
import argparse
from itertools import groupby
import json
import math
import os
import random
import re
import shutil
import subprocess
import sys
import time

# Digits, period, colon, question mark and O from TheGiftOfLife/PixelFont_5x5.iml.
# Countdown units and status glyphs follow the same five-row grid.
GLYPHS = {
    "⇣": "..#.. ..#.. #.#.# .###. ..#..",
    "⇡": "..#.. .###. #.#.# ..#.. ..#..",
    "": "####..# #...##. #..##.# #.#...# #######",
    "": "##...## ##...## .####.. .#..... ##.....",
    "": ".#####. ###.### #.....# ###.### .#####.",
    "": "..###.. ####### .#.#.#. .#.#.#. ..###..",
    "0": "##### #...# #...# #...# #####",
    "1": "...## ....# ....# ....# ....#",
    "2": ".###. #...# ...#. ..#.. #####",
    "3": "##### ....# .#### ....# #####",
    "4": "#...# #...# ##### ....# ....#",
    "5": "##### #.... ##### ....# #####",
    "6": "##### #.... ##### #...# #####",
    "7": "##### ....# ...#. ..#.. .#...",
    "8": "##### #...# .###. #...# #####",
    "9": "##### #...# ##### ....# #####",
    ".": "..... ..... ..... ..... ..#..",
    ":": "..... ..#.. ..... ..#.. .....",
    "?": ".###. #...# ..##. ..... ..#..",
    "O": ".###. #...# #...# #...# .###.",
    "F": "##### #.... ####. #.... #....",
    "!": "..#.. ..#.. ..#.. ..... ..#..",
    "": "##### #.#.# ..#.. .#.#. #####",
    "⟳": ".###. #.... #..## #...# .###.",
    "d": "....# ....# .#### #...# .####",
    "h": "#.... #.... ####. #...# #...#",
    "%": "##..# ##.#. ..#.. .#.## #..##",
    "s": "..... .#### .###. ....# ####.",
    "m": "..... ..... ##.#. #.#.# #...#",
    " ": "..... ..... ..... ..... .....",
}
ICONS = {
    "CPU": "..#.#.. .#####. ##...## .#####. ..#.#..",
    "RAM": "####### #.#.#.# ####### #.#.#.# #######",
    "SWAP": "....#.. ######. ..#.#.. .###### ..#....",
    "DISK": ".#####. #.....# #.....# ####### #.#...#",
    "Gemini": "...#... ..###.. ####### ..###.. ...#...",
    "Claude/GPT": "...#... .#####. ##.#.## .#####. ..#.#..",
    "Codex": "..###.. .#...#. #..#### #..#... .##....",
}
RESOURCE_ICONS = {
    "CPU": "..#.#.#.. ..#.#.#.. .#######. ###...### .##.#.##. ###...### .#######. ..#.#.#.. ..#.#.#..",
    "RAM": "######### #.#.#.#.# ######### #.#.#.#.# ######### #.#.#.#.# ######### #.#.#.#.# #########",
    "SWAP": "......... ......##. ######### ......##. ......... .##...... ######### .##...... .........",
    "DISK": ".#######. ##.....## #.......# #.......# ######### #.......# #...#.#.# #.......# .#######.",
}
# The 7×7 swirl leaves a gap between each of its four curved arms.
CODEX_SWIRL = ".##..#. #.##..# ...#.## .#####. ##.#... #..##.# .#..##."
# Cell masks sampled from the OpenAI Blossom in Simple Icons 11.15.0.
# Each cell is one █, with twice as many columns as rows for terminal proportions.
# https://github.com/simple-icons/simple-icons/blob/11.15.0/icons/openai.svg
CODEX_LOGO_MASKS = (
    (
        "................###########..................... "
        ".............#################.................. "
        "............####..........#############......... "
        "..........####..........#################....... "
        ".......######.......#######............####..... "
        "....#########....#######................####.... "
        "...####..####....###........#######......####... "
        ".####....####....##......#####.#######....###... "
        ".###.....####....##..######........##########... "
        "####.....####....######..#####........#######... "
        "####.....####....##..........#####.......#####.. "
        ".###.....####....##..........########......####. "
        ".####......########..........##....####.....###. "
        "..#####.......#####..........##....####.....#### "
        "...#######........#####..######....####.....#### "
        "...##########........######..##....####.....###. "
        "...###....#######..#####.....##....####....####. "
        "...####......#######........###....####..####... "
        "....####................#######....#########.... "
        ".....####............#######.......#####........ "
        ".......#################..........####.......... "
        ".........#############..........####............ "
        "..................#################............. "
        ".....................###########................ "
    ),
    (
        "..........#########............. "
        "........####.....########....... "
        ".......##......#####....####.... "
        "...######...#####..........##... "
        ".####.##...##.....######....##.. "
        ".##...##...##..###....#####.##.. "
        "##....##...####..####.....####.. "
        "###...##...##......#####....###. "
        ".###....#####......##...##...### "
        "..####.....####..####...##....## "
        "..##.#####....####.##...##...##. "
        "..##....######.....##...##.####. "
        "...##..........#####...######... "
        "....####....#####......##....... "
        ".......########......###........ "
        ".............#########.......... "
    ),
    (
        ".....######....... "
        "...##...###...##.. "
        ".####.##..###..##. "
        "##.##.#####...###. "
        "##..#.#....#.#..## "
        ".###...#####.##..# "
        ".##..###..##.####. "
        "..##...###...##... "
        ".......######..... "
    ),
)
# Higher resolution countdown masks for the standalone Codex view.
CODEX_GLYPHS = {
    "": "####### #.....# #.###.# .#.#.#. ..#.#.. ...#... ..#.#.. .#...#. #..#..# #.###.# #######",
    "0": "..###.. .#...#. #.....# #.....# #.....# #..#..# #.....# #.....# #.....# .#...#. ..###..",
    "1": "...#... ..##... .#.#... ...#... ...#... ...#... ...#... ...#... ...#... ...#... .#####.",
    "2": "..###.. .#...#. #.....# ......# .....#. ....#.. ...#... ..#.... .#..... #...... #######",
    "3": ".#####. ......# .....#. ....#.. ..###.. .....#. ......# ......# #.....# .#...#. ..###..",
    "4": ".....#. ....#.. ....#.. ...#... ..#.... ..#..#. .#...#. #....#. ####### .....#. .....#.",
    "5": "####### #...... #...... #...... #####.. .....#. ......# ......# #.....# .#...#. ..###..",
    "6": "...###. ..#.... .#..... #...... #.###.. ##...#. #.....# #.....# #.....# .#...#. ..###..",
    "7": "####### ......# .....#. .....#. ....#.. ....#.. ...#... ...#... ..#.... ..#.... ..#....",
    "8": "..###.. .#...#. #.....# #.....# .#...#. ..###.. .#...#. #.....# #.....# .#...#. ..###..",
    "9": "..###.. .#...#. #.....# #.....# #.....# .#...## ..###.# ......# .....#. ....#.. .###...",
    "d": "......# ......# ......# ..###.# .#...## #.....# #.....# #.....# #.....# .#...## ..###.#",
    "h": "#...... #...... #...... #.###.. ##...#. #.....# #.....# #.....# #.....# #.....# #.....#",
}
RESOURCE_LABELS = (("CPU", "C", ""), ("RAM", "R", "▦"),
                   ("SWAP", "S", ""), ("DISK", "D", ""))
GIT_COMMIT_COLOR = "92"
# Font Awesome fa-code-fork (U+F126), sampled from the bundled Nerd Font.
GIT_FORK = ".##....##. #.#....#.# ###....### .#.....##. .#.....##. .#######.. .##....... .##....... ###....... #.#....... .##......."


def bitmap(pattern):
    return tuple(row.replace(".", " ").replace("#", "█") for row in pattern.split())


def braille(char):
    dots = ord(char) - 0x2800
    return tuple(
        "".join("█" if dots & (1 << bit) else " " for bit in pair)
        for pair in ((0, 3), (1, 4), (2, 5), (6, 7))
    )


def glyph_tiles(text, icon=None):
    glyphs = [bitmap(ICONS[icon])] if icon else []
    for char in text:
        if 0x2800 <= ord(char) <= 0x28FF:
            # Align the bottom of the four-dot matrix with the text baseline.
            glyphs.append(("  ", *braille(char)))
        else:
            glyphs.append(bitmap(GLYPHS.get(char.replace("", "!"), GLYPHS["?"])))
    return glyphs


def tile(text, icon=None):
    # Keep each glyph's full width on every row, including empty rows.
    return [" ".join(row) for row in zip(*glyph_tiles(text, icon))] or [""] * 5


def codex_detail_tiles(text):
    return quota_detail_tiles(text, bitmap(CODEX_SWIRL))


def quota_detail_tiles(text, icon):
    height = 14
    glyphs = [icon]
    for char in text:
        if 0x2800 <= ord(char) <= 0x28FF:
            dots = []
            for pair in braille(char):
                row = "   ".join(pixel * 2 for pixel in pair)
                dots.extend((row, row, " " * 7, " " * 7))
            glyphs.append(tuple(dots[:-2]))
        elif char in CODEX_GLYPHS:
            glyphs.append(bitmap(CODEX_GLYPHS[char]))
        else:
            # Keep the compact font's other units and status glyphs legible.
            rows = tile(char)
            glyphs.append(tuple(row for row in rows for _ in range(2)))

    padded = []
    for glyph in glyphs:
        top = (height - len(glyph)) // 2
        empty = (" " * len(glyph[0]),)
        padded.append(empty * top + glyph + empty * (height - len(glyph) - top))
    return padded


def resource_tile(name, value):
    icon = bitmap(RESOURCE_ICONS[name])
    if len(value) == 1 and 0x2800 <= ord(value) <= 0x28FF:
        dots = []
        for pair in braille(value):
            if dots:
                dots.append("   ")
            dots.append(" ".join(pair))
        level = ("   ", *dots, "   ")
    else:
        rows = tile(value)
        empty = " " * len(rows[0])
        level = (empty, empty, *rows, empty, empty)
    return [f"{shape}  {sample}" for shape, sample in zip(icon, level)]


def join_tiles(tiles):
    tiles, colors = zip(*tiles)
    return [tuple(zip(row, colors)) for row in zip(*tiles)]


def center_vertically(rows, lines):
    return [""] * ((lines - len(rows)) // 2) + rows if rows else rows


def row_width(row, gap):
    return sum(len(text) for text, _ in row) + max(0, len(row) - 1) * gap


def draw(rows, cols, horizontal=1, vertical=1, gap=3):
    art = []
    for row in rows:
        width = row_width(row, gap) * horizontal
        left = (cols - width) // 2
        segments = []
        for text, color in row:
            pixels = "".join(pixel * horizontal for pixel in text)
            if color and pixels.strip():
                pixels = f"\033[{color}m{pixels}\033[0m"
            segments.append(pixels)
        line = (" " * left + (" " * (gap * horizontal)).join(segments)).rstrip()
        art.extend([line] * vertical)
    return art


def codex_logo(height):
    # Prefer a native mask at its original size, then sample the finest mask
    # at intermediate and larger sizes.
    masks = [bitmap(pattern) for pattern in CODEX_LOGO_MASKS]
    for mask in masks:
        if len(mask) == height:
            return mask
    source = masks[0]
    size = len(source)
    return tuple(
        "".join(source[(2 * y + 1) * size // (2 * height)][(2 * x + 1) * size // (2 * height)]
                for x in range(2 * height))
        for y in range(height)
    )


def codex_detail_scale(codex_width, resource_width, width, rows, height):
    # Reserve one extra logical column for the logo at every scale. When
    # only the original bitmap fits, keep the compact swirl at scale 1.
    scale = min(width // (2 * max(codex_width + 1, resource_width)), height // rows)
    if not scale and width >= 2 * max(codex_width, resource_width) and height >= rows:
        return 1
    return scale


def scale_rows(rows, horizontal, vertical):
    return [
        tuple(("".join(pixel * horizontal for pixel in text), color) for text, color in row)
        for row in rows for _ in range(vertical)
    ]


def scaled_codex_tiles(detail, color, cols, scale):
    tiles = [
        (tuple("".join(pixel * (2 * scale) for pixel in row)
               for row in glyph for _ in range(scale)), color)
        for glyph in detail
    ]
    text_width = sum(len(glyph[0]) + 4 * scale for glyph, _ in tiles[1:])
    # Keep the logo close to the 11-row digit height and inside the viewport.
    logo_height = min(9 * scale, (cols - 1 - text_width) // 2)
    if logo_height >= 9:
        logo = codex_logo(logo_height)
        height = len(tiles[0][0])
        top = (height - len(logo)) // 2
        empty = (" " * len(logo[0]),)
        tiles[0] = (empty * top + logo + empty * (height - len(logo) - top), color)
    return tiles


def trim_band(rows):
    # Trim a tile's unused side columns across its whole height so the gaps
    # are measured from the visible art and do not change from row to row.
    tiles = []
    for column in zip(*rows):
        ink = [text for text, _ in column if text.strip()]
        if ink:
            left = min(len(text) - len(text.lstrip()) for text in ink)
            right = max(len(text.rstrip()) for text in ink)
            column = tuple((text[left:right], color) for text, color in column)
        tiles.append(column)
    return tiles


def draw_combined(upper, resources, cols, lines, horizontal, vertical, upper_gap):
    bands = [(trim_band(upper), upper_gap)]
    if () in resources:
        split = resources.index(())
        resource_bands = (resources[:split], resources[split + 1:])
    else:
        resource_bands = (resources,)
    for rows in resource_bands:
        bands.append((trim_band(scale_rows(rows, horizontal, vertical)), 3 * horizontal))

    widths = [sum(len(tile[0][0]) for tile in tiles) for tiles, _ in bands]
    target = max(width + gap * (len(tiles) - 1)
                 for (tiles, gap), width in zip(bands, widths))
    art = []
    for (tiles, _), width in zip(bands, widths):
        if art:
            art.extend([""] * vertical)
        count = len(tiles) - 1
        if count:
            gap, extra = divmod(target - width, count)
            # Spread any remainder over the available gaps.
            spaces = [" " * (gap + ((i + 1) * extra // count - i * extra // count))
                      for i in range(count)] + [""]
            tiles = [tuple((text + space, color) for text, color in tile)
                     for tile, space in zip(tiles, spaces)]
        art.extend(draw(zip(*tiles), cols, gap=0))
    return center_vertically(art, lines)


def compact_rows(codex, codex_color, resources, width, height):
    # Try full names first, then pack shorter labels when rows are scarce.
    prefix = [((f"Codex {codex}"[:width], codex_color),)] if codex is not None else []
    for short in (False, True):
        pairs = [
            (f"{name[:1]}{value}" if short else f"{name} {value}", color)
            for name, value, color in resources
        ]
        if all(len(text) <= width for text, _ in pairs):
            stacked = [(pair,) for pair in pairs]
            if len(prefix) + len(stacked) <= height:
                return prefix + stacked, 2
            packed = []
            for pair in pairs:
                if packed and row_width((*packed[-1], pair), 2) <= width:
                    packed[-1] = (*packed[-1], pair)
                else:
                    packed.append((pair,))
            if len(prefix) + len(packed) <= height:
                return prefix + packed, 2
    # If even the short values exceed the viewport, keep each metric's label.
    pairs = [(name[0], color) for name, _, color in resources]
    labels = [tuple(pairs[i:i + width]) for i in range(0, len(pairs), width)]
    return (prefix + labels)[:height], 0


def git_sample():
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")

    def git(*args):
        return subprocess.check_output(
            ["git", "--no-optional-locks", *args], stdin=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL, env=env, timeout=5,
        )

    try:
        status = git("status", "--porcelain=v2", "--branch", "--ahead-behind", "-uall")
        changed = added = deleted = ahead = behind = 0
        oid = None
        # Without -z, Git quotes embedded newlines, including in renamed paths.
        for line in status.split(b"\n"):
            if line.startswith(b"# branch.oid "):
                oid = line.split()[-1]
            elif line.startswith(b"# branch.ab "):
                _, _, ahead_field, behind_field = line.split()
                ahead = int(ahead_field)
                behind = -int(behind_field)  # Porcelain reports the count as -N.
            elif line.startswith(b"? "):
                added += 1
            elif line.startswith(b"u "):
                changed += 1
            elif line.startswith((b"1 ", b"2 ")):
                xy = line[2:4]
                changed += any(state in xy for state in (b"M", b"T", b"R"))
                added += b"A" in xy or b"C" in xy
                deleted += b"D" in xy
        if oid is None:
            return None
        commits = 0 if oid == b"(initial)" else int(git("rev-list", "--count", oid.decode("ascii")))
        return commits, changed, added, deleted, ahead, behind
    except (OSError, subprocess.SubprocessError, ValueError):
        return None


def git_counters(sample, color):
    _, changed, added, deleted, ahead, behind = sample
    counters = (("⇡", ahead, "93"), ("⇣", behind, "91"),
                ("", changed, "93"), ("", added, "96"), ("", deleted, "91"))
    return [(f"{icon}{count}", shade if color else None)
            for icon, count, shade in counters
            if count]


def pack_git_text(counters, width):
    footer = []
    for text, shade in counters:
        pair = (text[:width], shade)
        if footer and row_width(footer[-1] + [pair], 2) <= width:
            footer[-1].append(pair)
        else:
            footer.append([pair])
    return footer


def compose_git(sample, cols, lines, color, *, fill=True):
    width, height = cols - 1, lines - 1
    if width < 1 or height < 1:
        return []
    if sample is None:
        grey, red = ("90", "91") if color else (None, None)
        fork = bitmap(GIT_FORK)
        if height >= len(fork) and width >= len(fork[0]):
            cross = bitmap("#...# .#.#. ..#.. .#.#. #...#")
            left = [(row[:5], grey) for row in fork]
            right = [(row[5:], grey) for row in fork[:-len(cross)]]
            right.extend((mark, red) for mark in cross)
            art = scale_parts([left, right], width, height, gap=0, fill=fill)
        else:
            row = ((" ", grey), ("✕", red)) if width >= 3 else (("✕", red),)
            art = draw([row], cols, gap=0)
        return center_vertically(art, lines)

    counters = git_counters(sample, color)
    footer = pack_git_text(counters, width)
    digits = str(sample[0])
    title_color = GIT_COMMIT_COLOR if color else None
    tiles = [bitmap(GIT_FORK)] + [bitmap(CODEX_GLYPHS[digit]) for digit in digits]

    def commit_band(budget):
        return (dashboard_band([(glyph, title_color) for glyph in tiles], width, budget, fill=fill)
                or dashboard_band([(tile(f"{digits}"), title_color)], width, budget, fill=fill))

    if counters and height >= 11:
        top = max(len(tiles[0]), lines // 2 - 1) if height >= 17 else lines // 2 - 1
        upper = commit_band(top)
        lower = dashboard_band([(tile(text), shade) for text, shade in counters],
                               width, height - top - 1, fill=fill)
        if upper and lower:
            return center_vertically(upper + [""] + lower, lines)
    art = commit_band(height - len(footer) - bool(footer))
    if art:
        if footer:
            art.append("")
    else:
        title = ((f" {digits}"[:width], title_color),)
        if len(footer) >= height and row_width((title[0], *counters), 2) <= width:
            return center_vertically(draw([(title[0], *counters)], cols, gap=2), lines)
        art = draw([title], cols)
    art.extend(draw(footer[:height - len(art)], cols, gap=2))
    return center_vertically(art, lines)


def compose(view, codex, resources, cols, lines=24, colors=(None,) * 5, *, fill=True):
    # Reserve a column against autowrap and a row for the final newline.
    width, height = max(0, cols - 1), max(0, lines - 1)
    if not width or not height:
        return []
    codex_text = codex[1:] if codex.startswith("֍") else codex
    resource_values = []
    for index, (name, letter, symbol) in enumerate(RESOURCE_LABELS):
        token = resources[index] if index < len(resources) else "!"
        value = token[1:] if token.startswith((letter, symbol)) else token
        resource_values.append((name, (value or "!").replace("", "!"), colors[index + 1]))

    codex_rows = join_tiles([(tile(codex_text, "Codex"), colors[0])])
    candidates = []
    if view != "resources":
        codex_bitmap = codex_detail_tiles(codex_text)
        codex_width = row_width(tuple((glyph[0], None) for glyph in codex_bitmap), 2)
        codex_height = len(codex_bitmap[0])

    if view == "codex":
        scale = codex_detail_scale(codex_width, 0, width, codex_height, height)
        if scale:
            tiles = scaled_codex_tiles(codex_bitmap, colors[0], cols, scale)
            return center_vertically(draw(join_tiles(tiles), cols, gap=4 * scale), lines)
        candidates = [(codex_rows, False)]
    else:
        basic = [(tile(value, name), color) for name, value, color in resource_values]
        detail = [(resource_tile(name, value), color) for name, value, color in resource_values]
        for start in (4, 2):
            for parts in (detail, basic):
                if view == "resources":
                    budget = lines // 2 - 1 if start == 2 else height
                    upper = dashboard_band(parts[:start], width, budget, fill=fill)
                    if upper and start == 4:
                        return center_vertically(upper, lines)
                    if upper:
                        lower = dashboard_band(parts[start:], width, height - budget - 1, fill=fill)
                        if lower:
                            return center_vertically(upper + [""] + lower, lines)
                    continue
                rows = join_tiles(parts[:start])
                if start == 2:
                    rows += [()] + join_tiles(parts[start:])
                candidates.append((rows, parts is detail))

        if view == "all":
            for rows, _ in candidates:
                resource_width = max(row_width(row, 3) for row in rows)
                canvas_height = codex_height + 1 + len(rows)
                scale = codex_detail_scale(codex_width, resource_width, width, canvas_height, height)
                if scale:
                    tiles = scaled_codex_tiles(codex_bitmap, colors[0], cols, scale)
                    return draw_combined(join_tiles(tiles), rows, cols, lines,
                                         2 * scale, scale, 4 * scale)
            candidates = [(codex_rows + [()] + rows, detailed) for rows, detailed in candidates]

    for rows, detailed in candidates:
        canvas_width = max(row_width(row, 3) for row in rows)
        horizontal = width // canvas_width
        vertical = height // len(rows)
        if horizontal >= 2:
            vertical = min(horizontal // 2, vertical)
            horizontal = 2 * vertical
        elif not detailed:
            vertical = min(horizontal, vertical)
            horizontal = vertical
        else:
            continue
        if vertical:
            if view == "all":
                upper = join_tiles([(glyph, colors[0]) for glyph in glyph_tiles(codex_text, "Codex")])
                upper = scale_rows(upper, horizontal, vertical)
                return draw_combined(upper, rows[len(codex_rows) + 1:], cols, lines,
                                     horizontal, vertical, horizontal)
            return center_vertically(draw(rows, cols, horizontal, vertical), lines)

    compact, gap = compact_rows(
        codex_text if view != "resources" else None,
        colors[0], resource_values if view != "codex" else [],
        width, height,
    )
    return center_vertically(draw(compact, cols, gap=gap), lines)


def corner_label(size, background="", layout=""):
    width = size.columns - 1
    if width < 1 or size.lines < 2 or not (background or layout):
        return ""
    label = layout or background
    if background and layout and len(background) + 3 + len(layout) <= width:
        label = f"{background} · {layout}"
    label = label[:width]
    return f"\x1b[{size.lines};{size.columns - len(label)}H\x1b[0m{label}"


LAYOUT_SECONDS = 3


def timed_layout(frames, size, background, layout, deadline, now):
    """Return the deadline for the next batch. Zero starts a fresh timer."""
    deadline = deadline or now + LAYOUT_SECONDS
    remaining = deadline - now
    if remaining <= 0:
        frames[0] += corner_label(size, background)
        return "off"
    frames[0] += corner_label(size, background, layout)
    # A batch lasts one second. Split a static batch only when the label
    # expires within it, using the same 100 ms cadence as animated frames.
    tick = math.ceil(remaining * 10)
    if tick < 10:
        frames.extend(["\x1b[0m"] * (10 - len(frames)))
        if size.lines > 1 and size.columns > 1:
            frames[tick] += f"\x1b[{size.lines};1H\x1b[2K" + corner_label(size, background)
        return "off"
    return str(deadline)


def write_frame(art, lines, label=""):
    sys.stdout.write("\x1b[H")
    for line in art[:max(1, lines - 1)]:
        sys.stdout.write("\x1b[2K" + line + "\n")
    sys.stdout.write("\x1b[J" + label)
    sys.stdout.flush()


# Coefficients of the sweep step (column * dx + row * dy).
# Terminal row numbers increase downward.
SHINE_SWEEPS = {
    "diagonal-45": (1, 1),
    "diagonal-135": (1, -1),
    "diagonal": (1, -1),
    "vertical-right": (1, 0),
    "vertical-left": (-1, 0),
    "horizontal-down": (0, 1),
    "horizontal-up": (0, -1),
}


def stripe_phases(cells, mode):
    dx, dy = SHINE_SWEEPS[mode]
    bands = {}
    for y, x in cells:
        bands.setdefault(x * dx + y * dy, []).append((y, x))
    phases = [bands.get(step, ()) for step in range(min(bands), max(bands) + 1)]
    return phases + [()] * 10  # One second between sweeps.


def shine_frames(art, mode, first_step, sweep_state=None):
    # Each record fits on one transport line. Absolute positions also avoid
    # scrolling at the bottom margin. Start each new sample from its true colors.
    base = "\x1b[H" + "".join(
        f"\x1b[{y};1H{row}\x1b[K" for y, row in enumerate(art, 1)
    ) + "\x1b[J"
    if (mode not in ("point", "random") and mode not in SHINE_SWEEPS) or "NO_COLOR" in os.environ:
        return [base]
    cells = {}
    for y, row in enumerate(art, 1):
        x, color = 1, "0"
        for part in re.split(r"(\x1b\[\d+m)", row):
            if part.startswith("\x1b["):
                color = part[2:-1]
                continue
            for offset, char in enumerate(part):
                if char == "█":
                    cells[y, x + offset] = color
            x += len(part)
    if not cells:
        return [base]

    if mode == "random":
        stripe, phase = sweep_state or ("", 0)
        phases = stripe_phases(cells, stripe) if stripe in SHINE_SWEEPS else []
    elif mode == "point":
        path = sorted(cells, key=lambda pos: (pos[0], pos[1] if pos[0] % 2 else -pos[1]))
        phases = [[pos] for pos in path]
    else:
        phases = stripe_phases(cells, mode)

    records = []
    previous = ()
    for step in range(first_step, first_step + 10):
        if mode == "random":
            if phase >= len(phases):
                stripe = random.choice([name for name in SHINE_SWEEPS
                                        if name not in ("diagonal", stripe)])
                phases = stripe_phases(cells, stripe)
                phase = 0
            current = phases[phase]
            phase += 1
        else:
            current = phases[step % len(phases)]
        changes = [base] if not records else []
        for positions, highlight in ((previous, False), (current, True)):
            for y, x in positions:
                color = "97" if highlight else cells[y, x]
                changes.append(f"\x1b[{y};{x}H\x1b[{color}m█")
        records.append("".join(changes) + "\x1b[0m")
        previous = current
    if mode == "random" and sweep_state is not None:
        sweep_state[:] = [stripe, phase]
    return records


def matrix_margins(art):
    """Reserve each drawing's bounding box, including its interior holes."""
    rows = [re.sub(r"\x1b\[\d+m", "", row) for row in art]
    protected = set()
    for occupied, band in groupby(enumerate(rows, 1), key=lambda item: bool(item[1].strip())):
        if not occupied:
            continue
        band = list(band)
        columns = sorted({x for _, row in band for x, char in enumerate(row, 1)
                          if not char.isspace()})
        for _, run in groupby(enumerate(columns), key=lambda item: item[1] - item[0]):
            xs = [x for _, x in run]
            protected.update((y, x) for y in range(band[0][0] - 1, band[-1][0] + 2)
                             for x in range(xs[0] - 2, xs[-1] + 3))
    return protected


MATRIX_SPACING = {"low": 5, "medium": 3, "high": 2}
MATRIX_COLORS = {
    "green": (92, 32), "cyan": (96, 36), "blue": (94, 34),
    "magenta": (95, 35), "yellow": (93, 33), "red": (91, 31),
}


RESOURCE_WORDS = ("CPU", "MEMORY", "SWAP", "DISK")
AI_WORDS = (
    "TOKENS", "PROMPT", "CONTEXT", "MODEL", "CHAT", "REPLY",
    "NEURAL", "LAYER", "WEIGHT", "BIAS", "TENSOR", "ATTENTION",
    "TRAIN", "LEARN", "BATCH", "EPOCH", "LOSS", "GRADIENT",
    "INFER", "DECODE", "SAMPLE", "LOGITS", "TOPK", "SEED",
    "EMBED", "VECTOR", "QUERY", "INDEX", "RANK", "RETRIEVE",
    "AGENT", "TOOL", "PLAN", "REASON", "ACTION", "MEMORY",
    "AI", "ML", "LLM", "NLP", "RAG", "GPU", "MOE", "RLHF",
)
MATRIX_WORDS = {"ia": ("CODEX", "ANTIGRAVITY"),
                "antigravity": ("ANTIGRAVITY",), "codex": ("CODEX",), "resources": RESOURCE_WORDS, "git": ("GIT",),
                "all": ("CODEX",) + RESOURCE_WORDS}


def matrix_frames(art, frames, columns, lines, first_step, density="low", color="green",
                  text="random", view="all", speed="normal"):
    if "NO_COLOR" in os.environ or not any("█" in row for row in art):
        return frames
    protected = matrix_margins(art)
    # The same lanes and offsets survive the next sample's renderer process.
    rng = random.Random(133)
    streams = []
    spacing = MATRIX_SPACING.get(density, MATRIX_SPACING["low"])
    numerator, denominator = {"slow": (1, 2), "fast": (2, 1)}.get(speed, (1, 1))
    head_color, trail_color = MATRIX_COLORS.get(color, MATRIX_COLORS["green"])
    for start in range(1, columns, spacing):
        x = start + rng.randrange(spacing - 1)
        if x < columns:
            streams.append((x, rng.randrange(2, 5), rng.randrange(3, 7), rng.randrange(1000)))

    records = []
    previous = {}
    alphabet = "01ABCDEFGHIJKLMNOPQRSTUVWXYZ:;+=*"
    words = {"ai": AI_WORDS, "labels": MATRIX_WORDS[view]}.get(text, ())
    if words:
        # Let even the longest word leave the screen before starting the next.
        cycle_length = lines + max(map(len, words)) + 3
    for index in range(10):
        current = {}
        for x, lane_delay, length, offset in streams:
            tick = (first_step + index) * numerator // (lane_delay * denominator) + offset
            if words:
                descent, head = divmod(tick, cycle_length)
                word = words[(offset + descent) % len(words)]
                length = len(word)
            else:
                head = tick % (lines + length + 3)
            for depth in range(length):
                y = head - depth
                if 1 <= y < lines and (y, x) not in protected:
                    char = (word[-1 - depth] if words else
                            alphabet[(tick * 7 + depth * 11 + x) % len(alphabet)])
                    current[y, x] = (head_color if depth == 0 else trail_color, char)
        base = frames[index] if index < len(frames) else ""
        records.append(background_update(base, previous, current))
        previous = current
    return records


def background_update(base, previous, current):
    updates = [base]
    for y, x in previous.keys() - current.keys():
        updates.append(f"\x1b[{y};{x}H ")
    for (y, x), style in current.items():
        if previous.get((y, x)) != style:
            color, char = style
            updates.append(f"\x1b[{y};{x}H\x1b[{color}m{char}")
    return "".join(updates) + "\x1b[0m"


def star_wars(width, height, step, focus):
    cx, cy = focus
    rng = random.Random(1977)
    warp = step % 100 >= 90
    for _ in range(min(220, 12 + width * height // 75)):
        angle = rng.random() * math.tau
        dx, dy = math.cos(angle), math.sin(angle) / 2
        # Project each ray to the nearest edge, then accelerate along it.
        reach = min((width - cx if dx > 0 else 1 - cx) / dx if dx else math.inf,
                    (height - cy if dy > 0 else 1 - cy) / dy if dy else math.inf)
        age = (rng.randrange(80) + step) % 80
        distance = reach * (age / 79) ** 2
        stroke = "─" if abs(dx) > 4 * abs(dy) else "│" if abs(dx) < abs(dy) else (
            "╲" if dx * dy > 0 else "╱")
        for tail in range(1 + (min(8, int(distance)) if warp else 0)):
            yield (round(cy + dy * (distance - tail)), round(cx + dx * (distance - tail)),
                   97 if tail == 0 and age > 50 else 90, stroke if warp else "·")


def star_trek(width, height, step, focus):
    sweep = step % width + 1
    for y in range(2, height, 2):
        yield y, sweep, 36, "┊"
    for edge, direction, color in ((1, 1, 33), (width, -1, 35)):
        for radius in (3, 5):
            for degree in range(0, 91, 4):
                angle = math.radians(degree)
                yield (1 + round(radius * math.sin(angle)),
                       edge + direction * round(2 * radius * math.cos(angle)), color, "▪")
    rng = random.Random(1701)
    for _ in range(max(4, width // 6)):
        x, y = rng.randint(1, width), rng.randint(1, height)
        elapsed = (sweep - x) % width
        if elapsed < 14:
            yield y, x, 93 if elapsed < 3 else 90, "✧" if elapsed < 3 else "·"


def tron(width, height, step, focus):
    horizon = max(1, height * 2 // 3)
    depth = max(1, height - horizon)
    for y in range(horizon, height + 1):
        for lane in range(-7, 8):
            x = round(width / 2 + lane * (1 + (y - horizon) * width / (8 * depth)))
            yield y, x, 34, "│" if lane == 0 else "╱" if lane < 0 else "╲"
    for row in {horizon, horizon + depth // 4, horizon + depth // 2, height}:
        for x in range(1, width + 1):
            yield row, x, 34, "─"
    for bike, color in enumerate((96, 33)):
        left = 1 + bike * width // 2
        span, rise = max(1, width // 2 - 2), max(1, depth - 2)
        perimeter = 2 * (span + rise)
        for tail in range(min(12, perimeter - 1), -1, -1):
            t = (step + bike * span - tail) % perimeter
            x = left + min(t, span) - min(max(0, t - span - rise), span)
            y = horizon + 1 + min(max(0, t - span), rise) - max(0, t - 2 * span - rise)
            trail = "│" if span < t <= span + rise or t > 2 * span + rise else "─"
            yield y, x, color, "◆" if tail == 0 else trail


def cyberpunk(width, height, step, focus):
    rng = random.Random(2077)
    left = 1
    while left <= width:
        span = rng.randint(5, 10)
        roof = height - rng.randint(max(1, height // 6), max(2, height // 2))
        for x in range(left, left + span):
            yield roof, x, 35, "─"
        for y in range(roof + 1, height + 1):
            yield y, left, 35, "│"
            if (y - roof) % 2:
                for x in range(left + 2, left + span - 1, 3):
                    if (x * 7 + y + step // 8) % 5:
                        yield y, x, 36, "▪"
        left += span
    for _ in range(min(150, 4 + width * height // 65)):
        y = (rng.randrange(height) + step) % height
        x = (rng.randrange(width) - y) % width
        yield y + 1, x + 1, 90, "╱"
    for offset, char in enumerate("NEON"):
        if offset != 2 or step % 60 not in (0, 1, 4, 5):
            yield max(1, height * 3 // 4), 3 + offset, 95, char


def terminator(width, height, step, focus):
    cycle, phase = divmod(step, 60)
    # Pause the contact for acquisition, then let it slip the lock.
    def contact(tick):
        travel = cycle * 42 + min(tick, 28) + max(0, tick - 46)
        x = 1 + round((width - 1) * (0.5 + 0.43 * math.sin(travel / 16)))
        y = 2 + round(height * (0.10 + 0.08 * math.cos(travel / 12)))
        return x, y

    x, y = contact(phase)
    aim_x, aim_y = contact(max(0, phase - 1) // 3 * 3 if phase < 46 else phase - 1)
    radius = max(2, 7 - max(0, phase - 24) // 3) if phase < 47 else 7
    for dx, dy, corner in ((-1, -1, "⌜"), (1, -1, "⌝"), (-1, 1, "⌞"), (1, 1, "⌟")):
        yield aim_y + dy, aim_x + dx * radius, 91, corner
    yield y, x, 97, "•"
    yield 1, 1 + step % width, 31, "▾"


def robocop(width, height, step, focus):
    cycle, phase = divmod(step, 96)
    scan = 1 + min(phase, 35) * (height - 1) // 35
    for x in range(1 + step % 4, width + 1, 4):
        yield scan, x, 34, "─"
    x, y = 2 + width * (1 + cycle % 3) // 5, max(2, height // 5)
    if phase > 12:
        for dx, dy, corner in ((-2, -1, "┌"), (2, -1, "┐"), (-2, 1, "└"), (2, 1, "┘")):
            yield y + dy, x + dx, 96, corner
        yield y, x, 97, "+"
    label = "SCAN" if phase < 35 else "MATCH"
    if cycle % 3 == 2 and phase >= 55:
        label = "DIRECTIVE 4" if phase < 73 else "CLASSIFIED"
    for offset, char in enumerate(label):
        yield 2, max(1, width - len(label)) + offset, 96, char


def blade_runner(width, height, step, focus):
    fly_x = step // 2 % (width + 8) - 3
    fly_y = max(2, height // 6)
    sign_x = max(3, width // 4)
    for x in range(1, width + 1):
        tower = (x - 1) // 8
        roof = height - (2 + (tower * 13 + 3) % max(3, height // 2))
        yield roof, x, 90, "─"
        if x % 8 == 1:
            for y in range(roof + 1, height + 1):
                yield y, x, 90, "│"
    for y in range(fly_y + 1, height + 1):
        reach = y - fly_y
        center = fly_x + reach
        for x in range(center - reach // 3, center + reach // 3 + 1):
            if (3 * x + 5 * y + step) % 11 == 0:
                yield y, x, 36, "╱"
    for offset, char in enumerate("•━•"):
        yield fly_y, fly_x + offset, 93, char
    eye = "─────" if 0 <= fly_x - sign_x <= 1 else "◁─◉─▷"
    for offset, char in enumerate(eye):
        yield max(2, height * 3 // 4), sign_x + offset, 95, char


SCENES = {scene.__name__: scene for scene in
          (star_wars, star_trek, tron, cyberpunk, terminator, robocop, blade_runner)}


BACKGROUNDS = ("matrix", *SCENES)


def theme_table(setting):
    styles = {
        "matrix": ("", "92"), "star_wars": ("", "93"),
        "star_trek": ("", "94"), "tron": ("", "96"),
        "cyberpunk": ("", "95"), "terminator": ("", "91"),
        "robocop": ("", "37"), "blade_runner": ("", "38;5;208"),
        "random": ("", "38;5;141"), "off": ("", "90"),
    }
    selected = setting if setting in styles else "off"
    for name in (*BACKGROUNDS, "random", "off"):
        icon, tone = styles[name]
        label = f"{icon}  {name}"
        if not os.environ.get("NO_COLOR"):
            label = f"\033[{tone}m{label}\033[0m"
        yield ("  " if name == selected else "   ") + label


def active_background(setting, seed, turn):
    if setting == "random":
        order = list(BACKGROUNDS)
        random.Random(seed).shuffle(order)
        return order[turn % len(order)]
    return setting if setting in BACKGROUNDS else "off"


def scene_frames(name, art, frames, columns, lines, first_step, view):
    if "NO_COLOR" in os.environ or not any("█" in row for row in art):
        return frames
    width, height = columns - 1, lines - 1
    protected = matrix_margins(art)
    focus = ((width + 1) / 2, (height + 1) / 2)
    if name == "star_wars" and view == "codex":
        # Locate the leftmost glyph (the Blossom) at the current drawing scale.
        occupied = sorted({x for y, x in protected if 1 <= x <= width})
        left = occupied[0]
        right = next((x for x, nxt in zip(occupied, occupied[1:]) if nxt > x + 1),
                     min(width, left + height))
        focus = ((left + right) / 2, focus[1])
    previous = {}
    records = []
    for index in range(10):
        cells = SCENES[name](width, height, first_step + index, focus)
        current = {(y, x): (color, char) for y, x, color, char in cells
                   if 1 <= x <= width and 1 <= y <= height and (y, x) not in protected}
        base = frames[index] if index < len(frames) else ""
        records.append(background_update(base, previous, current))
        previous = current
    return records


ANTIGRAVITY_ICONS = {
    "Gemini": (".....#..... .....#..... ....###.... ...#####... ..#######.. "
               "########### ..#######.. ...#####... ....###.... .....#..... .....#....."),
    "Claude/GPT": (".....#..... .....#..... ..#######.. .#.......#. ##.##.##.## "
                   "##.##.##.## ##.......## .#.#####.#. .#.......#. ..#######.. ...#...#..."),
}


def antigravity_fullscreen(entries, cols, height):
    # Use the same detailed digits and separated Braille dots as Codex.
    tiles = []
    for label, value, color in entries:
        glyphs = quota_detail_tiles(value, bitmap(ANTIGRAVITY_ICONS[label]))
        tiles.append((["  ".join(row) for row in zip(*glyphs)], color))

    # Compare both layouts in terminal cells, which are roughly twice as tall
    # as they are wide. Leave a blank row between stacked groups.
    best = 0
    art = []
    for bands in ([tiles], [[item] for item in tiles]):
        rows = [join_tiles(band) for band in bands]
        max_y = (height - len(rows) + 1) // sum(len(band) for band in rows)
        max_x = (cols - 1) // max(row_width(band[0], 3) for band in rows)
        x = min(max_x, 2 * max_y)
        if x < 2 or x <= best:
            continue
        best = x
        art = []
        for band in rows:
            if art:
                art.append("")
            art.extend(draw(band, cols, x, (x + 1) // 2))
    return art


def antigravity_entries(groups, colored):
    entries = []
    for token, shade in groups:
        label = "Claude/GPT" if token.startswith("🤖") else "Gemini"
        value = token.lstrip("✦🤖")
        color = int(shade) if colored and shade in ("90", "91", "92", "93") else None
        entries.append((label, value, color))
    return entries


def antigravity_panel(groups, cols, height, colored, *, fullscreen=False):
    """Keep each group's reset and color attached to its quota at any size."""
    width = cols - 1
    entries = antigravity_entries(groups, colored)
    if fullscreen:
        detail = antigravity_fullscreen(entries, cols, height)
        if detail:
            return detail

    tiles = []
    labels = []
    for label, value, color in entries:
        tiles.append((tile(value.replace(" ", ""), label), color))
        title = f"Antigravity {label} {value}"
        if len(title) > width:
            title = f"{label} {value}" if len(label + value) < width else value
        labels.append((title[:width], color))

    # Keep the full countdown in the artwork. Only compact mode needs labels.
    for bands in ([tiles], [[item] for item in tiles]):
        rows = [join_tiles(band) for band in bands]
        vertical = (height - len(rows) + 1) // sum(len(band) for band in rows)
        if vertical < 1:
            break
        horizontal = min(2 * vertical if fullscreen else 3,
                         width // max(row_width(band[0], 3) for band in rows))
        if horizontal:
            art = []
            for band in rows:
                if art:
                    art.append("")
                scale_y = (horizontal + 1) // 2 if fullscreen else min(horizontal, vertical)
                art.extend(draw(band, cols, horizontal, scale_y))
            return art

    if row_width(labels, 3) <= width:
        return draw([labels], cols)
    return draw([(item,) for item in labels[:height]], cols)


def quota_glyphs(label, text, detailed):
    unit = 14
    value = text.replace(" ", "")
    if detailed:
        # Give both icons the full row height, even when the first
        # Braille dots are empty. Keep the digit baselines aligned.
        if label == "Codex":
            logo = tuple(row[::2] for row in codex_logo(unit))
        else:
            logo = bitmap(ANTIGRAVITY_ICONS[label])
        icon = tuple(
            "".join(logo[y * len(logo) // unit][x * len(logo[0]) // unit]
                    for x in range(unit)) for y in range(unit)
        )
        glyphs = quota_detail_tiles(value, icon)
    else:
        glyphs = glyph_tiles(value, label)
    return glyphs


def ia_graphics(entries, cols, height, *, fill=True):
    """Scale every quota from the same grid, reserving a row between groups."""
    width = cols - 1
    row_height = (height + 1) // len(entries) - 1
    for detailed in (True, False):
        unit = 14 if detailed else 5
        if row_height < unit:
            continue
        bands = []
        for label, text, color in entries:
            glyphs = quota_glyphs(label, text, detailed)
            bands.append((glyphs, color))

        gap = 2 if detailed else 1
        span = max(sum(len(g[0]) for g in glyphs) + gap * (len(glyphs) - 1)
                   for glyphs, _ in bands)
        if width < span:
            continue

        if not fill:
            width, row_height = proportional_size(span, unit, width, row_height)

        # Fractional enlargement avoids wasting the space between integer
        # zoom levels. Equal glyphs always have the same pixel dimensions.
        art = []
        for glyphs, color in bands:
            if art:
                art.append("")
            sizes = [len(g[0]) * width // span for g in glyphs]
            natural = sum(len(g[0]) for g in glyphs) + gap * (len(glyphs) - 1)
            spaces = (width if fill else natural * width // span) - sum(sizes)
            gaps = max(1, len(glyphs) - 1)
            columns = []
            for i, (glyph, size) in enumerate(zip(glyphs, sizes)):
                padding = (i * spaces // gaps - (i - 1) * spaces // gaps) if i else 0
                indices = [(2 * x + 1) * len(glyph[0]) // (2 * size) for x in range(size)]
                columns.append([" " * padding + "".join(row[x] for x in indices)
                                for row in glyph])
            pixels = ["".join(row) for row in zip(*columns)]
            rows = [((pixels[(2 * y + 1) * unit // (2 * row_height)], color),)
                    for y in range(row_height)]
            art.extend(draw(rows, cols))
        return art
    return []


def compose_ia(codex, groups, cols, lines, colors, *, fill=True):
    """Share the viewport between the two quota panels without sampling Git."""
    height = lines - 1
    width = cols - 1
    if groups and codex != "֍OFF":
        entries = [("Codex", codex.lstrip("֍"), colors[0])]
        entries.extend(antigravity_entries(groups, colors[0] is not None))
        art = ia_graphics(entries, cols, height, fill=fill)
        if art:
            return center_vertically(art, lines)
        # Switch both providers to text together if any graphic cannot fit.
        labels = [((f"{name} {value}"[:width], shade),) for name, value, shade in entries]
        return center_vertically(draw(labels[:height], cols), lines)

    gap = 1 if height >= 11 else 0
    budget = height - gap
    # Let the active provider use the space left by a disabled one.
    top = 1 if codex == "֍OFF" else max(1, budget - 1)
    upper = ia_graphics([("Codex", codex.lstrip("֍"), colors[0])], cols, top) if fill else []
    if not upper:
        upper = compose("codex", codex, [], cols, top + 1, colors)
    upper = [row for row in upper if row.strip()]
    lower_height = height - len(upper) - gap
    if lower_height < 1:
        return upper
    if groups:
        lower = quota_panel(groups, cols, lower_height, colors[0] is not None, fill)
    else:
        lower = draw([(("Antigravity OFF"[:width], 90 if colors[0] else None),)], cols)
    return center_vertically(upper + [""] * gap + lower, lines)


def quota_panel(groups, cols, height, colored, fill):
    if fill:
        art = ia_graphics(antigravity_entries(groups, colored), cols, height)
        if art:
            return art
    return antigravity_panel(groups, cols, height, colored, fullscreen=True)


def proportional_size(span, rows, width, height):
    # A terminal cell is roughly twice as tall as it is wide.
    width = min(width, round(2 * height * span / rows))
    height = min(height, max(rows, round(width * rows / (2 * span))))
    return width, height


def dashboard_band(tiles, width, height, *, fill=True):
    """Scale a row to the viewport, preserving each indicator's color."""
    # Trim only the outside whitespace of each tile, never its internal gaps.
    parts = trim_band(join_tiles(tiles))
    return scale_parts(parts, width, height, fill=fill)


def scale_parts(parts, width, height, gap=None, *, fill=True):
    if height < len(parts[0]):
        return []
    widths = [len(part[0][0]) for part in parts]
    if gap is None:
        gap = 3 if sum(widths) + 3 * (len(parts) - 1) <= width else 1
    span = sum(widths) + gap * (len(parts) - 1)
    if span > width:
        return []
    cols = width + 1
    if not fill:
        width, height = proportional_size(span, len(parts[0]), width, height)
    # Scale cumulative boundaries to distribute rounding across the row.
    columns = []
    offset = 0
    for part, size in zip(parts, widths):
        start = offset * width // span
        end = (offset + size) * width // span
        offset += size + gap
        pad = offset * width // span - end if offset < span else 0
        xs = [(2 * x + 1) * size // (2 * (end - start)) for x in range(end - start)]
        columns.append([("".join(text[x] for x in xs) + " " * pad, color)
                        for text, color in part])
    pixels = list(zip(*columns))
    rows = [pixels[(2 * y + 1) * len(pixels) // (2 * height)] for y in range(height)]
    return draw(rows, cols, gap=0)


def dashboard_art(args, groups, sample, cols, lines, colors, *, fill):
    """Reserve one column against wrapping and one line between graphic rows."""
    width = cols - 1
    colored = colors[0] is not None
    quotas = antigravity_entries(groups, colored)
    codex = [("Codex", args.codex.lstrip("֍"), colors[0])]
    resources = []
    for index, (name, letter, symbol) in enumerate(RESOURCE_LABELS):
        token = args.resources[index]
        value = token[1:] if token.startswith((letter, symbol)) else token
        resources.append((name, (value or "!").replace("", "!"), colors[index + 1]))

    def quota_tiles(entries, detailed):
        gap = "  " if detailed else " "
        return [([gap.join(row) for row in zip(*quota_glyphs(name, value, detailed))], color)
                for name, value, color in entries]

    # Prefer a single row for each provider and all four resources. Split
    # crowded rows only when the terminal can accommodate the extra height.
    bands = []
    for entries in (quotas, codex, resources):
        if not entries:
            continue
        kind = "resources" if entries is resources else "quota"
        basic = ([(tile(value, name), color) for name, value, color in entries]
                 if kind == "resources" else quota_tiles(entries, False))
        if row_width(join_tiles(basic)[0], 1) > width and len(entries) > 1:
            mid = len(entries) // 2
            bands.extend([(kind, entries[:mid]), (kind, entries[mid:])])
        else:
            bands.append((kind, entries))
    if sample is not None:
        commits = (f"{sample[0]}", GIT_COMMIT_COLOR if colored else None)
        bands.append(("git", [commits, *git_counters(sample, colored)]))

    if lines < 6 * len(bands):
        return []
    art = []
    for index, (kind, entries) in enumerate(bands):
        height = (index + 1) * lines // len(bands) - index * lines // len(bands) - 1
        if art:
            art.append("")
        row = []
        if kind == "quota":
            if height >= 14:
                row = dashboard_band(quota_tiles(entries, True), width, height, fill=fill)
            tiles = quota_tiles(entries, False)
        elif kind == "resources":
            if height >= 9:
                detail = [(resource_tile(name, value), color) for name, value, color in entries]
                row = dashboard_band(detail, width, height, fill=fill)
            tiles = [(tile(value, name), color) for name, value, color in entries]
        else:
            tiles = [(tile(text), shade) for text, shade in entries]
        if not row:
            row = dashboard_band(tiles, width, height, fill=fill)
        if not row:
            return []
        art.extend(row)
    return art


def sample_art(args, size, colors):
    cols, lines = size.columns, size.lines
    groups = getattr(args, "antigravity", [])
    if cols < 2 or lines < 2:
        return []
    fill = getattr(args, "layout", "center") == "fill"
    if args.view == "ia":
        return compose_ia(args.codex, groups, cols, lines, colors, fill=fill)
    if args.view == "codex" and fill:
        art = ia_graphics([("Codex", args.codex.lstrip("֍"), colors[0])], cols, lines - 1)
        if art:
            return art
    if args.view == "antigravity":
        if not groups:
            message = "Antigravity OFF"
            hint = "YAFP_ANTIGRAVITY_CHECK_INTERVAL=300"
            rows = [((message[:cols - 1], colors[0]),)]
            if lines >= 3 and cols > len(hint):
                rows.append(((hint, None),))
            return center_vertically(draw(rows, cols), lines)
        panel = quota_panel(groups, cols, lines - 1, colors[0] is not None, fill)
        return center_vertically(panel, lines)
    if args.view != "all":
        return base_art(args, cols, lines, colors, None, fill=fill)

    sample = git_sample()
    dashboard = dashboard_art(args, groups, sample, cols, lines, colors, fill=fill)
    if dashboard:
        return center_vertically(dashboard, lines)
    if not groups:
        return base_art(args, cols, lines, colors, sample)

    # Leave room for the three five-row bands of Codex, resources and Git.
    budget = max(min(len(groups), lines - 1), lines - 18)
    panel = antigravity_panel(groups, cols, budget, colors[0] is not None)
    body = base_art(args, cols, lines - len(panel), colors, sample)
    while body and not body[0].strip():
        body.pop(0)
    gap = [""] if len(panel) + len(body) < lines - 1 else []
    return center_vertically((panel + gap + body)[:lines - 1], lines)


def base_art(args, cols, lines, colors, sample, *, fill=False):
    if args.view == "git":
        return compose_git(git_sample(), cols, lines, colors[0] is not None, fill=fill)
    if sample is None or cols < 2 or lines < 4:
        return compose(args.view, args.codex, args.resources, cols, lines, colors, fill=fill)

    color = colors[0] is not None
    commits = (f" {sample[0]}", GIT_COMMIT_COLOR if color else None)
    tokens = [commits, *git_counters(sample, color)]
    band = join_tiles([(tile(text.replace(" ", "")), shade) for text, shade in tokens])
    horizontal = (cols - 1) // row_width(band[0], 3)
    # Leave room for two five-row graphics, their separators and the bottom margin.
    vertical = min((lines - 3) // (3 * len(band)), max(1, horizontal // 2))
    if horizontal and vertical:
        footer = draw(band, cols, min(horizontal, 2 * vertical), vertical)
    else:
        footer = draw(pack_git_text(tokens, cols - 1)[:lines - 3], cols, gap=2)
    gap = [""] if lines - len(footer) >= 8 else []
    upper = compose("all", args.codex, args.resources, cols, lines - len(footer) - len(gap), colors)
    while upper and not upper[0].strip():
        upper.pop(0)
    return center_vertically(upper + gap + footer, lines)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--view", choices=("all", "ia", "antigravity", "codex", "resources", "git"), default="all")
    layout = parser.add_mutually_exclusive_group()
    for mode in ("center", "fill"):
        layout.add_argument("--" + mode, dest="layout", action="store_const", const=mode)
    parser.set_defaults(layout="fill" if os.getenv("YAFP_SCREEN_LAYOUT") == "fill" else "center")
    parser.add_argument("--antigravity", nargs=2, action="append", default=[])
    parser.add_argument("--codex", default="֍⟳d⟳h")
    parser.add_argument("--resources", nargs=4, default=("⟳", "⟳", "⟳", "⟳"))
    parser.add_argument("--colors", nargs=5, default=("90", "90", "90", "90", "90"))
    parser.add_argument("--columns", type=int)
    parser.add_argument("--lines", type=int)
    output = parser.add_mutually_exclusive_group()
    output.add_argument("--theme-table", action="store_true")
    output.add_argument("--list-themes", action="store_true")
    output.add_argument("--plain", action="store_true")
    output.add_argument("--frame", action="store_true")
    output.add_argument("--frames", choices=("lines", "json"))
    parser.add_argument("--shine", default="off")
    parser.add_argument("--background", default="off")
    parser.add_argument("--background-seed", type=int, default=0)
    parser.add_argument("--background-turn", type=int, default=0)
    parser.add_argument("--show-background", action="store_true")
    parser.add_argument("--show-layout", action="store_true")
    parser.add_argument("--layout-until", type=float)
    parser.add_argument("--matrix-density", default="low")
    parser.add_argument("--matrix-speed", default="normal")
    parser.add_argument("--matrix-color", default="green")
    parser.add_argument("--matrix-text", default="random")
    parser.add_argument("--step", type=int, default=0)
    parser.add_argument("--sweep-state", default=":0")
    args = parser.parse_args()
    if args.theme_table:
        print(*theme_table(args.background), sep="\n")
        return 0
    if args.list_themes:
        print(*BACKGROUNDS, "random", "off", sep="\n")
        return 0
    if not (args.plain or args.frames) and (not sys.stdin.isatty() or not sys.stdout.isatty()):
        print("yafp-screen requires an interactive terminal.", file=sys.stderr)
        return 1
    colors = tuple(args.colors) if os.environ.get("NO_COLOR") is None else (None,) * 5
    if args.plain or args.frame or args.frames:
        size = terminal_size(args)
        art = sample_art(args, size, colors)
        if args.frames:
            stripe, phase = args.sweep_state.split(":")
            state = [stripe, int(phase)]
            frames = shine_frames(art, args.shine, args.step, state)
            background = active_background(args.background, args.background_seed, args.background_turn)
            if background == "matrix":
                frames = matrix_frames(art, frames, size.columns, size.lines, args.step,
                                       args.matrix_density, args.matrix_color,
                                       args.matrix_text, args.view, args.matrix_speed)
            elif background in SCENES:
                frames = scene_frames(background, art, frames, size.columns, size.lines,
                                      args.step, args.view)
            name = background if args.show_background else ""
            if args.layout_until is not None:
                deadline = timed_layout(frames, size, name, args.layout, args.layout_until,
                                        time.monotonic())
                frames.insert(0, deadline)
            else:
                frames[0] += corner_label(size, name, args.layout if args.show_layout else "")
            if args.shine == "random":
                frames.insert(0, f"{state[0]}:{state[1]}")
            print(json.dumps(frames) if args.frames == "json" else "\n".join(frames))
        elif args.frame:
            write_frame(art, size.lines, corner_label(size, layout=args.layout if args.show_layout else ""))
        else:
            print("\n".join(art))
        return 0
    stream = sys.stdin
    fd = stream.fileno()
    import termios
    old = termios.tcgetattr(fd)
    try:
        mode = termios.tcgetattr(fd)
        mode[3] &= ~(termios.ECHO | termios.ICANON | termios.ISIG)
        mode[6][termios.VMIN] = 0
        mode[6][termios.VTIME] = 0
        termios.tcsetattr(fd, termios.TCSANOW, mode)
        sys.stdout.write("\x1b7\x1b[?1049h\x1b[?25l")
        sys.stdout.flush()
        layout_until = 0
        while True:
            size = terminal_size(args)
            art = sample_art(args, size, colors)
            remaining = layout_until - time.monotonic()
            label = args.layout if args.show_layout or remaining > 0 else ""
            write_frame(art, size.lines, corner_label(size, layout=label))
            import select
            delay = min(1, remaining) if remaining > 0 else 1
            ready, _, _ = select.select([fd], [], [], delay)
            if ready:
                key = os.read(fd, 1)
                if key in (b"f", b"F"):
                    layout_until = time.monotonic() + LAYOUT_SECONDS
                    args.layout = "center" if args.layout == "fill" else "fill"
                if key in (b"q", b"Q", b"\x1b", b"\x03"):
                    break
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)
        sys.stdout.write("\x1b[0m\x1b[?25h\x1b[?1049l\x1b8")
        sys.stdout.flush()
    return 0


def terminal_size(args):
    detected = shutil.get_terminal_size((80, 24))
    return os.terminal_size((args.columns or detected.columns, args.lines or detected.lines))


if __name__ == "__main__":
    raise SystemExit(main())

# Terminal screen

[Documentation index](../README.md#guides)

Run `yafp-screen` to see active Antigravity quotas alongside Codex quotas,
system resources, and Git status. Use `yafp-screen antigravity` or
`yafp-screen-antigravity` to see only the Antigravity groups you selected.
When monitoring is disabled, the combined view omits Antigravity. The
dedicated view shows `OFF` and, if space allows, the setting that enables it.

## Layout and keyboard controls

All six live views start in `center` mode. The renderer centers the artwork
and preserves its proportions as the window changes size. Choose `fill` to
stretch the graphics across the available area. This may change the shape of
the symbols and leave less space for the background.

Press **F** to switch layouts. The lower-right corner shows `center` or
`fill` for three seconds. Each press restarts the timer. If **B** is enabled,
both names appear together (for example, `tron · fill`), then only the
background name remains.
The layout takes priority when space is limited. Use one flag per invocation
to override the configured layout.

```bash
yafp-screen --fill
yafp-screen ia --center
yafp-screen-codex --fill
yafp-screen-antigravity --fill
yafp-screen-resources --center
yafp-screen-git --fill
```

To start expanded by default, put `YAFP_SCREEN_LAYOUT=fill` in `yafp-cfg.bash`
or `yafp-cfg.zsh`, or `$global:YAFP_SCREEN_LAYOUT = 'fill'` in `yafp-cfg.ps1`.
Run `yafp-reload` after editing the file. An unset or unrecognized value
selects `center`. Small windows still use compact text in either mode.

## Quotas and dashboard

To try both groups in your current PowerShell 7 session, run these commands.

```powershell
$global:YAFP_ANTIGRAVITY_CHECK_INTERVAL = 300
$global:YAFP_ANTIGRAVITY_GROUP = 'all'
yafp-screen
```

In Bash or zsh, use the following commands.

```bash
YAFP_ANTIGRAVITY_CHECK_INTERVAL=300
YAFP_ANTIGRAVITY_GROUP=all
yafp-screen
```

The dedicated Antigravity view scales the artwork to the terminal width
and height on each refresh. Large windows use the same detailed digits
and separated Braille dots as the Codex view. With two groups, YAFP
chooses the layout that allows the larger scale.

In `yafp-screen --fill`, Antigravity, Codex, system resources and Git each span
the same usable width. YAFP divides the height among the visible rows,
leaving one blank line between them and one column free to prevent wrapping.
The layout adjusts when the terminal changes size or a row disappears.
Small terminals use compact text when the graphics no longer fit.

Run `yafp-screen-ia` or `yafp-screen ia` to display only Codex and
Antigravity. Codex and each selected Antigravity group get equal-height
rows, with Codex at the top. On every resize, the longest reading sets
the scale for all rows. In `fill` mode, shorter readings spread their symbols
across the same width. If a graphic cannot fit, all rows switch to compact text.
The view skips Git and system resources, respects each provider's refresh
interval and shows `OFF` for a disabled provider. Press **Q** or **Esc**
to return to the prompt.

The top row uses a star for Gemini and a robot for Claude/GPT. Each graph
shows the quota and its reset countdown without a text heading. The two
groups can appear side by side or stacked. If the full graphics do not
fit, compact mode displays the group names and values as text. To save
your settings, see [Antigravity quota settings](MONITORING.md#antigravity-cli).

Inside a Git worktree, including its subdirectories, a separate row displays
the commit count, any commits pending push or pull and the nonzero file counters
from `yafp-screen-git`.
Use `yafp-screen-codex` or `yafp-screen-resources` for a single group, or
`yafp-screen-git` for the current Git worktree. Press
**Q** or **Esc** to return to the prompt.

## Git screen

`yafp-screen-git` (also `yafp-screen git`) centers the Font Awesome
code-fork icon `` beside the number of local commits reachable from `HEAD`.
Both the icon and count appear in bright green in the Git and combined views.
A new repository starts at zero. The count updates while the screen is open.
In `fill` mode, the fork and count fill the available window. When changes or upstream
differences appear, a second full-width row displays their counters.

A yellow upward arrow such as `⇡2` means two local commits are ahead of the
configured upstream. A red downward arrow such as `⇣3` means three upstream
commits are pending pull. Both Git views use the locally stored upstream
reference and show each arrow only when its count is positive.

Both views use the prompt colors for file icons and counts. Modified files
(``) appear in bright yellow, new files (``) in bright cyan and deletions
(``) in bright red. The icons and counts use large block characters when
both rows fit. Only nonzero counts appear. They include staged and
unstaged changes, and each untracked file counts individually. Renames and
conflicts count as modifications. In a small terminal the screen uses the
same icons in compact text. When Git status is unavailable, the screen shows
a gray code-fork icon with a red X in its lower-right corner. The compact
view shows ` ✕`. With `NO_COLOR`, the X keeps the same shape.

## Backgrounds

Run `yafp-screen-themes` to display a framed table of available backgrounds and
modes, one per row. The equivalent command is `yafp-screen themes`.
Each entry has a distinct glyph and color. A check `` marks the configured
mode, including `random` or `off`. Unrecognized settings resolve to `off`.
With `NO_COLOR=1` the symbols and selection remain visible.

![Tron light cycles turning across the terminal grid][tron-preview]

[Watch the eight-background tour (MP4, 48 seconds)][background-tour].
Each scene runs for six seconds in the combined view with the same sample
readings. The name in the lower-right corner is the value to use for
`YAFP_SCREEN_BACKGROUND`.

[tron-preview]: images/yafp-screen-tron.gif
[background-tour]: images/yafp-screen-backgrounds.mp4

Choose a background with `YAFP_SCREEN_BACKGROUND` in any screen view.
For a one-time preview in Bash or zsh, run
`YAFP_SCREEN_BACKGROUND=tron yafp-screen`. In PowerShell, set
`$global:YAFP_SCREEN_BACKGROUND = 'tron'` and run `yafp-screen`.

| Value | Animation |
| --- | --- |
| `matrix` | Falling character streams with bright heads and fading trails. |
| `star_wars` | Accelerating stars and short hyperspace streaks. |
| `star_trek` | Corner scanner arcs, a moving scan line and fading contacts. |
| `tron` | Two light cycles with right-angle trails on a perspective grid. |
| `cyberpunk` | Rain over rooftops, lit windows and a flickering neon sign. |
| `terminator` | A red reticle follows a contact, locks on, then loses it. |
| `robocop` | A blue visor scans contacts and flashes a classified directive. |
| `blade_runner` | A spinner lights up rain above a blinking neon eye. |
| `random` | Cycle through Matrix and all seven scenes in shuffled order. |
| `off` | Display the indicators on a plain background (default). |

Press **B** to toggle the active background name in the lower-right corner.
In `random` mode the scene changes every 15 samples (about 15 seconds).
Each screen session shuffles its own playlist.

These scenes share the drawing margins and shine effects with Matrix.
Compact text mode and `NO_COLOR` keep the display static. Select `off` to
disable the background.

Set `YAFP_SCREEN_BACKGROUND=matrix` in Bash or zsh, or
`$global:YAFP_SCREEN_BACKGROUND = 'matrix'` in PowerShell, to show sparse
character streams behind the drawings. Each stream falls at its own
speed, with a bright head and a short darker trail. The rain leaves two
columns on either side of the artwork and one row above and below it.
Use it alone or with any shine mode, including `random`. The background
defaults to `off`. The compact text view and `NO_COLOR` disable the rain.

## Matrix settings

`YAFP_SCREEN_MATRIX_DENSITY` controls the number of streams: choose `low`
(default), `medium`, or `high`. `YAFP_SCREEN_MATRIX_COLOR` sets their hue:
`green` (default), `cyan`, `blue`, `magenta`, `yellow`, or `red`. The head
uses the terminal's bright shade and the trail uses its standard shade.
Unrecognized values fall back to the respective defaults.

`YAFP_SCREEN_MATRIX_SPEED` controls how fast the rain falls. Use `slow` for
half speed, `normal` (default), or `fast` for double speed. The shine and
metric refresh intervals are independent of this setting.

Set `YAFP_SCREEN_MATRIX_TEXT=labels` (PowerShell:
`$global:YAFP_SCREEN_MATRIX_TEXT = 'labels'`) to make words fall in the rain.
The IA view uses `CODEX` and `ANTIGRAVITY`. The Git view shows `GIT` and
the Codex view shows `CODEX`. The resources view
cycles through `CPU`, `MEMORY`, `SWAP`, and `DISK`. The combined view uses
the Codex and resource labels. Each
word reads from top to bottom, with its last letter bright. Choose `ai` for
English AI terms such as `TOKENS`, `PROMPT`, `VECTOR`, and `LLM` in every
view. The default
`random` uses the original mix of letters, numbers, and symbols.

## Shine effects

To enable the metallic shine, add `YAFP_SCREEN_SHINE=diagonal` to
`yafp-cfg.bash` or `yafp-cfg.zsh`. In `yafp-cfg.ps1`, use
`$global:YAFP_SCREEN_SHINE = 'diagonal'`. Run `yafp-reload`, then open
`yafp-screen`. Choose a stripe orientation and sweep direction:

- `diagonal-45` slopes upward to the right (`/`).
- `diagonal-135` slopes downward to the right (`\`). The original `diagonal`
  setting is an alias for this mode.
- `vertical-right` and `vertical-left` move a vertical stripe right or left.
- `horizontal-down` and `horizontal-up` move a horizontal stripe down or up.
- `random` picks one of the six stripes for each pass. After the sweep and
  its pause, it picks a different stripe. The separate `point` mode is
  excluded from the draw.

Both diagonal stripes sweep to the right. The angles describe the character
grid: one row per column. The visible angle depends on the font's cell size.
Each stripe pauses between passes. With `point`, a single white block crosses
each row, reversing direction on the next. Each block regains its color
as the highlight passes. The default is `off`. The compact text view and
sessions with `NO_COLOR` stay static.

## Views and terminal requirements

Run `yafp-screen` from Bash, zsh, or PowerShell 7 to view the live Codex quota
above CPU, RAM, SWAP, and disk. Select `yafp-screen-codex` or
`yafp-screen-resources` to show one group. These are shortcuts for
`yafp-screen codex` and `yafp-screen resources`. The renderer uses block-character
art, including a chip, memory grid, opposing swap arrows, disk, and Codex swirl.
The combined and Codex views draw the hourglass in block art or show `` in
compact text mode. Countdown digits use the 5×5 PixelFont from TheGiftOfLife.
Braille levels retain their two-column, four-row dot matrix. Glyph rows stay
horizontally aligned. The Codex-only and combined views center the
drawing on both axes. In larger windows they use separated Braille dots and
a countdown with a dotted zero. The OpenAI Blossom grows with the digits and
uses individual terminal cells to show its crossings. Smaller windows use a
compact swirl.
The resources view uses each metric’s prompt color. In `fill` mode, it
uses the available width and height.
When there is room, it draws separate dots for each Braille level.

The screen reuses YAFP's resource and Codex collectors and their configured
intervals. Local countdowns advance once per second. Resize the terminal to
reflow the centered layout; wide windows keep all four resource pairs on one
row, while narrower windows switch to two pairs per row and then a compact
view with shorter labels as needed. Press `q`, `Esc`, or `Ctrl+C` to return.
The previous screen, cursor,
colors, and input mode are restored on exit. Both input and output must be an
interactive terminal. The on-demand renderer requires Python 3 and is not
loaded during normal prompt startup.

#!/usr/bin/env bash
unset NO_COLOR
# Exercise the shared context under Bash and native zsh without network access.
if [ -n "${ZSH_VERSION:-}" ]; then emulate -LR zsh -o KSH_ARRAYS; fi
set -eo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "$0")/.." && pwd)"
TEST_ROOT=$(mktemp -d)
export TERM=xterm-256color YAFP_NO_INSTALL_HOOKS=1 YAFP_METRICS_DISABLED=1
cleanup() { yafp_antigravity_cleanup; rm -rf -- "$TEST_ROOT"; }
trap cleanup EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
contains() { case "$1" in *"$2"*) ;; *) fail "$3: $1" ;; esac; }
plain_prompt() {
    if [ -n "${ZSH_VERSION:-}" ]; then out="$(print -Pr -- "$out")"
    else out=${out//\\[/}; out=${out//\\]/}; out=${out//\\e/$'\033'}
    fi
    yafp_strip_terminal_styles "$out"
    out=$yafp_plain_text
}
cp "$ROOT_DIR/yafp-ps1.bash" "$ROOT_DIR/yafp-ps1.zsh" "$TEST_ROOT/"
cp -R "$ROOT_DIR/themes" "$ROOT_DIR/scripts" "$TEST_ROOT/"
sed '/^YAFP_THEME=/d' "$ROOT_DIR/yafp-cfg.bash.example" > "$TEST_ROOT/yafp-cfg.bash"
sed '/^YAFP_THEME=/d' "$ROOT_DIR/yafp-cfg.zsh.example" > "$TEST_ROOT/yafp-cfg.zsh"
YAFP_CONFIG_FILE="$TEST_ROOT/yafp-cfg.zsh"
if [ -n "${ZSH_VERSION:-}" ]; then . "$TEST_ROOT/yafp-ps1.zsh"
else . "$TEST_ROOT/yafp-ps1.bash"
fi
YAFP_ANTIGRAVITY_CHECK_INTERVAL=0
yafp_antigravity_context
[ -z "$yafp_ctx_antigravity" ] || fail disabled
cat > "$TEST_ROOT/agy" <<'EOF'
#!/bin/sh
[ "$*" = 'usage --json' ] || exit 1
cat "$AGY_FIXTURE"
EOF
chmod +x "$TEST_ROOT/agy"
export AGY_FIXTURE="$ROOT_DIR/tests/fixtures/antigravity.json"
if [ -n "${MSYSTEM:-}" ]; then
    cp "$AGY_FIXTURE" "$TEST_ROOT/usage.json"
    printf '%s\r\n' '@echo off' 'type "%~dp0usage.json"' > "$TEST_ROOT/agy.cmd"
    export PYTHONIOENCODING=utf-8
fi
export PATH="$TEST_ROOT:$PATH"
YAFP_ANTIGRAVITY_CHECK_INTERVAL=300
YAFP_ANTIGRAVITY_GROUP=all
yafp_ctx_codex_token=unchanged
yafp_antigravity_context
worker=$YAFP_ANTIGRAVITY_PID
yafp_antigravity_context
[ "$worker" = "$YAFP_ANTIGRAVITY_PID" ] || fail duplicate
for ((i=0; i<100; i++)); do
    [ ! -f "$YAFP_ANTIGRAVITY_DIR/sample" ] || break
    sleep 0.05
done
yafp_antigravity_context
contains "$yafp_ctx_antigravity" '✦29% ' tie
contains "$yafp_ctx_antigravity" ' · 🤖0%' weekly
[ "$yafp_ctx_codex_token" = unchanged ] || fail isolation
out=$(theme_render_ai)
plain_prompt
contains "$out" '↤[✦29%' frame
contains "$out" '┊🤖0%]' reset
yafp_ctx_codex='֍70%' yafp_ctx_codex_token='֍70%' yafp_ctx_codex_color=92
for theme in default minimal light; do
    YAFP_THEME=$theme
    load_theme
    theme_build
    frame=$cSeparator
    [ "$theme" != default ] || frame=$cGit
    close='\]'
    [ -z "${ZSH_VERSION:-}" ] || close='%}'
    for setting in '' '┊' '│' '%' 'bad' $'\n'; do
        YAFP_AI_SEPARATOR=$setting
        case "$setting" in '│'|'%') sep=$setting ;; *) sep='┊' ;; esac
        out=$(theme_render_ai)
        contains "$out" "$frame$close$sep" "separator color $theme"
        plain_prompt
        [ "$out" = "↤[֍70%$sep${yafp_ctx_antigravity_tokens[0]}${sep}🤖0%]" ] || fail "$theme: $out"
    done
done
unset YAFP_AI_SEPARATOR
yafp_ctx_codex=''
out=$(yafp-antigravity --debug)
contains "$out" 'Duration' debug
out=$(yafp-antigravity)
contains "$out" $'\033[92m ok' state
contains "$out" $'\033[93m29%' yellow
contains "$out" $'\033[91m0%' red
contains "$out" $'\033[92m72%' green
yafp_strip_terminal_styles "$out"
out=$yafp_plain_text
for item in '✦ Gemini' '🤖 Claude/GPT' '        Reset: ' '    Remaining: 0%' '      5 Hours: 72%' '       Weekly: 29%'; do
    contains "$out" "$item" report
done
case "$out" in *Duration*|*Worker*) fail diagnostics ;; esac
(
    YAFP_CODEX_ATTEMPT=$SECONDS
    YAFP_CODEX_CHECK_INTERVAL=86400
    COLUMNS=160
    out=$(yafp-ia --debug)
    case "$out" in *yafp-codex*yafp-antigravity*Duration*Duration*) ;; *) fail 'Combined AI diagnostics' ;; esac
    contains "$out" '✦ Gemini' 'First group label'
    contains "$out" '🤖 Claude/GPT' 'Second group label'
    contains "$out" $'\033[93m29%' 'Combined color'
    YAFP_ANTIGRAVITY_GROUP=gemini
    NO_COLOR=1
    out=$(yafp-ia)
    border=${out%%$'\n'*}
    contains "$border" '┐  ┌' 'Side-by-side reports'
    case "$out" in *Gemini*) fail 'Redundant Gemini heading' ;; esac
    case "$out" in *'Reset:'*'Reset:'*'State:'*'State:'*) ;; *) fail 'Aligned fields' ;; esac
    COLUMNS=$((${#border} + 1))
    [ "$(yafp-ia)" = "$out" ] || fail 'Exact fit'
    COLUMNS=${#border}
    [ "$(yafp-ia)" = "$(yafp-codex; yafp-antigravity)" ] || fail 'Stacked reports'
    YAFP_ANTIGRAVITY_CHECK_INTERVAL=86401
    [ "$(yafp-ia)" = "$(yafp-codex)" ] || fail 'Codex only'
    YAFP_CODEX_CHECK_INTERVAL=bad
    YAFP_ANTIGRAVITY_CHECK_INTERVAL=300
    [ "$(yafp-ia)" = "$(yafp-antigravity)" ] || fail 'Antigravity only'
    YAFP_CODEX_CHECK_INTERVAL=0 YAFP_ANTIGRAVITY_CHECK_INTERVAL=0
    [ -z "$(yafp-ia)" ] || fail 'Disabled AI reports'
)
YAFP_ANTIGRAVITY_GROUP=third-party
YAFP_ANTIGRAVITY_VALUE_STYLE=symbols
YAFP_ANTIGRAVITY_PERCENT_AT_OR_BELOW=0
yafp_antigravity_context
[ "$yafp_ctx_antigravity" = '🤖0%' ] || fail threshold
YAFP_ANTIGRAVITY_GROUP=gemini
yafp_antigravity_context
contains "$yafp_ctx_antigravity" '✦⣄' symbols
out=$(python3 "$YAFP_ROOT/scripts/unix/screen/render.py" --plain --lines 4 --view antigravity --antigravity '✦29%' 93)
contains "$out" 'Antigravity Gemini 29%' screen
printf 'ok 1\n- - - -\n0 - 0 -\n' > "$YAFP_ANTIGRAVITY_DIR/sample"
yafp_antigravity_context
[ "$yafp_ctx_antigravity" = '✦dh' ] || fail missing
printf 'invalid-response 1\n- - - -\n- - - -\n' > "$YAFP_ANTIGRAVITY_DIR/sample"
yafp_antigravity_context
[ "$yafp_ctx_antigravity_state" = invalid-response ] || fail malformed
printf '%s\n' 'ok - Antigravity groups and cached quota'

#!/usr/bin/env bash
# Keep one worker and one atomic sample across reloads and group changes.
yafp_antigravity_group() {
    local label="$1" icon="$2" value=- deadline=- short=- weekly=- extra item
    local yafp_ctx_codex_token='' yafp_ctx_codex_color=90 yafp_ctx_codex_reset_text=''
    if [ "$yafp_ctx_antigravity_state" = ok ]; then
        IFS=' ' read -r value deadline short weekly extra <<< "$3" || value=-
        for item in "$value" "$short" "$weekly"; do
            case "$item" in -|0|[1-9]|[1-9][0-9]|100) ;; *) value=- short=- weekly=- ;; esac
        done
        case "$deadline" in ''|*[!0-9]*|0?*|???????????*) deadline=- ;; esac
        [ -z "$extra" ] || value=-
    fi
    yafp_codex_segment "$value" "${YAFP_ANTIGRAVITY_VALUE_STYLE:-percent}" "${YAFP_ANTIGRAVITY_PERCENT_AT_OR_BELOW:-}"
    local token="$icon${yafp_ctx_codex_token#֍}"
    if [ "$yafp_ctx_antigravity_state" = pending ]; then
        token="${icon}⟳d⟳h" yafp_ctx_codex_color=90
    elif [ "$value" != - ] && [ "$deadline" != - ]; then
        yafp_codex_format_reset "$((deadline - SECONDS))"
        case "$token" in *%) token+=' ' ;; esac
        token+="$yafp_ctx_codex_reset_text"
    fi
    [ -z "$yafp_ctx_antigravity" ] || yafp_ctx_antigravity+=' · '
    yafp_ctx_antigravity+="$token"
    yafp_ctx_antigravity_tokens+=("$token")
    yafp_ctx_antigravity_colors+=("$yafp_ctx_codex_color")
    yafp_ctx_antigravity_rows+=("$label $short $weekly $value ${yafp_ctx_codex_reset_text:--}")
}

yafp_antigravity_context() {
    if [ -n "${ZSH_VERSION:-}" ]; then emulate -L zsh -o KSH_ARRAYS; fi
    local interval=${YAFP_ANTIGRAVITY_CHECK_INTERVAL:-0} group=${YAFP_ANTIGRAVITY_GROUP:-gemini}
    local state='' duration='' first='' second='' running=0
    yafp_ctx_antigravity='' yafp_ctx_antigravity_state=disabled yafp_ctx_antigravity_rows=()
    yafp_ctx_antigravity_tokens=() yafp_ctx_antigravity_colors=() yafp_ctx_antigravity_duration=-
    case "$interval" in ''|*[!0-9]*|0*|??????*) return 0 ;; esac
    [ "$interval" -le 86400 ] || return 0
    case "$group" in gemini|third-party|all) ;; *) group=gemini ;; esac
    if [ -n "${YAFP_ANTIGRAVITY_DIR:-}" ] && [ -r "$YAFP_ANTIGRAVITY_DIR/sample" ]; then
        {
            read -r state duration && IFS= read -r first && IFS= read -r second
        } < "$YAFP_ANTIGRAVITY_DIR/sample" || state=invalid-response
        case "$duration" in ''|*[!0-9]*) ;; *) yafp_ctx_antigravity_duration=$duration ;; esac
    fi
    if [ -n "${YAFP_ANTIGRAVITY_PID:-}" ] && kill -0 "$YAFP_ANTIGRAVITY_PID" 2>/dev/null; then
        running=1
    else
        YAFP_ANTIGRAVITY_PID=''
        if [ -z "${YAFP_ANTIGRAVITY_ATTEMPT:-}" ] || [ "$((SECONDS - YAFP_ANTIGRAVITY_ATTEMPT))" -ge "$interval" ]; then
            YAFP_ANTIGRAVITY_ATTEMPT=$SECONDS
            if [ -z "${YAFP_ANTIGRAVITY_DIR:-}" ] || [ ! -d "$YAFP_ANTIGRAVITY_DIR" ]; then
                YAFP_ANTIGRAVITY_DIR=$(mktemp -d "${TMPDIR:-/tmp}/yafp-agy.XXXXXXXX" 2>/dev/null) || return 0
            fi
            {
                if [ -n "${ZSH_VERSION:-}" ]; then
                    yafp_zsh_antigravity_start_worker
                else
                    bash "$YAFP_ROOT/scripts/unix/antigravity/collect.bash" \
                        "$YAFP_ANTIGRAVITY_DIR/sample" "$SECONDS" </dev/null &
                    YAFP_ANTIGRAVITY_PID=$!
                    disown "$YAFP_ANTIGRAVITY_PID" 2>/dev/null || true
                fi
            } >/dev/null 2>&1
            running=1
        fi
    fi
    case "$state" in
        ok|missing-cli|missing-python|timeout|invalid-response|no-valid-limits|cli-error) yafp_ctx_antigravity_state=$state ;;
        *) yafp_ctx_antigravity_state=unavailable
           if [ "$running" = 1 ]; then yafp_ctx_antigravity_state=pending; fi ;;
    esac
    [ "$group" = third-party ] || yafp_antigravity_group Gemini ✦ "$first"
    [ "$group" = gemini ] || yafp_antigravity_group Claude/GPT 🤖 "$second"
}

yafp-antigravity() {
    if [ -n "${ZSH_VERSION:-}" ]; then emulate -L zsh -o KSH_ARRAYS; fi
    case "$#:${1:-}" in 0:|1:--debug) ;; *) printf '%s\n' 'Usage: yafp-antigravity [--debug]' >&2; return 2 ;; esac
    yafp_antigravity_context
    yafp_antigravity_report "$@"
}

yafp_antigravity_report() {
    local report row label short weekly value reset icon color field
    case "$yafp_ctx_antigravity_state" in
        ok) icon='' color=92 ;;
        pending) icon='' color=93 ;;
        disabled) icon='' color=90 ;;
        missing-cli|missing-python) icon='' color=93 ;;
        timeout) icon='' color=91 ;;
        *) icon='' color=91 ;;
    esac
    printf -v report '        State: \033[%sm%s %s\033[0m' "$color" "$icon" "$yafp_ctx_antigravity_state"
    for row in "${yafp_ctx_antigravity_rows[@]}"; do
        IFS=' ' read -r label short weekly value reset <<< "$row"
        icon='✦'
        [ "$label" = Gemini ] || icon='🤖'
        printf -v field '\n\033[96m%s %s\033[0m' "$icon" "$label"
        report+="$field"
        color=93
        if [ "$reset" = - ]; then reset='' color=90; fi
        printf -v field '\n        Reset: \033[%sm%s\033[0m' "$color" "$reset"
        report+="$field"
        yafp_ai_percentage '    Remaining' "$value"
        yafp_ai_percentage '      5 Hours' "$short"
        yafp_ai_percentage '       Weekly' "$weekly"
    done
    if [ "${1:-}" = --debug ]; then
        report+=$'\n'"        Worker: ${YAFP_ANTIGRAVITY_PID:-idle}"
        report+=$'\n'"      Duration: ${yafp_ctx_antigravity_duration}ms"
    fi
    . "$YAFP_ROOT/scripts/unix/preview/lib/frame.bash" || return
    yafp_preview_frame "$report" '' fit-content '✦ yafp-antigravity'
    if [ "$yafp_ctx_antigravity_state" = disabled ]; then
        printf '%s\n' 'Antigravity quota disabled. Set YAFP_ANTIGRAVITY_CHECK_INTERVAL=300.'
    fi
}

yafp_antigravity_cleanup() {
    [ -z "${YAFP_ANTIGRAVITY_PID:-}" ] || kill "$YAFP_ANTIGRAVITY_PID" 2>/dev/null || true
    if [ -n "${YAFP_ANTIGRAVITY_DIR:-}" ]; then
        rm -f -- "$YAFP_ANTIGRAVITY_DIR/sample" "$YAFP_ANTIGRAVITY_DIR/sample.tmp" 2>/dev/null
        rmdir -- "$YAFP_ANTIGRAVITY_DIR" 2>/dev/null || true
    fi
    YAFP_ANTIGRAVITY_DIR='' YAFP_ANTIGRAVITY_PID='' YAFP_ANTIGRAVITY_ATTEMPT=''
}

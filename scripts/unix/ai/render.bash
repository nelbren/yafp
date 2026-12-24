#!/usr/bin/env bash
# Keep prompt escapes out of the user-supplied delimiter.
yafp_ai_separator() {
    case "${YAFP_AI_SEPARATOR:-}" in
        [[:cntrl:]]|\\|'$'|'`') yafp_ai_delimiter='┊' ;;
        ?) yafp_ai_delimiter=$YAFP_AI_SEPARATOR ;;
        *) yafp_ai_delimiter='┊' ;;
    esac
}

theme_render_ai() {
    if [ -n "${ZSH_VERSION:-}" ]; then emulate -L zsh -o KSH_ARRAYS; fi
    local tokens=() colors=() token color i=0 prefix='↤[' yafp_ai_delimiter
    local open='\[' close='\]' frame="$cSeparator"
    if [ -n "${yafp_ctx_codex:-}" ]; then
        tokens+=("$yafp_ctx_codex_token")
        colors+=("$yafp_ctx_codex_color")
    fi
    if [ -n "${yafp_ctx_antigravity:-}" ]; then
        tokens+=("${yafp_ctx_antigravity_tokens[@]}")
        colors+=("${yafp_ctx_antigravity_colors[@]}")
    fi
    [ "${#tokens[@]}" -gt 0 ] || return 0
    yafp_ai_separator
    [ "${YAFP_THEME_NAME:-}" != default ] || frame=$cGit
    if [ -n "${ZSH_VERSION:-}" ]; then open='%{'; close='%}'; fi
    for token in "${tokens[@]}"; do
        if [ -n "${ZSH_VERSION:-}" ]; then
            token=${token//\%/%%}
            prefix=${prefix//\%/%%}
        fi
        printf -v color '\033[0;%sm' "${colors[$i]}"
        printf '%s' "$open$frame$close$prefix$open$color$close$token"
        prefix=$yafp_ai_delimiter
        i=$((i + 1))
    done
    printf '%s' "$open$frame$close]$open"$'\033[0m'"$close"
}

# Append to the command's local report only when requested.
yafp_ai_percentage() {
    local value="$2" field color=90
    local yafp_ctx_codex_token='' yafp_ctx_codex_color=90
    if [ "$value" = - ]; then
        value=''
    else
        yafp_codex_segment "$value" percent
        color=$yafp_ctx_codex_color
        value+='%'
    fi
    printf -v field '\n%s: \033[%sm%s\033[0m' "$1" "$color" "$value"
    report+="$field"
}

yafp_ai_enabled() {
    case "$1" in ''|*[!0-9]*|0*|??????*) return 1 ;; esac
    [ "$1" -le 86400 ]
}

yafp_ai_reports() {
    if [ -n "${ZSH_VERSION:-}" ]; then emulate -L zsh -o KSH_ARRAYS; fi
    local columns=${COLUMNS:-80} left_width right_width line i=0 pad
    local left=() right=() yafp_plain_text
    # The top borders are one cell per character, regardless of body glyphs.
    yafp_strip_terminal_styles "${1%%$'\n'*}"
    left_width=${#yafp_plain_text}
    yafp_strip_terminal_styles "${2%%$'\n'*}"
    right_width=${#yafp_plain_text}
    case "$columns" in ''|*[!0-9]*) columns=80 ;; esac
    if [ "$columns" -le $((left_width + right_width + 2)) ]; then
        printf '%s\n%s\n' "$1" "$2"
        return
    fi
    while IFS= read -r line; do left+=("$line"); done <<< "$1"
    while IFS= read -r line; do right+=("$line"); done <<< "$2"
    # For Gemini alone, align Reset and State with Codex and omit the group row.
    if [[ "${right[4]:-}" == *'✦ Gemini'* && "$2" != *'Claude/GPT'* ]]; then
        right=("${right[@]:0:3}" "${right[5]}" "${right[3]}" "${right[@]:6}")
    fi
    printf -v pad '%*s' "$left_width" ''
    while [ "$i" -lt "${#right[@]}" ]; do
        printf '%s  %s\n' "${left[$i]:-$pad}" "${right[$i]}"
        i=$((i + 1))
    done
    while [ "$i" -lt "${#left[@]}" ]; do
        printf '%s\n' "${left[$i]}"
        i=$((i + 1))
    done
}

yafp-ia() {
    case "$#:${1:-}" in
        0:|1:--debug) ;;
        *) printf '%s\n' 'Usage: yafp-ia [--debug]' >&2; return 2 ;;
    esac
    if yafp_ai_enabled "${YAFP_CODEX_CHECK_INTERVAL:-0}"; then
        if ! yafp_ai_enabled "${YAFP_ANTIGRAVITY_CHECK_INTERVAL:-0}"; then
            yafp-codex "$@"
            return
        fi
        # Start workers in the caller's shell. Capture only the formatted reports.
        local codex_frame agy_frame
        yafp_codex_context
        yafp_antigravity_context
        codex_frame=$(yafp_codex_report "$@") || return
        agy_frame=$(yafp_antigravity_report "$@") || return
        yafp_ai_reports "$codex_frame" "$agy_frame"
    elif yafp_ai_enabled "${YAFP_ANTIGRAVITY_CHECK_INTERVAL:-0}"; then
        yafp-antigravity "$@"
    fi
}

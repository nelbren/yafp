#!/usr/bin/env bash
set -u

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." >/dev/null && pwd)"
CONFIG_PATH="$ROOT_DIR/yafp-cfg.bash"
STRICT=0
PASS_COUNT=0
WARNING_COUNT=0
ERROR_COUNT=0
DOCTOR_PREFIX=''

print_usage() {
    printf 'Usage: %s [--config PATH] [--strict]\n' "${0##*/}"
}

doctor_pass() {
    local message

    PASS_COUNT=$((PASS_COUNT + 1))
    message="${DOCTOR_PREFIX}✅ $1"
    if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
        printf '\033[32m%s\033[0m\n' "$message"
    else
        printf '%s\n' "$message"
    fi
}

doctor_warning() {
    local message

    WARNING_COUNT=$((WARNING_COUNT + 1))
    message="${DOCTOR_PREFIX}⚠️ $1"
    if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
        printf '\033[33m%s\033[0m\n' "$message"
    else
        printf '%s\n' "$message"
    fi
}

doctor_error() {
    local message

    ERROR_COUNT=$((ERROR_COUNT + 1))
    message="${DOCTOR_PREFIX}❌ $1"
    if [ -t 2 ] && [ -z "${NO_COLOR:-}" ]; then
        printf '\033[31m%s\033[0m\n' "$message" >&2
    else
        printf '%s\n' "$message" >&2
    fi
}

check_command() {
    local command_name="$1"
    local requirement="$2"

    if command -v "$command_name" >/dev/null 2>&1; then
        doctor_pass "Command available: $command_name"
    elif [ "$requirement" = 'required' ]; then
        doctor_error "Required command missing: $command_name"
    else
        doctor_warning "Optional quality command missing: $command_name"
    fi
}

check_binary_option() {
    local name="$1"
    local value="$2"

    case "$value" in
        0|1)
            doctor_pass "$name is valid: $value"
            ;;
        '')
            doctor_warning "$name is not configured"
            ;;
        *)
            doctor_error "$name must be 0 or 1; found: $value"
            ;;
    esac
}

check_configuration() {
    local output
    local darkc=''
    local clock=''
    local osc133=''
    local remote_interval=''
    local codex_interval='' codex_values=''
    local agy_interval='' agy_values='' agy_group='' agy_threshold=''
    local resource_interval=''
    local resource_labels='' resource_values=''
    local remote_countdown_style=''
    local status_progress_style=''
    local devel=''
    local auto_reload=''
    local stats_on_exit=''
    local theme=''
    local repos=''
    local title=''
    local error=''
    local pvenv=''
    local developer_prefix=''
    local production_prefix=''
    local key
    local value

    printf '│   ├── 📄 yafp-cfg.bash.example\n'
    DOCTOR_PREFIX='│   │   └── '
    if [ ! -f "$ROOT_DIR/yafp-cfg.bash.example" ]; then
        doctor_error 'Configuration template missing: yafp-cfg.bash.example'
    else
        doctor_pass 'Configuration template found'
    fi

    printf '│   └── 📄 %s\n' "$CONFIG_PATH"
    DOCTOR_PREFIX='│       ├── '
    if [ ! -f "$CONFIG_PATH" ]; then
        doctor_error 'Personal configuration missing'
        DOCTOR_PREFIX='│       └── '
        doctor_warning 'Create it with: cp yafp-cfg.bash.example yafp-cfg.bash'
        return
    fi
    doctor_pass 'Personal configuration found'

    if ! bash -n "$CONFIG_PATH"; then
        DOCTOR_PREFIX='│       └── '
        doctor_error 'Invalid Bash configuration syntax'
        return
    fi
    doctor_pass 'Bash configuration syntax is valid'

    if ! output="$(bash -c '
        # shellcheck disable=SC1090
        source "$1"
        printf "__YAFP_DARKC=%s\n" "${YAFP_DARKC-}"
        printf "__YAFP_CLOCK=%s\n" "${YAFP_CLOCK-}"
        printf "__YAFP_OSC133=%s\n" "${YAFP_OSC133-}"
        printf "__YAFP_REMOTE_CHECK_INTERVAL=%s\n" \
            "${YAFP_REMOTE_CHECK_INTERVAL-}"
        printf "__YAFP_CODEX_CHECK_INTERVAL=%s\n" "${YAFP_CODEX_CHECK_INTERVAL-0}"
        printf "__YAFP_ANTIGRAVITY_CHECK_INTERVAL=%s\n" "${YAFP_ANTIGRAVITY_CHECK_INTERVAL-0}"
        printf "__YAFP_CODEX_VALUE_STYLE=%s\n" "${YAFP_CODEX_VALUE_STYLE-percent}"
        printf "__YAFP_ANTIGRAVITY_VALUE_STYLE=%s\n" "${YAFP_ANTIGRAVITY_VALUE_STYLE-percent}"
        printf "__YAFP_ANTIGRAVITY_GROUP=%s\n" "${YAFP_ANTIGRAVITY_GROUP-gemini}"
        printf "__YAFP_ANTIGRAVITY_PERCENT_AT_OR_BELOW=%s\n" "${YAFP_ANTIGRAVITY_PERCENT_AT_OR_BELOW-}"
        printf "__YAFP_RESOURCE_CHECK_INTERVAL=%s\n" \
            "${YAFP_RESOURCE_CHECK_INTERVAL-0}"
        printf "__YAFP_RESOURCE_LABEL_STYLE=%s\n" "${YAFP_RESOURCE_LABEL_STYLE-letters}"
        printf "__YAFP_RESOURCE_VALUE_STYLE=%s\n" "${YAFP_RESOURCE_VALUE_STYLE-percent}"
        printf "__YAFP_REMOTE_COUNTDOWN_STYLE=%s\n" \
            "${YAFP_REMOTE_COUNTDOWN_STYLE-}"
        printf "__YAFP_STATUS_PROGRESS_STYLE=%s\n" \
            "${YAFP_STATUS_PROGRESS_STYLE-}"
        printf "__YAFP_DEVEL=%s\n" "${YAFP_DEVEL-}"
        printf "__YAFP_AUTO_RELOAD=%s\n" "${YAFP_AUTO_RELOAD-}"
        printf "__YAFP_STATS_ON_EXIT=%s\n" "${YAFP_STATS_ON_EXIT-}"
        printf "__YAFP_THEME=%s\n" "${YAFP_THEME-}"
        printf "__YAFP_REPOS=%s\n" "${YAFP_REPOS-}"
        printf "__YAFP_TITLE=%s\n" "${YAFP_TITLE-}"
        printf "__YAFP_ERROR=%s\n" "${YAFP_ERROR-}"
        printf "__YAFP_PVENV=%s\n" "${YAFP_PVENV-}"
        printf "__DEV=%s\n" "${DEV-}"
        printf "__PRO=%s\n" "${PRO-}"
    ' bash "$CONFIG_PATH")"; then
        DOCTOR_PREFIX='│       └── '
        doctor_error 'Unable to load Bash configuration'
        return
    fi

    while IFS='=' read -r key value; do
        case "$key" in
            __YAFP_DARKC) darkc="$value" ;;
            __YAFP_CLOCK) clock="$value" ;;
            __YAFP_OSC133) osc133="$value" ;;
            __YAFP_REMOTE_CHECK_INTERVAL) remote_interval="$value" ;;
            __YAFP_CODEX_CHECK_INTERVAL) codex_interval="$value" ;;
            __YAFP_ANTIGRAVITY_CHECK_INTERVAL) agy_interval="$value" ;;
            __YAFP_CODEX_VALUE_STYLE) codex_values="$value" ;;
            __YAFP_ANTIGRAVITY_VALUE_STYLE) agy_values="$value" ;;
            __YAFP_ANTIGRAVITY_GROUP) agy_group="$value" ;;
            __YAFP_ANTIGRAVITY_PERCENT_AT_OR_BELOW) agy_threshold="$value" ;;
            __YAFP_RESOURCE_CHECK_INTERVAL) resource_interval="$value" ;;
            __YAFP_RESOURCE_LABEL_STYLE) resource_labels="$value" ;;
            __YAFP_RESOURCE_VALUE_STYLE) resource_values="$value" ;;
            __YAFP_REMOTE_COUNTDOWN_STYLE) remote_countdown_style="$value" ;;
            __YAFP_STATUS_PROGRESS_STYLE) status_progress_style="$value" ;;
            __YAFP_DEVEL) devel="$value" ;;
            __YAFP_AUTO_RELOAD) auto_reload="$value" ;;
            __YAFP_STATS_ON_EXIT) stats_on_exit="$value" ;;
            __YAFP_THEME) theme="$value" ;;
            __YAFP_REPOS) repos="$value" ;;
            __YAFP_TITLE) title="$value" ;;
            __YAFP_ERROR) error="$value" ;;
            __YAFP_PVENV) pvenv="$value" ;;
            __DEV) developer_prefix="$value" ;;
            __PRO) production_prefix="$value" ;;
        esac
    done <<< "$output"

    check_binary_option YAFP_DARKC "$darkc"
    check_binary_option YAFP_CLOCK "$clock"
    check_binary_option YAFP_OSC133 "$osc133"
    check_binary_option YAFP_DEVEL "$devel"
    check_binary_option YAFP_AUTO_RELOAD "$auto_reload"
    check_binary_option YAFP_STATS_ON_EXIT "$stats_on_exit"
    check_binary_option YAFP_REPOS "$repos"
    check_binary_option YAFP_TITLE "$title"
    check_binary_option YAFP_ERROR "$error"
    check_binary_option YAFP_PVENV "$pvenv"

    if [ -n "$developer_prefix" ] && [ -n "$production_prefix" ]; then
        doctor_pass 'Development and production host prefixes are configured'
    else
        doctor_error 'DEV and PRO host prefixes must be non-empty strings'
    fi

    if [[ "$remote_interval" =~ ^[0-9]+$ ]]; then
        doctor_pass "YAFP_REMOTE_CHECK_INTERVAL is valid: $remote_interval"
    else
        doctor_error 'YAFP_REMOTE_CHECK_INTERVAL must be a non-negative integer'
    fi

    if [[ "$resource_interval" =~ ^(0|[1-9][0-9]{0,4})$ ]] &&
       [ "$resource_interval" -le 86400 ]; then
        doctor_pass "YAFP_RESOURCE_CHECK_INTERVAL is valid: $resource_interval"
    else
        doctor_error 'YAFP_RESOURCE_CHECK_INTERVAL must be an integer from 0 to 86400'
    fi

    if [[ "$codex_interval" =~ ^(0|[1-9][0-9]{0,4})$ ]] &&
       [ "$codex_interval" -le 86400 ]; then
        doctor_pass "YAFP_CODEX_CHECK_INTERVAL is valid: $codex_interval"
        if [ "$codex_interval" -gt 0 ]; then
            for key in codex python3; do
                if command -v "$key" >/dev/null 2>&1; then
                    doctor_pass "Codex quota dependency found: $key"
                else
                    doctor_warning "Codex quota unavailable without: $key"
                fi
            done
        fi
    else
        doctor_error 'YAFP_CODEX_CHECK_INTERVAL must be an integer from 0 to 86400'
    fi
    case "$codex_values" in
        percent|symbols) doctor_pass "YAFP_CODEX_VALUE_STYLE is valid: $codex_values" ;;
        *) doctor_error 'YAFP_CODEX_VALUE_STYLE must be percent or symbols' ;;
    esac

    if [[ "$agy_interval" =~ ^(0|[1-9][0-9]{0,4})$ ]] &&
       [ "$agy_interval" -le 86400 ]; then
        doctor_pass "YAFP_ANTIGRAVITY_CHECK_INTERVAL is valid: $agy_interval"
        if [ "$agy_interval" -gt 0 ]; then
            for key in agy python3; do
                if command -v "$key" >/dev/null 2>&1; then
                    doctor_pass "Antigravity quota dependency found: $key"
                else
                    doctor_warning "Antigravity quota unavailable without: $key"
                fi
            done
        fi
    else
        doctor_error 'YAFP_ANTIGRAVITY_CHECK_INTERVAL must be an integer from 0 to 86400'
    fi
    case "$agy_values" in
        percent|symbols) doctor_pass "YAFP_ANTIGRAVITY_VALUE_STYLE is valid: $agy_values" ;;
        *) doctor_error 'YAFP_ANTIGRAVITY_VALUE_STYLE must be percent or symbols' ;;
    esac

    case "$agy_group" in
        gemini|third-party|all) ;;
        *) doctor_error 'YAFP_ANTIGRAVITY_GROUP must be gemini, third-party or all' ;;
    esac
    case "$agy_threshold" in
        ''|0|[1-9]|[1-9][0-9]|100) ;;
        *) doctor_error 'YAFP_ANTIGRAVITY_PERCENT_AT_OR_BELOW must be from 0 to 100' ;;
    esac
    if [ "$agy_interval" != 0 ] && command -v agy >/dev/null && ! agy usage --help 2>&1 | grep -q -- '--json'; then
        doctor_warning 'Antigravity requires agy usage --json (1.5.22+)'
    fi

    case "$resource_labels" in
        letters|unicode) doctor_pass "YAFP_RESOURCE_LABEL_STYLE is valid: $resource_labels" ;;
        *) doctor_error 'YAFP_RESOURCE_LABEL_STYLE must be letters or unicode' ;;
    esac
    case "$resource_values" in
        percent|symbols) doctor_pass "YAFP_RESOURCE_VALUE_STYLE is valid: $resource_values" ;;
        *) doctor_error 'YAFP_RESOURCE_VALUE_STYLE must be percent or symbols' ;;
    esac

    case "${remote_countdown_style:-numeric}" in
        numeric|symbols)
            doctor_pass \
                "YAFP_REMOTE_COUNTDOWN_STYLE is valid: ${remote_countdown_style:-numeric}"
            ;;
        *)
            doctor_error \
                'YAFP_REMOTE_COUNTDOWN_STYLE must be numeric or symbols'
            ;;
    esac

    case "${status_progress_style:-blocks}" in
        blocks|symbols)
            doctor_pass \
                "YAFP_STATUS_PROGRESS_STYLE is valid: ${status_progress_style:-blocks}"
            ;;
        *)
            doctor_error \
                'YAFP_STATUS_PROGRESS_STYLE must be blocks or symbols'
            ;;
    esac

    DOCTOR_PREFIX='│       └── '
    if [ -n "$theme" ] && [ -f "$ROOT_DIR/themes/$theme.bash" ]; then
        doctor_pass "Configured Bash theme exists: $theme"
    else
        doctor_error "Configured Bash theme not found: ${theme:-<empty>}"
    fi
}

check_theme_pairs() {
    local file
    local theme

    for file in "$ROOT_DIR"/themes/*.bash; do
        [ -e "$file" ] || continue
        theme="${file##*/}"
        theme="${theme%.bash}"
        if [ ! -f "$ROOT_DIR/themes/$theme.ps1" ]; then
            doctor_error "PowerShell theme counterpart missing: $theme.ps1"
        fi
    done
    for file in "$ROOT_DIR"/themes/*.ps1; do
        [ -e "$file" ] || continue
        theme="${file##*/}"
        theme="${theme%.ps1}"
        if [ ! -f "$ROOT_DIR/themes/$theme.bash" ]; then
            doctor_error "Bash theme counterpart missing: $theme.bash"
        fi
    done

    if [ "$ERROR_COUNT" -eq 0 ]; then
        doctor_pass 'Bash and PowerShell theme sets are paired'
    fi
}

check_profile() {
    local found
    local line
    local profile

    for profile in "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile"; do
        found=0
        [ -f "$profile" ] || continue
        while IFS= read -r line; do
            case "$line" in
                *yafp-ps1.bash*) found=1; break ;;
            esac
        done < "$profile"
        if [ "$found" -eq 1 ]; then
            doctor_pass "Bash profile loads YAFP: $profile"
            return
        fi
    done

    doctor_warning 'No Bash profile entry loading yafp-ps1.bash was found'
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --config)
            if [ "$#" -lt 2 ]; then
                print_usage >&2
                exit 2
            fi
            CONFIG_PATH="$2"
            shift
            ;;
        --strict)
            STRICT=1
            ;;
        -h|--help)
            print_usage
            exit 0
            ;;
        *)
            print_usage >&2
            exit 2
            ;;
    esac
    shift
done

printf '🩺 YAFP Unix doctor\n'

printf '├── 🖥️ Runtime\n'
DOCTOR_PREFIX='│   └── '
case "$(uname -s)" in
    Linux|Darwin|MINGW*|MSYS*|CYGWIN*)
        doctor_pass "Supported platform: $(uname -s)"
        ;;
    *)
        doctor_error "Unsupported platform: $(uname -s)"
        ;;
esac

printf '├── 🔧 Commands\n'
DOCTOR_PREFIX='│   ├── '
check_command bash required
check_command git required
check_command shellcheck optional
DOCTOR_PREFIX='│   └── '
check_command markdownlint optional

printf '├── 🧩 Prompt\n'
DOCTOR_PREFIX='│   └── '
if [ -f "$ROOT_DIR/yafp-ps1.bash" ]; then
    doctor_pass 'Bash prompt entry point found'
else
    doctor_error 'Bash prompt entry point missing: yafp-ps1.bash'
fi

printf '├── ⚙️ Configuration\n'
check_configuration

printf '├── 🔗 Integration\n'
DOCTOR_PREFIX='│   ├── '
check_theme_pairs
DOCTOR_PREFIX='│   └── '
check_profile

printf '└── 🩺 Summary: '
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    printf '\033[92m%d passed\033[0m, ' "$PASS_COUNT"
    printf '\033[93m%d warning(s)\033[0m, ' "$WARNING_COUNT"
    printf '\033[91m%d error(s)\033[0m\n' "$ERROR_COUNT"
else
    printf '%d passed, %d warning(s), %d error(s)\n' \
        "$PASS_COUNT" "$WARNING_COUNT" "$ERROR_COUNT"
fi

if [ "$ERROR_COUNT" -gt 0 ] || {
    [ "$STRICT" -eq 1 ] && [ "$WARNING_COUNT" -gt 0 ]
}; then
    exit 1
fi

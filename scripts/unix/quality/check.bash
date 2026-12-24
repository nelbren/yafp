#!/usr/bin/env bash
set -euo pipefail
export YAFP_METRICS_DISABLED=1

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." >/dev/null && pwd)"
REQUIRE_LINTERS="${YAFP_REQUIRE_LINTERS:-0}"

cd "$ROOT_DIR"

print_quality_line() {
    local line="$1"
    local message

    if [[ "$line" == "ok - "* ]]; then
        message="✅ ${line#ok - }"
        if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
            printf '\033[32m%s\033[0m\n' "$message"
        else
            printf '%s\n' "$message"
        fi
    elif [[ "$line" == "not ok - "* ]]; then
        print_quality_error "${line#not ok - }"
    elif [[ "$line" == "error - "* ]]; then
        print_quality_error "${line#error - }"
    else
        printf '%s\n' "$line"
    fi
}

print_quality_warning() {
    local message="⚠️ $1"

    if [ -t 2 ] && [ -z "${NO_COLOR:-}" ]; then
        printf '\033[33m%s\033[0m\n' "$message" >&2
    else
        printf '%s\n' "$message" >&2
    fi
}

print_quality_error() {
    local message="❌ $1"

    if [ -t 2 ] && [ -z "${NO_COLOR:-}" ]; then
        printf '\033[31m%s\033[0m\n' "$message" >&2
    else
        printf '%s\n' "$message" >&2
    fi
}

handle_quality_error() {
    local status=$?

    trap - ERR
    print_quality_error "Unix quality checks failed (exit $status)"
    exit "$status"
}

trap handle_quality_error ERR

colorize_quality_output() {
    local line

    while IFS= read -r line; do
        print_quality_line "$line"
    done
}

require_command() {
    local command_name="$1"

    if ! command -v "$command_name" >/dev/null 2>&1; then
        print_quality_error "Required command not found: $command_name"
        return 1
    fi
}

run_optional() {
    local command_name="$1"
    shift

    if command -v "$command_name" >/dev/null 2>&1; then
        "$command_name" "$@"
        return
    fi

    if [ "$REQUIRE_LINTERS" -eq 1 ]; then
        print_quality_error "Required linter not found: $command_name"
        return 1
    fi

    print_quality_warning "Optional linter not found: $command_name"
}

require_command bash
require_command git

python3 tests/test_startup_metrics.py
python3 tests/test_codex_collector.py
python3 -B tests/test_swap.py
python3 tests/test_screen_renderer.py
python3 tests/test_screen_pty.py

bash scripts/unix/setup/quality.bash --dry-run >/dev/null
print_quality_line 'ok - Unix quality setup plan'
bash scripts/unix/doctor/check.bash \
    --config yafp-cfg.bash.example >/dev/null
print_quality_line 'ok - Unix environment doctor'

while IFS= read -r -d '' file; do
    bash -n "$file"
done < <(find . -type f -name '*.bash' -print0)
sh -n scripts/unix/git/prepare-commit-msg
print_quality_line 'ok - Bash syntax'

bash tests/osc133_test.bash 2>&1 | colorize_quality_output
bash tests/theme_loading_test.bash 2>&1 | colorize_quality_output
bash tests/block_frames_test.bash 2>&1 | colorize_quality_output
bash tests/remote_status_test.bash 2>&1 | colorize_quality_output
bash tests/resource_collectors_test.bash 2>&1 | colorize_quality_output
bash tests/resources_test.bash 2>&1 | colorize_quality_output
bash tests/codex_test.bash 2>&1 | colorize_quality_output
bash tests/antigravity_test.bash 2>&1 | colorize_quality_output
bash tests/startup_update_test.bash 2>&1 | colorize_quality_output
bash tests/origin_device_hook_test.bash 2>&1 | colorize_quality_output
bash tests/psscriptanalyzer_setup_test.bash 2>&1 | colorize_quality_output

if command -v zsh >/dev/null 2>&1; then
    bash scripts/unix/quality/zsh.bash 2>&1 | colorize_quality_output
elif [ "${YAFP_REQUIRE_ZSH:-0}" -eq 1 ]; then
    print_quality_error 'Required runtime not found: zsh'
    exit 1
else
    print_quality_warning 'zsh checks skipped: runtime not installed'
fi

if command -v shellcheck >/dev/null 2>&1; then
    while IFS= read -r -d '' file; do
        # Themes and tests are sourced modules that intentionally exchange
        # globals through dynamically selected paths.
        shellcheck --exclude=SC1090,SC1091,SC2034,SC2154 "$file"
    done < <(git ls-files -z '*.bash')
else
    run_optional shellcheck
fi

run_optional markdownlint '**/*.md'

print_quality_line 'ok - Unix quality checks'

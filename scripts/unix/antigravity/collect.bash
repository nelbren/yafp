#!/usr/bin/env bash
if command -v python3 >/dev/null 2>&1; then
    exec python3 "${BASH_SOURCE[0]%/*}/collect.py" "$1" "$2"
fi
printf 'missing-python 0\n- - - -\n- - - -\n' > "$1.tmp"
mv -- "$1.tmp" "$1"

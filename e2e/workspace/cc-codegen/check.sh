#!/usr/bin/env bash
set -euo pipefail
if [[ "$1" == safety ]]; then
    ulimit -c 0
    if "$2" >"$TEST_TMPDIR/panic.log" 2>&1; then
        echo 'Expected checked overflow to fail' >&2
        exit 1
    fi
    if ! grep -q 'integer overflow' "$TEST_TMPDIR/panic.log" || ! grep -q 'safety.zig:' "$TEST_TMPDIR/panic.log"; then
        cat "$TEST_TMPDIR/panic.log"
        exit 1
    fi
else
    "$2"
fi

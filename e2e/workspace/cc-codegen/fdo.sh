#!/usr/bin/env bash
set -euo pipefail

LLVM_PROFILE_FILE="$TEST_TMPDIR/zig.profraw" "$1"
"$2" merge "$TEST_TMPDIR/zig.profraw" -o "$TEST_TMPDIR/zig.profdata"
"$2" show --counts -function zigProbeStep "$TEST_TMPDIR/zig.profdata" |
    grep -F 'Block counts: [3872, 224]'

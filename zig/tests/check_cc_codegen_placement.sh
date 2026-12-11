#!/usr/bin/env bash
# Run from the rules_zig root with Bazel 9. Pass additional aquery flags as needed.
set -euo pipefail

check_placement() {
  local test=$1 platform=$2 clang=$3
  shift 3
  bazel aquery "$@" --platforms=//zig/tests/platforms:x86_64-linux \
    --noinclude_artifacts --output=jsonproto \
    "mnemonic('ZigClangCompile', deps(//zig/tests:cc_codegen_test_${test}))" |
    jq -e --arg platform "//zig/tests/platforms:$platform" --arg clang "$clang" '
      [.actions[] | select(.mnemonic == "ZigClangCompile")] |
      length == 2 and all(.[];
        .executionPlatform == $platform and
        (.arguments[0] | endswith("llvm-toolchain-minimal-linux-" + $clang + "/bin/clang"))) and
      ([.[].arguments[] | select(endswith(".raw.bc")) | split("/")[-1]] | sort) ==
        ["binary_split_exec.compiler_rt.raw.bc", "binary_split_exec.raw.bc"]
    '
}

check_placement split_exec aarch64-linux arm64 "$@"
check_placement split_exec_link x86_64-linux amd64 "$@"

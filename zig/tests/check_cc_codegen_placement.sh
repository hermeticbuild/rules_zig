#!/usr/bin/env bash
# aquery exposes the assigned execution platform for the split-platform fixture.
set -euo pipefail

bazel aquery "$@" --platforms=//zig/tests/platforms:x86_64-linux \
  --noinclude_artifacts --output=jsonproto \
  'mnemonic("ZigClangCompile", deps(//zig/tests:cc_codegen_test_split_exec))' |
  jq -e '
    [.actions[] | select(.mnemonic == "ZigClangCompile")] |
    length == 2 and all(.[];
      .executionPlatform == "//zig/tests/platforms:x86_64-linux" and
      (.arguments[0] | endswith("llvm-toolchain-minimal-linux-amd64/bin/clang")))
  '

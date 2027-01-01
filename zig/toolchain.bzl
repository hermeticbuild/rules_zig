"Rules to declare Zig toolchains."

load(
    "//zig/private:zig_libc.bzl",
    _zig_libc = "zig_libc",
    _zig_path_libc = "zig_path_libc",
)
load(
    "//zig/private:zig_target_toolchain.bzl",
    _zig_target_toolchain = "zig_target_toolchain",
)
load(
    "//zig/private:zig_toolchain.bzl",
    _zig_path_toolchain = "zig_path_toolchain",
    _zig_toolchain = "zig_toolchain",
)

zig_libc = _zig_libc
zig_path_libc = _zig_path_libc
zig_path_toolchain = _zig_path_toolchain
zig_toolchain = _zig_toolchain
zig_target_toolchain = _zig_target_toolchain

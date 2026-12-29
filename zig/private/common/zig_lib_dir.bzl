"""Defines utilities to handle the Zig library directory."""

load("//zig/private/providers:zig_toolchain_info.bzl", "zig_toolchain_lib_dir")

def zig_lib_dir(*, zigtoolchaininfo, args, exec_root = None):
    """Handle the Zig library directory.

    Sets the Zig library directory flag.
    Appends to the arguments object.

    Args:
      zigtoolchaininfo: ZigToolchainInfo.
      args: Args; mutable, Append the Zig cache flags to this object.
      exec_root: String or None, The path of the execution root to put before the library directory.
    """
    args.add("--zig-lib-dir")
    args.add(zig_toolchain_lib_dir(zigtoolchaininfo), format = exec_root + "/%s" if exec_root else "%s")

"""Prepare a Zig compilation unit for the C/C++ toolchain's ThinLTO link."""

load(":cc_common.bzl", "cc_common_ext")

_OPTIMIZATION = {
    "debug": "-O0",
    "release_safe": "-O3",
    "release_fast": "-O3",
    "release_small": "-Oz",
}

def zig_thin_lto_validate(ctx, *, zigtoolchaininfo, settings, root_module):
    """Check the Zig settings and output modes supported by the raw bitcode path.

    Args:
        ctx: Zig rule context.
        zigtoolchaininfo: Resolved Zig compiler toolchain.
        settings: Active Zig build settings.
        root_module: Root Zig module and its transitive module specifications.
    """
    if zigtoolchaininfo.zig_version != "0.17.1":
        fail("ThinLTO currently requires Zig 0.17.1.")
    if ctx.attr.csrcs or ctx.attr.copts:
        fail("ThinLTO requires C sources in cc_library dependencies rather than csrcs/copts.")
    if ctx.file.linker_script or ctx.attr.emit_asm:
        fail("ThinLTO does not support linker_script or auxiliary assembly output.")

    # These flags would change the raw output, optimization, or target that
    # the preparation action expects. The first settings arguments set -O.
    options = list(settings.args[2:])
    for module in [root_module.module_context] + root_module.transitive_module_contexts.to_list():
        options.extend(module.zigopts)
    for option in options:
        if option in ("-fno-llvm", "-flibllvm", "-flld", "-fno-PIC", "-target") or option.startswith(("-ofmt=", "-flto", "-femit-", "-fno-emit-", "-O", "--verbose-llvm-bc")):
            fail("ThinLTO cannot be combined with Zig option '{}'.".format(option))

def zig_thin_lto_prelink(ctx, *, raw, cc_toolchain, feature_configuration, mode):
    """Prepare raw bitcode for rules_cc's indexing and backend actions.

    Zig's raw bitcode has no ThinLTO summaries. Delegate prelink optimization
    and summary generation to the C/C++ toolchain, using Zig's release mode.

    Args:
        ctx: Zig rule context.
        raw: Frontend bitcode emitted by Zig.
        cc_toolchain: Resolved C/C++ toolchain for the cpp_link execution group.
        feature_configuration: C/C++ features active for this target.
        mode: Active Zig optimization mode.

    Returns:
        A pair of the full bitcode object and its LTO compilation context.
    """
    return cc_common_ext.thin_lto_prelink(
        actions = ctx.actions,
        name = ctx.label.name,
        raw = raw,
        cc_toolchain = cc_toolchain,
        feature_configuration = feature_configuration,
        user_compile_flags = ctx.fragments.cpp.copts + ctx.fragments.cpp.conlyopts + [_OPTIMIZATION[mode]],
        use_pic = True,
        execution_requirements = {tag: "" for tag in ctx.attr.tags},
        exec_group = "cpp_link",
        mnemonic = "ZigThinLTOPrepare",
        progress_message = "Preparing Zig ThinLTO bitcode %{label}",
    )

"""Prepare a Zig compilation unit for the C/C++ toolchain's ThinLTO link."""

load("@bazel_features//:features.bzl", "bazel_features")
load(":cc_codegen.bzl", "zig_llvm_machine_flags")
load(":cc_common.bzl", "cc_common_ext")
load(":semver.bzl", "semver")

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
    if not bazel_features.cc.cc_common_is_in_rules_cc:
        fail("Zig ThinLTO requires Bazel 9 or newer for rules_cc's LTO APIs.")
    version = zigtoolchaininfo.zig_version

    # Zig 0.18 replaces the verbose LLVM output flags with object formats.
    if not version.startswith("0.17.") or not semver.gte(version, "0.17.1"):
        fail("ThinLTO currently requires Zig 0.17.x (at least 0.17.1).")
    if ctx.attr.csrcs or ctx.attr.copts:
        fail("ThinLTO requires C sources in cc_library dependencies rather than csrcs/copts.")
    if ctx.file.linker_script or ctx.attr.emit_asm:
        fail("ThinLTO does not support linker_script or auxiliary assembly output.")

    # These flags would change the raw output or target that the preparation
    # action expects.
    options = list(settings.args)
    for module in [root_module.module_context] + root_module.transitive_module_contexts.to_list():
        options.extend(module.zigopts)
    for option in options:
        if option in ("-fno-llvm", "-flibllvm", "-flld", "-fno-PIC", "-target") or option.startswith(("-ofmt=", "-flto", "-femit-", "-fno-emit-", "--verbose-llvm-bc")):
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
        CcCompilationOutputs containing the bitcode object and its LTO metadata.
    """
    arch = ctx.toolchains["//zig/target:toolchain_type"].zigtargetinfo.triple.arch
    return cc_common_ext.llvm_ir_compile(
        actions = ctx.actions,
        feature_configuration = feature_configuration,
        cc_toolchain = cc_toolchain,
        src = raw,
        name = ctx.label.name,
        use_pic = True,
        exec_group = "cpp_link",
        user_compile_flags = ctx.fragments.cpp.copts + ctx.fragments.cpp.conlyopts + [_OPTIMIZATION[mode]] + zig_llvm_machine_flags(arch),
        execution_requirements = {tag: "" for tag in ctx.attr.tags},
        mnemonic = "ZigThinLTOPrepare",
        progress_message = "Preparing Zig ThinLTO bitcode %{label}",
    )

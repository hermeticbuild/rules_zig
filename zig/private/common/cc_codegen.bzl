"""Compile Zig IR using the resolved C/C++ toolchain."""

load(":cc_common.bzl", "cc_common_ext")
load(":semver.bzl", "semver")

# Match Zig's LLVM IR pipeline for each mode. For ReleaseSmall, -Oz selects
# Zig's size pipeline even though Clang chooses its own machine optimization level.
# https://codeberg.org/ziglang/zig/src/tag/0.17.1/src/zig_llvm.cpp#L370-L378
# https://github.com/llvm/llvm-project/blob/llvmorg-22.1.8/clang/lib/CodeGen/BackendUtil.cpp#L618-L625
_OPTIMIZATION = {
    "debug": "-O0",
    "release_safe": "-O3",
    "release_fast": "-O3",
    "release_small": "-Oz",
}

def zig_cc_codegen_validate(ctx, *, zigtoolchaininfo, settings, root_module):
    """Reject configurations the raw-IR adapter cannot preserve.

    Args:
        ctx: Zig rule context.
        zigtoolchaininfo: Resolved Zig SDK.
        settings: Active Zig settings.
        root_module: Root module and its transitive module specifications.
    """
    if not semver.gte(zigtoolchaininfo.zig_version, "0.17.1"):
        fail("C/C++ toolchain code generation requires Zig 0.17.1 or later.")
    if ctx.attr.csrcs or ctx.attr.copts:
        fail("C/C++ toolchain code generation requires C sources in cc_library dependencies rather than csrcs/copts.")
    if ctx.file.linker_script or ctx.attr.emit_asm:
        fail("C/C++ toolchain code generation does not support linker_script or auxiliary assembly output.")

    options = list(settings.args)
    for module in [root_module.module_context] + root_module.transitive_module_contexts.to_list():
        options.extend(module.zigopts)

    # -flld: Zig backend/linker overrides can break that handoff;
    # -flto: must instead comes from the C/C++ toolchain that performs optimization and linking.
    # -ffuzz: needs Zig's fuzzing runtime integration
    # --debug-rt: cannot control our separately selected compiler-rt mode.
    for option in options:
        if option in ("-fno-llvm", "-flibllvm", "-flld", "-fno-PIC", "-target", "-ffuzz", "--debug-rt") or option.startswith(("-ofmt=", "-flto", "-femit-", "-fno-emit-", "--verbose-llvm-", "--debug-rt=")):
            fail("C/C++ toolchain code generation cannot be combined with Zig option '{}'.".format(option))

def zig_llvm_machine_flags(arch):
    """Return Zig target-machine options for native and ThinLTO backend actions."""

    # Match Zig's RISC-V workaround for machine-outliner miscompilations in its
    # standard-library tests. This target-machine setting is not carried by raw
    # bitcode, so apply it when Clang emits machine code for either endianness.
    # https://codeberg.org/ziglang/zig/src/tag/0.17.1/src/codegen/llvm.zig#L649
    # https://codeberg.org/ziglang/zig/src/tag/0.17.1/lib/std/Target.zig#L1582-L1598
    if arch in ("riscv32", "riscv32be", "riscv64", "riscv64be"):
        return ["-mllvm", "-enable-machine-outliner=never"]
    return []

def zig_cc_codegen(ctx, *, raw, output, cc_toolchain, feature_configuration, mode, arch, compiler_runtime = False):
    """Register a Clang compilation in the C/C++ compile execution group.

    Compiler/IR compatibility and target alignment belong to the caller.
    Configure an explicit code model on both toolchains: Zig records it in IR,
    but Clang selects its target machine's code model from its command line.
    https://github.com/llvm/llvm-project/blob/llvmorg-22.1.8/clang/lib/CodeGen/BackendUtil.cpp#L618-L631

    Match the calling ABI across the link as well. For example, Zig selects
    ELFv2 for powerpc64 Linux, which can require -mabi=elfv2 on the C/C++ toolchain.
    https://codeberg.org/ziglang/zig/src/tag/0.17.1/src/target.zig#L740-L741

    This uses the toolchain's C action configuration, not cc_common.compile,
    whose source classification does not accept LLVM bitcode.

    Args:
        ctx: Zig rule context.
        raw: Raw bitcode input.
        output: Declared object output, native or bitcode according to the C/C++ flags.
        cc_toolchain: C/C++ toolchain from the cpp_compile execution group.
        feature_configuration: Compilation features, with distributed ThinLTO disabled.
        mode: Zig optimization mode.
        arch: Zig target architecture.
        compiler_runtime: Compile the standalone Zig compiler runtime outside application LTO and FDO.

    Returns:
        CcCompilationOutputs containing the native or bitcode object.
    """
    if "clang" not in cc_toolchain.compiler:
        fail("Zig C/C++ toolchain code generation requires Clang, got '{}'.".format(cc_toolchain.compiler))

    # Zig emits PIC IR on the C/C++ link path; select the matching target machine.
    flags = [_OPTIMIZATION[mode], "-fPIC"]

    # Zig enables function merging in non-Debug LLVM pipelines; Clang defaults
    # to disabling it. Raw bitcode does not carry this pipeline setting, so
    # request it here to preserve Zig's merging of equivalent functions.
    # https://codeberg.org/ziglang/zig/src/tag/0.17.1/src/zig_llvm.cpp#L290
    if mode != "debug":
        flags.extend(["-Xclang", "-fmerge-functions"])

        # Zig adds DWARF discriminators in optimized builds so sample profiles can
        # distinguish paths on the same source line. Ask Clang to run that pass.
        # https://codeberg.org/ziglang/zig/src/tag/0.17.1/src/zig_llvm.cpp#L328-L330
        flags.append("-fdebug-info-for-profiling")

    flags.extend(zig_llvm_machine_flags(arch))
    if compiler_runtime:
        # Zig puts standalone compiler-rt functions and data in separate sections
        # in every optimization mode so the linker can discard unused helpers.
        # https://codeberg.org/ziglang/zig/src/tag/0.17.1/src/Compilation.zig#L7446-L7447
        flags.extend(["-fno-lto", "-ffunction-sections", "-fdata-sections"])

    return cc_common_ext.llvm_ir_compile(
        actions = ctx.actions,
        feature_configuration = feature_configuration,
        cc_toolchain = cc_toolchain,
        src = raw,
        name = ctx.label.name,
        use_pic = True,
        exec_group = "cpp_compile",
        output = output,
        use_fdo = not compiler_runtime,
        user_compile_flags = ctx.fragments.cpp.copts + ctx.fragments.cpp.conlyopts + flags,
        execution_requirements = {tag: "" for tag in ctx.attr.tags},
        mnemonic = "ZigClangCompile",
        progress_message = "Compiling Zig LLVM IR %{output}",
    )

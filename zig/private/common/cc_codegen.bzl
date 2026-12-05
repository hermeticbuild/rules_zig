"""Generate native objects from Zig IR using the resolved C/C++ toolchain."""

load("@rules_cc//cc:action_names.bzl", "ACTION_NAMES")
load("@rules_cc//cc:find_cc_toolchain.bzl", "CC_TOOLCHAIN_TYPE")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load(":semver.bzl", "semver")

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

    # Keep emission and backend ownership with this rule. Instrumentation needs
    # more than IR attributes: Zig normally installs its passes in libLLVM.
    options = list(settings.args[2:])
    for module in [root_module.module_context] + root_module.transitive_module_contexts.to_list():
        options.extend(module.zigopts)
    for option in options:
        if option in ("-fno-llvm", "-flibllvm", "-flld", "-fno-PIC", "-target", "-fsanitize-thread", "-ffuzz", "--debug-rt") or option.startswith(("-ofmt=", "-flto", "-femit-", "-fno-emit-", "-O", "--verbose-llvm-", "-fsanitize-coverage", "--debug-rt=")):
            fail("C/C++ toolchain code generation cannot be combined with Zig option '{}'.".format(option))

def zig_cc_codegen(ctx, *, raw, output, cc_toolchain, feature_configuration, mode, arch):
    """Register a native Clang compilation in the C/C++ compile execution group.

    Compiler/IR compatibility and target alignment belong to the caller. This
    uses the toolchain's C action configuration, not cc_common.compile, whose
    source classification does not accept LLVM bitcode.

    Args:
        ctx: Zig rule context.
        raw: Raw bitcode input.
        output: Declared native object output.
        cc_toolchain: C/C++ toolchain from the cpp_compile execution group.
        feature_configuration: Native compilation features, with ThinLTO disabled.
        mode: Zig optimization mode.
        arch: Zig target architecture.
    """
    if "clang" not in cc_toolchain.compiler:
        fail("Zig C/C++ toolchain code generation requires Clang, got '{}'.".format(cc_toolchain.compiler))

    flags = ctx.fragments.cpp.copts + ctx.fragments.cpp.conlyopts
    variables = cc_common.create_compile_variables(
        cc_toolchain = cc_toolchain,
        feature_configuration = feature_configuration,
        source_file = raw.path,
        output_file = output.path,
        use_pic = True,
        user_compile_flags = flags + ["-x", "ir"],
    )
    action = ACTION_NAMES.c_compile
    command_line = cc_common.get_memory_inefficient_command_line(
        feature_configuration = feature_configuration,
        action_name = action,
        variables = variables,
    )
    for flag in command_line:
        if flag.startswith(("-fsanitize=", "-fsanitize-coverage=", "-fprofile-", "-fcoverage-")) or flag in ("--coverage", "-emit-llvm", "-S", "-E"):
            fail("Zig C/C++ toolchain code generation does not support C/C++ option '{}'.".format(flag))
    args = ctx.actions.args()
    args.add_all(command_line)

    # Even when C/C++ dependencies use LTO, this helper promises a native object.
    # Zig emits PIC IR on the C/C++ link path; select the matching target machine.
    args.add_all([_OPTIMIZATION[mode], "-fno-lto", "-fPIC"])

    # Preserve function merging in optimized builds.
    if mode != "debug":
        args.add_all(["-Xclang", "-fmerge-functions"])
    if arch in ("riscv32", "riscv64"):
        args.add_all(["-mllvm", "-enable-machine-outliner=never"])
    args.add_all(["-Wno-override-module", "-Wno-unused-command-line-argument"])
    ctx.actions.run(
        executable = cc_common.get_tool_for_action(
            feature_configuration = feature_configuration,
            action_name = action,
        ),
        arguments = [args],
        inputs = [raw],
        tools = cc_toolchain.all_files,
        outputs = [output],
        env = cc_common.get_environment_variables(
            feature_configuration = feature_configuration,
            action_name = action,
            variables = variables,
        ),
        execution_requirements = {
            requirement: ""
            for requirement in cc_common.get_execution_requirements(
                feature_configuration = feature_configuration,
                action_name = action,
            )
        } | {tag: "" for tag in ctx.attr.tags},
        exec_group = "cpp_compile",
        toolchain = CC_TOOLCHAIN_TYPE,
        mnemonic = "ZigClangCompile",
        progress_message = "Generating Zig native object %{output}",
    )

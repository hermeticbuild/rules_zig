"""Private extensions to cc_common for compiling LLVM IR."""

load("@rules_cc//cc:action_names.bzl", "ACTION_NAMES")
load("@rules_cc//cc:find_cc_toolchain.bzl", "CC_TOOLCHAIN_TYPE")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")

def _thin_lto_prelink(
        *,
        actions,
        feature_configuration,
        cc_toolchain,
        src,
        name,
        use_pic,
        exec_group,
        user_compile_flags = [],
        execution_requirements = {},
        mnemonic = "CcThinLTOPrelink",
        progress_message = "Preparing ThinLTO bitcode %{label}"):
    """Prepare LLVM IR for rules_cc's ThinLTO indexing and backend actions.

    Clang runs the prelink optimization pipeline and emits full bitcode with
    summaries, plus matching minimized bitcode when requested.

    Args:
        actions: Actions factory used to declare outputs and register compilation.
        feature_configuration: C/C++ features with ThinLTO enabled.
        cc_toolchain: Resolved Clang C/C++ toolchain.
        src: Frontend LLVM bitcode input.
        name: Output basename, without the object extension.
        use_pic: Whether to compile position-independent code.
        exec_group: Execution group containing the C/C++ toolchain.
        user_compile_flags: Compilation flags also passed to ThinLTO backends.
        execution_requirements: Requirements added to those from the toolchain.
        mnemonic: Action mnemonic.
        progress_message: Action progress message.

    Returns:
        A pair of the full bitcode object and its LTO compilation context.
    """
    if "clang" not in cc_toolchain.compiler:
        fail("ThinLTO requires a Clang C/C++ toolchain, got '{}'.".format(cc_toolchain.compiler))

    full = actions.declare_file(name + ".o")
    use_minimized_bitcode = not cc_common.is_enabled(
        feature_configuration = feature_configuration,
        feature_name = "no_use_lto_indexing_bitcode_file",
    )
    minimized = actions.declare_file(name + ".indexing.o") if use_minimized_bitcode else None

    variables = cc_common.create_compile_variables(
        cc_toolchain = cc_toolchain,
        feature_configuration = feature_configuration,
        source_file = src.path,
        output_file = full.path,
        use_pic = use_pic,
        user_compile_flags = user_compile_flags + ["-x", "ir"],
        variables_extension = {"lto_indexing_bitcode_file": minimized.path} if minimized else {},
    )
    action = ACTION_NAMES.c_compile
    command_line = cc_common.get_memory_inefficient_command_line(
        feature_configuration = feature_configuration,
        action_name = action,
        variables = variables,
    )
    args = actions.args()
    args.add_all(command_line)
    args.add("-Wno-override-module")

    # The C compile action can supply include paths that LLVM IR does not use.
    args.add("-Wno-unused-command-line-argument")
    actions.run(
        executable = cc_common.get_tool_for_action(
            feature_configuration = feature_configuration,
            action_name = action,
        ),
        arguments = [args],
        inputs = [src],
        tools = cc_toolchain.all_files,
        outputs = [full, minimized] if minimized else [full],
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
        } | execution_requirements,
        exec_group = exec_group,
        toolchain = CC_TOOLCHAIN_TYPE,
        mnemonic = mnemonic,
        progress_message = progress_message,
    )
    return full, cc_common.create_lto_compilation_context(objects = {
        full: (minimized, user_compile_flags),
    })

cc_common_ext = struct(
    thin_lto_prelink = _thin_lto_prelink,
)

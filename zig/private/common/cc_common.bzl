"""Private extensions to cc_common for compiling LLVM IR."""

load("@rules_cc//cc:action_names.bzl", "ACTION_NAMES")
load("@rules_cc//cc:find_cc_toolchain.bzl", "CC_TOOLCHAIN_TYPE")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@zig_cc_compat//:fdo.bzl", "get_fdo_variables_and_inputs")

def _fdo_variables_and_inputs(cc_toolchain, feature_configuration, use_fdo):
    # create_compile_variables omits FDO. Use rules_cc's resolved profile so
    # the flag and action input refer to the same (possibly indexed) file.
    if not use_fdo or not any([
        cc_common.is_enabled(feature_configuration = feature_configuration, feature_name = feature)
        for feature in ("fdo_instrument", "fdo_optimize")
    ]):
        return {}, depset()
    if get_fdo_variables_and_inputs == None:
        fail("Zig FDO requires Bazel 9 or newer.")
    if cc_toolchain._is_tool_configuration:
        return {}, depset()
    return get_fdo_variables_and_inputs(
        cc_toolchain = cc_toolchain,
        fdo_context = cc_toolchain._fdo_context,
        feature_configuration = feature_configuration,
        cpp_configuration = cc_toolchain._cpp_configuration,
    )

def _llvm_ir_compile(
        *,
        actions,
        feature_configuration,
        cc_toolchain,
        src,
        name,
        use_pic,
        exec_group,
        use_fdo = True,
        output = None,
        user_compile_flags = [],
        execution_requirements = {},
        mnemonic = "LlvmIrCompile",
        progress_message = "Compiling LLVM IR %{label}"):
    """Compile LLVM IR using the C/C++ toolchain.

    -x ir skips Clang's source frontend, not its optimization pipeline.
    With -flto, compilation runs the prelink pipeline and emits bitcode;
    machine-code generation is deferred to the LTO backend.

    With the thin_lto feature, also emit indexing bitcode when requested and
    register the object for rules_cc's ThinLTO indexing and backend actions.

    Args:
        actions: Actions factory used to declare outputs and register compilation.
        feature_configuration: C/C++ features active for this compilation.
        cc_toolchain: Resolved Clang C/C++ toolchain.
        src: Frontend LLVM IR input.
        name: Output basename, without the object extension.
        use_pic: Whether to compile position-independent code.
        exec_group: Execution group containing the C/C++ toolchain.
        use_fdo: Whether this compilation participates in application profiling.
        output: Declared object output, or None to declare name + ".o".
        user_compile_flags: Compilation flags also passed to ThinLTO backends.
        execution_requirements: Requirements added to those from the toolchain.
        mnemonic: Action mnemonic.
        progress_message: Action progress message.

    Returns:
        CcCompilationOutputs containing the object and, with thin_lto, its LTO metadata.
        PIC objects are also available for non-PIC links.
    """
    thin_lto = cc_common.is_enabled(feature_configuration = feature_configuration, feature_name = "thin_lto")
    if "clang" not in cc_toolchain.compiler:
        fail("LLVM IR compilation requires a Clang C/C++ toolchain, got '{}'.".format(cc_toolchain.compiler))

    full = output or actions.declare_file(name + ".o")
    use_minimized_bitcode = thin_lto and not cc_common.is_enabled(
        feature_configuration = feature_configuration,
        feature_name = "no_use_lto_indexing_bitcode_file",
    )
    minimized = actions.declare_file(name + ".indexing.o") if use_minimized_bitcode else None

    extensions, fdo_inputs = _fdo_variables_and_inputs(cc_toolchain, feature_configuration, use_fdo)
    if minimized:
        extensions["lto_indexing_bitcode_file"] = minimized.path
    variables = cc_common.create_compile_variables(
        cc_toolchain = cc_toolchain,
        feature_configuration = feature_configuration,
        source_file = src.path,
        output_file = full.path,
        use_pic = use_pic,
        user_compile_flags = user_compile_flags + ["-x", "ir"],
        variables_extension = extensions,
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
        inputs = depset([src], transitive = [fdo_inputs]),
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
    objects = depset([full])
    compilation_kwargs = {}
    if thin_lto:
        compilation_kwargs["lto_compilation_context"] = cc_common.create_lto_compilation_context(objects = {
            full: (minimized, user_compile_flags),
        })
    return cc_common.create_compilation_outputs(
        objects = objects,
        pic_objects = objects if use_pic else depset(),
        **compilation_kwargs
    )

cc_common_ext = struct(
    llvm_ir_compile = _llvm_ir_compile,
)

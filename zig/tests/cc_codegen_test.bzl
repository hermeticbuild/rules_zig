"""Contracts for the independent Clang code-generation path."""

load("@bazel_features//:features.bzl", "bazel_features")
load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("@bazel_skylib//rules:write_file.bzl", "write_file")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("@rules_cc//cc/toolchains:fdo_profile.bzl", "fdo_profile")
load("//zig:defs.bzl", "zig_configure_test")
load("//zig/private/providers:zig_settings_info.bzl", "ZigSettingsInfo")
load(":util.bzl", "assert_find_action", "canonical_label")

_SETTING = canonical_label("@//zig/settings:use_cc_toolchain_codegen")
_HOST_SETTING = canonical_label("@//zig/settings:host_use_cc_toolchain_codegen")
_SETTINGS = {
    _SETTING: True,
    "//command_line_option:features": ["-thin_lto"],
    "//command_line_option:platforms": canonical_label("@//zig/tests/platforms:x86_64-linux"),
    canonical_label("@//zig/settings:use_cc_common_link"): False,
    canonical_label("@zig_toolchains//:version"): "0.17.1",
}

def _pipeline_test_impl(ctx):
    env = analysistest.begin(ctx)
    emit = assert_find_action(env, "ZigEmitBitcode")
    runtime = assert_find_action(env, "ZigCompilerRuntime")
    link = assert_find_action(env, "CppLink")
    actions = analysistest.target_actions(env)
    native = [action for action in actions if action.mnemonic == "ZigClangCompile"]
    asserts.equals(env, 2, len(native))
    asserts.false(env, any([action.mnemonic in ("ZigThinLTOPrepare", "CcLtoBackendCompile") for action in actions]))
    if emit and runtime and link:
        for frontend in (emit, runtime):
            raw = frontend.outputs.to_list()[0]
            asserts.true(env, raw.basename.endswith(".raw.bc"))
            asserts.true(env, "--verbose-llvm-bc=" + raw.path in frontend.argv)
            asserts.true(env, "-fno-libllvm" in frontend.argv)
            asserts.true(env, "-fno-emit-bin" in frontend.argv)
            consumers = [action for action in native if raw in action.inputs.to_list()]
            asserts.equals(env, 1, len(consumers))
            if consumers:
                action = consumers[0]
                asserts.equals(env, frontend == runtime, "-fno-lto" in action.argv)
                if ctx.attr.lto:
                    asserts.true(env, "-flto=" + ctx.attr.lto in action.argv)
                    if frontend == runtime:
                        asserts.true(env, action.argv.index("-fno-lto") > action.argv.index("-flto=" + ctx.attr.lto))
                asserts.true(env, action.outputs.to_list()[0] in link.inputs.to_list())
        asserts.true(env, "-lc" in emit.argv)
        asserts.true(env, "-lc" in runtime.argv)
        if ctx.attr.lto:
            asserts.true(env, "-flto=" + ctx.attr.lto in link.argv)
    return analysistest.end(env)

_pipeline_test = analysistest.make(_pipeline_test_impl, attrs = {"lto": attr.string()}, config_settings = _SETTINGS)
_linker_full_lto_test = analysistest.make(_pipeline_test_impl, attrs = {"lto": attr.string(default = "full")}, config_settings = _SETTINGS | {
    "//command_line_option:copt": ["-flto=full"],
    "//command_line_option:linkopt": ["-flto=full"],
})

def _distributed_lto_test_impl(ctx):
    env = analysistest.begin(ctx)
    emit = assert_find_action(env, "ZigEmitBitcode")
    prepare = assert_find_action(env, "ZigThinLTOPrepare")
    runtime = assert_find_action(env, "ZigCompilerRuntime")
    compile = assert_find_action(env, "ZigClangCompile")
    link = assert_find_action(env, "CppLink")
    if emit and prepare and runtime and compile and link:
        asserts.true(env, emit.outputs.to_list()[0] in prepare.inputs.to_list())
        asserts.true(env, runtime.outputs.to_list()[0] in compile.inputs.to_list())
        asserts.true(env, "-fno-lto" in compile.argv)
        asserts.true(env, compile.outputs.to_list()[0] in link.inputs.to_list())
    return analysistest.end(env)

_DISTRIBUTED = {
    "//command_line_option:features": ["thin_lto", "-thin_lto_all_linkstatic_use_shared_nonlto_backends"],
}

_distributed_lto_test = analysistest.make(_distributed_lto_test_impl, config_settings = _SETTINGS | _DISTRIBUTED)

def _fdo_test_impl(ctx):
    env = analysistest.begin(ctx)
    raw = assert_find_action(env, "ZigEmitBitcode").outputs.to_list()[0]
    profiled = []
    for action in analysistest.target_actions(env):
        if action.mnemonic not in ("ZigClangCompile", "ZigThinLTOPrepare", "CcLtoBackendCompile"):
            continue
        inputs = action.inputs.to_list()
        flags = [arg for arg in action.argv if arg.startswith(("-fprofile-generate=", "-fprofile-use="))]
        if raw not in inputs:
            # Neither compiler-rt nor the ThinLTO backend should read the profile.
            asserts.equals(env, [], flags)
            asserts.false(env, any([f.extension == "profdata" for f in inputs]))
            continue
        profiled.append(action.mnemonic)
        if ctx.attr.instrument:
            asserts.equals(env, ["-fprofile-generate=profiles"], flags)
        else:
            profiles = [f.path for f in inputs if f.extension == "profdata"]
            asserts.equals(env, 1, len(profiles))
            asserts.equals(env, ["-fprofile-use=" + path for path in profiles], flags)
    asserts.equals(env, [ctx.attr.compile_action], profiled)
    return analysistest.end(env)

def _fdo_test(*, instrument, distributed):
    profile = {
        "//command_line_option:fdo_instrument": "profiles",
    } if instrument else {
        "//command_line_option:fdo_profile": canonical_label("@//zig/tests:codegen_profile"),
    }
    return analysistest.make(
        _fdo_test_impl,
        attrs = {
            "instrument": attr.bool(default = instrument),
            "compile_action": attr.string(default = "ZigThinLTOPrepare" if distributed else "ZigClangCompile"),
        },
        config_settings = _SETTINGS | profile | (_DISTRIBUTED if distributed else {}) | {
            "//command_line_option:compilation_mode": "opt",
        },
    )

_instrument_test = _fdo_test(instrument = True, distributed = False)
_optimize_test = _fdo_test(instrument = False, distributed = False)
_thin_instrument_test = _fdo_test(instrument = True, distributed = True)
_thin_optimize_test = _fdo_test(instrument = False, distributed = True)

def _exclude_runtime_test_impl(ctx):
    env = analysistest.begin(ctx)
    emit = assert_find_action(env, "ZigEmitBitcode")
    compile = assert_find_action(env, "ZigClangCompile")
    link = assert_find_action(env, "CppLink")
    asserts.false(env, any([action.mnemonic == "ZigCompilerRuntime" for action in analysistest.target_actions(env)]))
    if emit and compile and link:
        optimization_flags = [flag for flag in compile.argv if flag.startswith("-O")]
        asserts.equals(env, ["-Oz"], optimization_flags[-1:], "ReleaseSmall must select -Oz for Clang.")
        asserts.true(env, "-fno-compiler-rt" in emit.argv)
        asserts.true(env, emit.outputs.to_list()[0] in compile.inputs.to_list())
        asserts.true(env, compile.outputs.to_list()[0] in link.inputs.to_list())
        asserts.false(env, any(["compiler_rt" in file.basename for file in link.inputs.to_list()]))
    return analysistest.end(env)

_exclude_runtime_test = analysistest.make(_exclude_runtime_test_impl, config_settings = _SETTINGS | {
    canonical_label("@//zig/settings:mode"): "release_small",
})

def _split_exec_test_impl(ctx):
    env = analysistest.begin(ctx)
    emit = assert_find_action(env, "ZigEmitBitcode")
    runtime = assert_find_action(env, "ZigCompilerRuntime")
    for action in (emit, runtime):
        if action:
            asserts.true(env, "_x86_64-linux/zig" in action.argv[0], action.argv[0])
    compiles = [action for action in analysistest.target_actions(env) if action.mnemonic == "ZigClangCompile"]
    asserts.equals(env, 2, len(compiles))
    for action in compiles:
        asserts.true(env, "llvm-toolchain-minimal-linux-arm64/" in action.argv[0], action.argv[0])
    return analysistest.end(env)

_split_exec_test = analysistest.make(_split_exec_test_impl, config_settings = _SETTINGS | {
    "//command_line_option:extra_execution_platforms": [
        canonical_label("@//zig/tests/platforms:x86_64-linux"),
        canonical_label("@//zig/tests/platforms:aarch64-linux"),
    ],
})

def _archive_test_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)
    native = assert_find_action(env, "ZigClangCompile")
    if native:
        libraries = [library for item in target[CcInfo].linking_context.linker_inputs.to_list() for library in item.libraries if item.owner == target.label]
        asserts.equals(env, 1, len(libraries))
        if libraries:
            asserts.equals(env, native.outputs.to_list(), libraries[0].objects or libraries[0].pic_objects)
    return analysistest.end(env)

_archive_test = analysistest.make(_archive_test_impl, config_settings = _SETTINGS)

def _auxiliary_test_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)
    emit = assert_find_action(env, "ZigEmitBitcode")
    asserts.equals(env, [], target[DefaultInfo].files.to_list())
    asserts.false(env, any([action.mnemonic in ("ZigClangCompile", "CppLink", "ZigCompilerRuntime") for action in analysistest.target_actions(env)]))
    if emit:
        groups = target[OutputGroupInfo]
        for files, extension, option in [
            (groups.llvm_ir, "ll", "--verbose-llvm-ir="),
            (groups.llvm_bc, "bc", "--verbose-llvm-bc="),
        ]:
            outputs = files.to_list()
            asserts.equals(env, [extension], [file.extension for file in outputs])
            for file in outputs:
                asserts.true(env, file in emit.outputs.to_list())
                asserts.true(env, option + file.path in emit.argv)
    return analysistest.end(env)

_auxiliary_test = analysistest.make(_auxiliary_test_impl, config_settings = _SETTINGS)

def _disabled_test_impl(ctx):
    env = analysistest.begin(ctx)
    compile = assert_find_action(env, "ZigBuildExe")
    if compile:
        asserts.true(env, "_aarch64-linux/zig" in compile.argv[0], compile.argv[0])
    asserts.false(env, any([action.mnemonic == "ZigClangCompile" for action in analysistest.target_actions(env)]))
    return analysistest.end(env)

_disabled_test = analysistest.make(_disabled_test_impl, config_settings = _SETTINGS | {
    _SETTING: False,
    # Both platforms have Zig. Only the second has Clang for the x86-64 target.
    "//command_line_option:extra_execution_platforms": [
        canonical_label("@//zig/tests/platforms:aarch64-linux"),
        canonical_label("@//zig/tests/platforms:x86_64-linux"),
    ],
})

def _host_test_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.equals(env, ctx.attr.expected, analysistest.target_under_test(env)[ZigSettingsInfo].use_cc_toolchain_codegen)
    return analysistest.end(env)

_host_enabled_test = analysistest.make(_host_test_impl, attrs = {"expected": attr.bool()}, config_settings = {_SETTING: False, _HOST_SETTING: True})
_host_disabled_test = analysistest.make(_host_test_impl, attrs = {"expected": attr.bool()}, config_settings = {_SETTING: True, _HOST_SETTING: False})

def _unsupported_test_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.expect_failure(env, ctx.attr.message)
    return analysistest.end(env)

def _incremental_test_impl(ctx):
    env = analysistest.begin(ctx)
    emit = assert_find_action(env, "ZigIncrementalCompile")
    actions = analysistest.target_actions(env)
    asserts.equals(env, [], [action.mnemonic for action in actions if action.mnemonic == "ZigEmitBitcode"])
    if emit:
        raw = emit.outputs.to_list()[0]
        asserts.true(env, raw.basename.endswith(".raw.bc"))
        consumers = [action for action in actions if raw in action.inputs.to_list()]
        asserts.equals(env, ["ZigClangCompile"], [action.mnemonic for action in consumers])
    return analysistest.end(env)

def _incremental_one_shot_test_impl(ctx):
    env = analysistest.begin(ctx)
    assert_find_action(env, "ZigEmitBitcode")
    actions = analysistest.target_actions(env)
    asserts.equals(env, [], [action.mnemonic for action in actions if action.mnemonic == "ZigIncrementalCompile"])
    return analysistest.end(env)

_INCREMENTAL_SETTINGS = _SETTINGS | {canonical_label("@//zig/settings:incremental"): True}
_incremental_test = analysistest.make(_incremental_test_impl, config_settings = _INCREMENTAL_SETTINGS)
_incremental_aarch64_test = analysistest.make(_incremental_test_impl, config_settings = _INCREMENTAL_SETTINGS | {
    "//command_line_option:platforms": canonical_label("@//zig/tests/platforms:aarch64-linux"),
})
_incremental_one_shot_test = analysistest.make(_incremental_one_shot_test_impl, config_settings = _INCREMENTAL_SETTINGS)

_worker_test = analysistest.make(_unsupported_test_impl, attrs = {"message": attr.string()}, expect_failure = True, config_settings = _SETTINGS | {canonical_label("@//zig/settings:use_worker"): True})
_reject_zig_flto_test = analysistest.make(_unsupported_test_impl, attrs = {"message": attr.string()}, expect_failure = True, config_settings = _SETTINGS | {canonical_label("@//zig/settings:zigopt"): ["-flto"]})
_fuzz_test = analysistest.make(_unsupported_test_impl, attrs = {"message": attr.string()}, expect_failure = True, config_settings = _SETTINGS | {canonical_label("@//zig/settings:zigopt"): ["-ffuzz"]})
_runtime_mode_test = analysistest.make(_unsupported_test_impl, attrs = {"message": attr.string()}, expect_failure = True, config_settings = _SETTINGS | {canonical_label("@//zig/settings:zigopt"): ["--debug-rt=Debug"]})
_assembly_test = analysistest.make(_unsupported_test_impl, attrs = {"message": attr.string()}, expect_failure = True, config_settings = _SETTINGS)

def cc_codegen_test_suite(name):
    """Declare analysis tests for C/C++ toolchain code generation.

    Args:
        name: Test suite name.
    """
    if bazel_features.cc.cc_common_is_in_rules_cc:
        # Analysis only. No compiler reads this placeholder.
        write_file(name = "codegen_profile_data", out = "codegen.profdata", content = [])
        fdo_profile(name = "codegen_profile", profile = "codegen_profile_data")

    tests = []
    for suffix, test_rule, target, attrs in [
        ("binary", _pipeline_test, "//zig/tests/simple-binary:binary", {}),
        ("linker_full_lto", _linker_full_lto_test, "//zig/tests/simple-binary:binary", {}),
        ("exclude_runtime", _exclude_runtime_test, "//zig/tests/simple-binary:binary_no_compiler_runtime", {}),
        ("test", _pipeline_test, "//zig/tests/simple-test:test", {}),
        ("shared", _pipeline_test, "//zig/tests/simple-shared-library:shared", {}),
        ("archive", _archive_test, "//zig/tests/simple-library:library", {}),
        ("auxiliary", _auxiliary_test, "//zig/tests/emit-attr:static_emit_ir_and_bc_only", {}),
        ("disabled", _disabled_test, "//zig/tests/simple-binary:binary", {}),
        ("host_enabled", _host_enabled_test, "//zig/tests:exec_settings", {"expected": True}),
        ("host_disabled", _host_disabled_test, "//zig/tests:exec_settings", {"expected": False}),
        ("worker", _worker_test, "//zig/tests/simple-binary:binary", {"message": "does not support non-incremental worker compilation"}),
        ("incremental", _incremental_test, "//zig/tests/simple-binary:binary", {}),
        ("incremental_aarch64", _incremental_aarch64_test, "//zig/tests/simple-binary:binary", {}),
        ("incremental_test", _incremental_test, "//zig/tests/simple-test:test", {}),
        ("incremental_shared", _incremental_test, "//zig/tests/simple-shared-library:shared", {}),
        ("incremental_archive", _incremental_test, "//zig/tests/simple-library:library", {}),
        ("incremental_llvm_ir", _incremental_one_shot_test, "//zig/tests/emit-attr:static_emit_ir_and_bc_only", {}),
        ("reject_zig_flto", _reject_zig_flto_test, "//zig/tests/simple-binary:binary", {"message": "cannot be combined with Zig option '-flto'"}),
        ("fuzz", _fuzz_test, "//zig/tests/simple-binary:binary", {"message": "cannot be combined with Zig option '-ffuzz'"}),
        ("runtime_mode", _runtime_mode_test, "//zig/tests/simple-binary:binary", {"message": "cannot be combined with Zig option '--debug-rt=Debug'"}),
        ("assembly", _assembly_test, "//zig/tests/emit-attr:binary_emit_asm", {"message": "does not support linker_script or auxiliary assembly output"}),
    ] + ([
        ("split_exec", _split_exec_test, "//zig/tests/simple-binary:binary_split_exec", {}),
        ("distributed_lto", _distributed_lto_test, "//zig/tests/simple-binary:binary", {}),
        ("instrument", _instrument_test, "//zig/tests/simple-binary:binary", {}),
        ("optimize", _optimize_test, "//zig/tests/simple-binary:binary", {}),
        ("thin_instrument", _thin_instrument_test, "//zig/tests/simple-binary:binary", {}),
        ("thin_optimize", _thin_optimize_test, "//zig/tests/simple-binary:binary", {}),
    ] if bazel_features.cc.cc_common_is_in_rules_cc else []):
        test_name = name + "_" + suffix
        test_rule(name = test_name + "_actual", size = "small", target_under_test = target, tags = ["manual"], **attrs)
        toolchains = ["@llvm//toolchain:linux_x86_64_to_linux_x86_64"]
        if suffix in ("split_exec", "disabled"):
            toolchains.append("@llvm//toolchain:linux_aarch64_to_linux_aarch64")
        if suffix == "split_exec":
            toolchains.append("@llvm//toolchain:linux_aarch64_to_linux_x86_64")
        if suffix == "incremental_aarch64":
            toolchains.append("@llvm//toolchain:linux_x86_64_to_linux_aarch64")
        zig_configure_test(
            name = test_name,
            size = "small",
            actual = test_name + "_actual",
            extra_toolchains = toolchains,
            target_compatible_with = [
                "@platforms//os:linux",
                "@platforms//cpu:x86_64",
            ],
            zig_version = "0.17.1",
        )
        tests.append(test_name)
    native.test_suite(name = name, tests = tests)

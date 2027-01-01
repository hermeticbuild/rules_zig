"""Analysis tests for target libc installations."""

load("@bazel_skylib//lib:partial.bzl", "partial")
load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts", "unittest")
load(":util.bzl", "assert_find_action", "assert_find_unique_option", "canonical_label")

_SETTINGS = {
    "//command_line_option:platforms": canonical_label("@//zig/tests/platforms:x86_64-linux"),
    "//command_line_option:extra_toolchains": [
        canonical_label("@//zig/tests/libc:toolchain"),
        canonical_label("@//zig/tests/translate-c-action:fake_translate_c_toolchain"),
        canonical_label("@buildbuddy_toolchain//:cc_toolchain"),
    ],
    "//command_line_option:extra_execution_platforms": [canonical_label("@buildbuddy_toolchain//:platform_linux_x86_64")],
    canonical_label("@zig_toolchains//:version"): "0.17.1",
}

def _config_impl(ctx):
    env = analysistest.begin(ctx)
    action = assert_find_action(env, "FileWrite")
    root = action.outputs.to_list()[0].dirname
    fields = dict([line.split("=", 1) for line in action.content.splitlines() if line])
    asserts.equals(env, {
        "include_dir": root + "/include",
        "sys_include_dir": root + "/include",
        "crt_dir": root + "/lib",
        "gcc_dir": root + "/lib",
        "msvc_lib_dir": "",
        "kernel32_lib_dir": "",
        "darwin_sdk_dir": "",
    }, fields)
    return analysistest.end(env)

_config_test = analysistest.make(_config_impl)

def _path_config_impl(ctx):
    env = analysistest.begin(ctx)
    action = assert_find_action(env, "FileWrite")
    fields = dict([line.split("=", 1) for line in action.content.splitlines() if line])
    asserts.equals(env, {
        "include_dir": "/opt/sdk/include",
        "sys_include_dir": "/opt/sdk/include/x86_64-linux-gnu",
        "crt_dir": "/opt/sdk/lib",
        "gcc_dir": "/opt/sdk/gcc",
        "msvc_lib_dir": "",
        "kernel32_lib_dir": "",
        "darwin_sdk_dir": "",
    }, fields)
    return analysistest.end(env)

_path_config_test = analysistest.make(_path_config_impl)

def _relative_path_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.expect_failure(env, "cc_dir_path must be an absolute path")
    return analysistest.end(env)

_relative_path_test = analysistest.make(_relative_path_impl, expect_failure = True)

def _assert_libc(env, action, *, link = False, standalone = False):
    inputs = {f.short_path: f for f in action.inputs.to_list()}
    config = inputs["zig/tests/libc/glibc.txt"]
    asserts.true(env, "zig/tests/libc/include" in inputs)
    asserts.equals(env, link, "zig/tests/libc/lib" in inputs)
    if standalone:
        options = action.argv[:action.argv.index("--")]
        asserts.true(env, "--libc=" + config.path in options)
        asserts.true(env, "-lc" in options)
        asserts.true(env, "--target=x86_64-linux-gnu.2.28" in options)
    else:
        asserts.equals(env, config.path, assert_find_unique_option(env, "--libc", action.argv))
        asserts.equals(env, "x86_64-linux-gnu.2.28", assert_find_unique_option(env, "-target", action.argv))

def _zig_link_impl(ctx):
    env = analysistest.begin(ctx)
    action = assert_find_action(env, "ZigBuildExe")
    _assert_libc(env, action, link = True)
    _assert_libc(env, assert_find_action(env, "ZigBuildDocs"))
    asserts.false(env, "-lc" in action.argv)
    return analysistest.end(env)

_zig_link_test = analysistest.make(
    _zig_link_impl,
    config_settings = _SETTINGS | {canonical_label("@//zig/settings:use_cc_common_link"): False},
)

def _incremental_impl(ctx):
    env = analysistest.begin(ctx)
    action = assert_find_action(env, "ZigIncrementalCompile")
    _assert_libc(env, action, link = True)
    config = assert_find_unique_option(env, "--libc", action.argv)
    asserts.true(env, "input=" + config in action.argv)
    return analysistest.end(env)

_incremental_test = analysistest.make(
    _incremental_impl,
    config_settings = _SETTINGS | {
        canonical_label("@//zig/settings:use_cc_common_link"): False,
        canonical_label("@//zig/settings:use_worker"): True,
        canonical_label("@//zig/settings:use_zig_new_linker"): True,
        canonical_label("@//zig/settings:incremental"): True,
    },
)

def _cc_link_impl(ctx):
    env = analysistest.begin(ctx)
    _assert_libc(env, assert_find_action(env, "ZigBuildObj"))
    _assert_libc(env, assert_find_action(env, "ZigCompilerRuntime"))
    asserts.false(env, "--libc" in assert_find_action(env, "CppLink").argv)
    return analysistest.end(env)

_cc_link_test = analysistest.make(
    _cc_link_impl,
    config_settings = _SETTINGS | {canonical_label("@//zig/settings:use_cc_common_link"): True},
)

def _translation_test(standalone):
    def _impl(ctx):
        env = analysistest.begin(ctx)
        _assert_libc(env, assert_find_action(env, "ZigTranslateC"), standalone = standalone)
        return analysistest.end(env)

    return analysistest.make(
        _impl,
        config_settings = _SETTINGS | {canonical_label("@//zig/settings:use_standalone_translate_c"): standalone},
    )

_builtin_test = _translation_test(False)
_standalone_test = _translation_test(True)

def libc_test_suite(name):
    unittest.suite(
        name,
        partial.make(_config_test, target_under_test = "//zig/tests/libc:glibc", size = "small"),
        partial.make(_path_config_test, target_under_test = "//zig/tests/libc:system_glibc", size = "small"),
        partial.make(_relative_path_test, target_under_test = "//zig/tests/libc:relative_path", size = "small"),
        partial.make(_zig_link_test, target_under_test = "//zig/tests/simple-binary:binary", size = "small"),
        partial.make(_incremental_test, target_under_test = "//zig/tests/simple-binary:binary", size = "small"),
        partial.make(_cc_link_test, target_under_test = "//zig/tests/simple-binary:binary", size = "small"),
        partial.make(_builtin_test, target_under_test = "//zig/tests/translate-c-action:c_module_cross", size = "small"),
        partial.make(_standalone_test, target_under_test = "//zig/tests/translate-c-action:c_module_cross", size = "small"),
    )

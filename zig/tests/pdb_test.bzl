"""Analysis tests for the PDB that Zig writes for Windows targets."""

load("@bazel_features//:features.bzl", "bazel_features")
load("@bazel_skylib//lib:partial.bzl", "partial")
load("@bazel_skylib//lib:paths.bzl", "paths")
load("@bazel_skylib//lib:sets.bzl", "sets")
load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts", "unittest")
load(":util.bzl", "assert_find_action", "canonical_label")

_EXTRA_TOOLCHAINS = "//command_line_option:extra_toolchains"
_STRIP = "//command_line_option:strip"
_TARGET_PLATFORM = "//command_line_option:platforms"
_SETTINGS_MODE = canonical_label("@//zig/settings:mode")

_PLATFORM_X86_64_LINUX = canonical_label("@//zig/tests/platforms:x86_64-linux")
_PLATFORM_X86_64_WINDOWS = canonical_label("@//zig/tests/platforms:x86_64-windows")
_TOOLCHAIN_UNCONSTRAINED_DEFAULT_TEST = canonical_label("@//zig/tests/platforms:unconstrained_default_test_toolchain")

def _config(platform, mode = "debug", strip = "never"):
    config_settings = {
        _SETTINGS_MODE: mode,
        _STRIP: strip,
        _TARGET_PLATFORM: platform,
    }
    if bazel_features.toolchains.has_default_test_toolchain_type:
        config_settings[_EXTRA_TOOLCHAINS] = _TOOLCHAIN_UNCONSTRAINED_DEFAULT_TEST
    return config_settings

def _define_pdb_declared_test(mnemonic):
    def _test_impl(ctx):
        env = analysistest.begin(ctx)
        target = analysistest.target_under_test(env)
        output_groups = target[OutputGroupInfo]

        asserts.true(env, hasattr(output_groups, "pdb"), "A Windows target with debug info should expose its PDB.")
        pdbs = output_groups.pdb.to_list() if hasattr(output_groups, "pdb") else []
        asserts.equals(env, 1, len(pdbs), "Exactly one PDB should be exposed.")
        if pdbs:
            pdb = pdbs[0]
            binary = target.files.to_list()[0]
            asserts.equals(env, paths.replace_extension(binary.basename, ".pdb"), pdb.basename)
            asserts.equals(env, binary.dirname, pdb.dirname, "The PDB should sit next to the binary.")

            action = assert_find_action(env, mnemonic)
            asserts.true(env, sets.contains(sets.make(action.outputs.to_list()), pdb), "The Zig compile action should produce the PDB.")

            runfiles = target[DefaultInfo].default_runfiles.files.to_list()
            asserts.true(env, pdb in runfiles, "The PDB should be in the runfiles.")

        return analysistest.end(env)

    return analysistest.make(_test_impl, config_settings = _config(_PLATFORM_X86_64_WINDOWS))

_pdb_binary_test = _define_pdb_declared_test("ZigBuildExe")
_pdb_test_test = _define_pdb_declared_test("ZigBuildTest")
_pdb_shared_library_test = _define_pdb_declared_test("ZigBuildSharedLib")

def _pdb_release_small_zigopts_debug_test_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)
    asserts.true(env, hasattr(target[OutputGroupInfo], "pdb"), "-O Debug in zigopts should override ReleaseSmall mode.")
    return analysistest.end(env)

_pdb_release_small_zigopts_debug_test = analysistest.make(
    _pdb_release_small_zigopts_debug_test_impl,
    config_settings = _config(_PLATFORM_X86_64_WINDOWS, mode = "release_small"),
)

def _no_pdb_test_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)

    asserts.false(env, hasattr(target[OutputGroupInfo], "pdb"), "No PDB should be declared when Zig writes none.")
    for action in analysistest.target_actions(env):
        for output in action.outputs.to_list():
            asserts.false(env, output.extension == "pdb", "No action should declare a PDB.")

    return analysistest.end(env)

_no_pdb_linux_test = analysistest.make(_no_pdb_test_impl, config_settings = _config(_PLATFORM_X86_64_LINUX))
_no_pdb_strip_test = analysistest.make(_no_pdb_test_impl, config_settings = _config(_PLATFORM_X86_64_WINDOWS, strip = "always"))
_no_pdb_release_small_test = analysistest.make(_no_pdb_test_impl, config_settings = _config(_PLATFORM_X86_64_WINDOWS, mode = "release_small"))
_no_pdb_strip_debug_symbols_test = analysistest.make(_no_pdb_test_impl, config_settings = _config(_PLATFORM_X86_64_WINDOWS))
_no_pdb_zigopts_release_small_test = analysistest.make(_no_pdb_test_impl, config_settings = _config(_PLATFORM_X86_64_WINDOWS))

def pdb_test_suite(name):
    unittest.suite(
        name,
        partial.make(_pdb_binary_test, name = "pdb_binary_test", target_under_test = "//zig/tests/simple-binary:binary", size = "small"),
        partial.make(_pdb_test_test, name = "pdb_test_test", target_under_test = "//zig/tests/simple-test:test", size = "small"),
        partial.make(_pdb_shared_library_test, name = "pdb_shared_library_test", target_under_test = "//zig/tests/simple-shared-library:shared", size = "small"),
        partial.make(_no_pdb_linux_test, name = "no_pdb_linux_test", target_under_test = "//zig/tests/simple-binary:binary", size = "small"),
        partial.make(_no_pdb_strip_test, name = "no_pdb_strip_test", target_under_test = "//zig/tests/simple-binary:binary", size = "small"),
        partial.make(_no_pdb_release_small_test, name = "no_pdb_release_small_test", target_under_test = "//zig/tests/simple-binary:binary", size = "small"),
        partial.make(_no_pdb_strip_debug_symbols_test, name = "no_pdb_strip_debug_symbols_test", target_under_test = "//zig/tests/strip_debug_symbols:binary-strip", size = "small"),
        partial.make(_no_pdb_zigopts_release_small_test, name = "no_pdb_zigopts_release_small_test", target_under_test = "//zig/tests/simple-binary:binary_zigopts_release_small", size = "small"),
        partial.make(_pdb_binary_test, name = "pdb_zigopts_release_small_no_strip_test", target_under_test = "//zig/tests/simple-binary:binary_zigopts_release_small_no_strip", size = "small"),
        partial.make(_pdb_release_small_zigopts_debug_test, name = "pdb_release_small_zigopts_debug_test", target_under_test = "//zig/tests/simple-binary:binary_zigopts_debug", size = "small"),
    )

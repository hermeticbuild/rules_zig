"""Test-only C toolchain with chosen builtin include directories."""

load("@rules_cc//cc:defs.bzl", "cc_toolchain")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/toolchains:cc_toolchain_config_info.bzl", "CcToolchainConfigInfo")

def _fake_cc_toolchain_config_impl(ctx):
    return cc_common.create_cc_toolchain_config_info(
        ctx = ctx,
        compiler = "fake",
        cxx_builtin_include_directories = ctx.attr.include_directories,
        target_cpu = "fake",
        tool_paths = [],
        toolchain_identifier = ctx.label.name,
    )

_fake_cc_toolchain_config = rule(
    implementation = _fake_cc_toolchain_config_impl,
    attrs = {"include_directories": attr.string_list()},
    provides = [CcToolchainConfigInfo],
)

def fake_cc_toolchain(*, name, include_directories):
    _fake_cc_toolchain_config(
        name = name + "_config",
        include_directories = include_directories,
    )
    cc_toolchain(
        name = name + "_impl",
        all_files = ":BUILD.bazel",
        compiler_files = ":BUILD.bazel",
        dwp_files = ":BUILD.bazel",
        linker_files = ":BUILD.bazel",
        objcopy_files = ":BUILD.bazel",
        strip_files = ":BUILD.bazel",
        toolchain_config = name + "_config",
    )
    native.toolchain(
        name = name,
        toolchain = name + "_impl",
        toolchain_type = "@bazel_tools//tools/cpp:toolchain_type",
    )

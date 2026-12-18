"""Compatibility bindings for rules_cc APIs that differ between Bazel 8 and 9."""

load("@bazel_features//:features.bzl", "bazel_features")

def _cc_common_link(rctx):
    rctx.file("BUILD.bazel", """\
exports_files(["cc_common_link.bzl", "fdo.bzl"])
""")

    # Bazel 8 cannot load rules_cc's Starlark compile implementation.
    rctx.file("fdo.bzl", """\
load("@rules_cc//cc/private/compile:compile_build_variables.bzl", _fdo = "get_fdo_variables_and_inputs")
get_fdo_variables_and_inputs = _fdo
""" if bazel_features.cc.cc_common_is_in_rules_cc else "get_fdo_variables_and_inputs = None\n")
    rctx.file("cc_common_link.bzl", """\
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")

def cc_common_link(*args, **kwargs):
    return cc_common.link(*args, **kwargs)
""")

cc_common_link = repository_rule(
    implementation = _cc_common_link,
)

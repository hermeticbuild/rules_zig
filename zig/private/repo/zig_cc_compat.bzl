"""Keep rules_cc's Starlark-only compile internals out of Bazel 8 loads."""

load("@bazel_features//:features.bzl", "bazel_features")

def _zig_cc_compat_impl(rctx):
    # On Bazel 8 even loading compile_build_variables.bzl fails because
    # cc_info.bzl requires Starlarkification APIs added in Bazel 9.
    starlark_cc = bazel_features.cc.cc_common_is_in_rules_cc
    rctx.file("BUILD.bazel", """\
load("@bazel_skylib//:bzl_library.bzl", "bzl_library")

bzl_library(
    name = "fdo",
    srcs = ["fdo.bzl"],
    visibility = ["//visibility:public"],
    deps = %s,
)
""" % (["@rules_cc//cc/private/compile:compile_build_variables"] if starlark_cc else []))
    rctx.file("fdo.bzl", """\
load("@rules_cc//cc/private/compile:compile_build_variables.bzl", _get_fdo_variables_and_inputs = "get_fdo_variables_and_inputs")

get_fdo_variables_and_inputs = _get_fdo_variables_and_inputs
""" if starlark_cc else "get_fdo_variables_and_inputs = None\n")

zig_cc_compat = repository_rule(implementation = _zig_cc_compat_impl)

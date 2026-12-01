"""Compatibility wrapper for Bazel 8's bundled cc_common.link private API."""

def _cc_common_link(rctx):
    rctx.file("BUILD.bazel", """\
exports_files(["cc_common_link.bzl"])
""")
    rctx.file("cc_common_link.bzl", """\
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")

def cc_common_link(*args, **kwargs):
    return cc_common.link(*args, **kwargs)
""")

cc_common_link = repository_rule(
    implementation = _cc_common_link,
)

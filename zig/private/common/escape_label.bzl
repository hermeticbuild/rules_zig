"""Utility function for escaping Bazel labels into valid path components."""

load("@rules_cc//cc/common:cc_common.bzl", "cc_common")

# Match cc_common.escape_label for translate-c names that are not Bazel labels.
_PATH_ESCAPE_REPLACEMENTS = {
    "_": "_U",
    "/": "_S",
    "\\": "_B",
    ":": "_C",
    "@": "_A",
}

# buildifier: disable=function-docstring
def escape_label(*, label):
    if hasattr(cc_common, "escape_label"):
        return cc_common.escape_label(label = label)

    # Bazel 8's bundled cc_common does not expose escape_label.
    path = label.package + ":" + label.name
    if label.repo_name:
        path = label.repo_name + "@" + path
    return escape_label_str(path)

# buildifier: disable=function-docstring
def escape_label_str(label_str):
    result = []
    for idx in range(len(label_str)):
        c = label_str[idx]
        result.append(_PATH_ESCAPE_REPLACEMENTS.get(
            c,
            c,  # no escaping by default
        ))
    return "".join(result)

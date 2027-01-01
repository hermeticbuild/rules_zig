"""Path validation for non-hermetic toolchains."""

def _is_absolute_path(path):
    # bazel_skylib paths.is_absolute only supports Unix-style paths.
    return (
        path.startswith("/") or
        path.startswith("\\\\") or
        (len(path) >= 3 and path[1] == ":" and (path[2] == "/" or path[2] == "\\"))
    )

def validate_absolute_path(*, attr_name, path):
    """Check that a toolchain path is absolute.

    Args:
      attr_name: Name of the attribute to report on failure.
      path: Path supplied by the toolchain author.
    """
    if not _is_absolute_path(path):
        fail("{} must be an absolute path, got '{}'.".format(attr_name, path))

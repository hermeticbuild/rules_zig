"""Defines the provider for a target libc installation."""

DOC = """\
The libc configuration and the files required by each type of Zig action.
"""

FIELDS = {
    "config": "The generated --libc file.",
    "compile_inputs": "The configuration and headers used by compilation and C translation.",
    "link_inputs": "The complete installation, including the startup objects and libraries.",
}

ZigLibcInfo = provider(
    doc = DOC,
    fields = FIELDS,
)

def zig_libc_args(*, libc, args, link = False, standalone = False):
    """Append the target libc flags and return the inputs they require.

    Args:
      libc: ZigLibcInfo or None for Zig's default installation.
      args: Args to receive the flags.
      link: Whether Zig performs the final link.
      standalone: Whether the arguments are for standalone translate-c 2.x.

    Returns:
      A depset of files for the action.
    """
    if not libc:
        return depset()

    if standalone:
        # Standalone translate-c only searches the installation with -lc.
        args.add(libc.config, format = "--libc=%s")
        args.add("-lc")
    else:
        args.add("--libc", libc.config)
    return libc.link_inputs if link else libc.compile_inputs

"""Defines providers for the settings rule."""

DOC = """\
Collection of all active Zig build settings.
"""

FIELDS = {
    "incremental": "Whether target compilations use experimental incremental compilation.",
    "use_worker": "Whether target compilations use a worker with private Zig caches.",
    "mode": "The Zig build mode.",
    "use_cc_common_link": "Whether to use cc_common.link to link zig binaries, tests and shared libraries.",
    "use_cc_toolchain_codegen": "Whether to use the C/C++ toolchain for Zig machine-code generation.",
    "cc_codegen_exec_group": "Execution group for Clang code generation.",
    "use_zig_new_linker": "Whether to use Zig's new linker for executables.",
    "threaded": "The Zig multi- or single-threaded setting.",
    "strip": "Whether Zig compile actions should remove debug symbols.",
    "args": "The collected compiler arguments for all active settings.",
}

ZigSettingsInfo = provider(
    doc = DOC,
    fields = FIELDS,
)

def zig_settings(*, settings, args):
    """Set flags for the given Zig build settings.

    Args:
      settings: ZigSettingsInfo, The active Zig build settings.
      args: Args; mutable, Append the needed Zig compiler flags to this object.
    """
    args.add_all(settings.args)

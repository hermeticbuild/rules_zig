"""Build the worker with the prebuilt SDK and without a dependency on itself."""

def _worker_bootstrap_transition_impl(_, __):
    return {
        # Otherwise disabling workers can build a second copy of Zig from source.
        "//zig/settings:bootstrapped": False,
        "//zig/settings:incremental": False,
        "//zig/settings:use_worker": False,
    }

_worker_bootstrap_transition = transition(
    implementation = _worker_bootstrap_transition_impl,
    inputs = [],
    outputs = [
        "//zig/settings:bootstrapped",
        "//zig/settings:incremental",
        "//zig/settings:use_worker",
    ],
)

def _zig_worker_binary_impl(ctx):
    actual = ctx.attr.actual[DefaultInfo]

    # Executable forwarding rules must own their executable artifact. The build
    # itself is still the ordinary zig_binary action behind this symlink.
    executable = ctx.actions.declare_file(ctx.label.name)
    ctx.actions.symlink(
        output = executable,
        target_file = actual.files_to_run.executable,
        is_executable = True,
    )
    return [DefaultInfo(
        executable = executable,
        runfiles = ctx.runfiles(files = [actual.files_to_run.executable]).merge(actual.default_runfiles),
    )]

zig_worker_binary = rule(
    implementation = _zig_worker_binary_impl,
    executable = True,
    cfg = _worker_bootstrap_transition,
    attrs = {
        "actual": attr.label(mandatory = True, executable = True, cfg = "target"),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    },
)

"""Run a Zig binary compiled in the execution configuration."""

def _exec_test_impl(ctx):
    actual = ctx.attr.actual[DefaultInfo]
    executable = ctx.actions.declare_file(ctx.label.name)
    ctx.actions.symlink(output = executable, target_file = ctx.executable.actual, is_executable = True)
    return [DefaultInfo(
        executable = executable,
        runfiles = ctx.runfiles(files = [ctx.executable.actual]).merge(actual.default_runfiles),
    )]

exec_test = rule(
    implementation = _exec_test_impl,
    test = True,
    attrs = {"actual": attr.label(mandatory = True, executable = True, cfg = "exec")},
)

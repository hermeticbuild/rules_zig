"""Run codegen fixtures in execution, FDO or LTO configurations."""

def _exec_test_impl(ctx):
    target = ctx.attr.actual[0] if type(ctx.attr.actual) == "list" else ctx.attr.actual
    actual = target[DefaultInfo]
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

def _instrument_impl(_settings, _attr):
    return {
        "//command_line_option:compilation_mode": "opt",
        "//command_line_option:fdo_instrument": ".",
        "//command_line_option:fdo_profile": None,
    }

_instrument = transition(
    implementation = _instrument_impl,
    inputs = [],
    outputs = ["//command_line_option:compilation_mode", "//command_line_option:fdo_instrument", "//command_line_option:fdo_profile"],
)

instrumented_binary = rule(
    implementation = _exec_test_impl,
    executable = True,
    attrs = {
        "actual": attr.label(mandatory = True, executable = True, cfg = _instrument),
        "_allowlist_function_transition": attr.label(default = "@bazel_tools//tools/allowlists/function_transition_allowlist"),
    },
)

def _lto_transition_impl(settings, attr):
    distributed = attr.lto == "distributed"
    return {
        "//command_line_option:copt": settings["//command_line_option:copt"] + ([] if distributed else ["-flto=" + attr.lto]),
        "//command_line_option:linkopt": settings["//command_line_option:linkopt"] + ([] if distributed else ["-flto=" + attr.lto]),
        "//command_line_option:features": [
            feature
            for feature in settings["//command_line_option:features"]
            if feature not in ("thin_lto", "-thin_lto")
        ] + ([
            "thin_lto",
            "-thin_lto_all_linkstatic_use_shared_nonlto_backends",
            "-thin_lto_linkstatic_tests_use_shared_nonlto_backends",
        ] if distributed else ["-thin_lto"]),
    }

_lto_transition = transition(
    implementation = _lto_transition_impl,
    inputs = ["//command_line_option:copt", "//command_line_option:linkopt", "//command_line_option:features"],
    outputs = ["//command_line_option:copt", "//command_line_option:linkopt", "//command_line_option:features"],
)

lto_test = rule(
    implementation = _exec_test_impl,
    test = True,
    attrs = {
        "actual": attr.label(mandatory = True, executable = True, cfg = _lto_transition),
        "lto": attr.string(mandatory = True, values = ["full", "thin", "distributed"]),
        "_allowlist_function_transition": attr.label(default = "@bazel_tools//tools/allowlists/function_transition_allowlist"),
    },
)

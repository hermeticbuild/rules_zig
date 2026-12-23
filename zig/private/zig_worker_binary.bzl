"""Build the worker with the prebuilt SDK and without a dependency on itself."""

load(":zig_binary.bzl", "zig_binary_rule")

visibility(["//zig/private/worker"])

def _worker_bootstrap_impl(_, __):
    # Keeping bootstrapped enabled here would build Zig again with workers disabled.
    return {
        "//zig/settings:bootstrapped": False,
        "//zig/settings:incremental": False,
        "//zig/settings:use_worker": False,
    }

_worker_bootstrap = transition(
    implementation = _worker_bootstrap_impl,
    inputs = [],
    outputs = [
        "//zig/settings:bootstrapped",
        "//zig/settings:incremental",
        "//zig/settings:use_worker",
    ],
)

zig_worker_binary = zig_binary_rule(cfg = _worker_bootstrap)

"""Implementation of the zig_libc rule."""

load("//zig/private/providers:zig_libc_info.bzl", "ZigLibcInfo")

DOC = """\
Defines a libc installation for `zig_target_toolchain`.

Each label provides a single directory matching a field of Zig's
`std.zig.LibCInstallation`. The default output is the generated `--libc` file.
It uses the backwards-compatible spelling `gcc_dir` for `cc_dir`.
The target selects the ABI and determines which directories are required.
Providing an installation leaves the decision to link libc to the consuming rule.

```bzl
load("@rules_zig//zig:toolchain.bzl", "zig_libc", "zig_target_toolchain")

zig_libc(
    name = "glibc",
    include_dir = ":headers",
    crt_dir = ":libraries",
    cc_dir = ":libraries",
)

zig_target_toolchain(
    name = "linux_x86_64",
    target = "x86_64-linux-gnu.2.28",
    libc = ":glibc",
)
```
"""

ATTRS = {
    "include_dir": attr.label(
        doc = "Directory containing stdlib.h.",
        allow_single_file = True,
        mandatory = True,
    ),
    "sys_include_dir": attr.label(
        doc = "System-specific headers. Defaults to include_dir.",
        allow_single_file = True,
    ),
    "crt_dir": attr.label(
        doc = "Directory containing startup objects such as crt1.o.",
        allow_single_file = True,
        mandatory = True,
    ),
    "cc_dir": attr.label(
        doc = "Directory containing crtbegin.o and crtend.o. Required on Linux, Haiku and SerenityOS.",
        allow_single_file = True,
    ),
    "msvc_lib_dir": attr.label(
        doc = "Directory containing vcruntime.lib on Windows with MSVC.",
        allow_single_file = True,
    ),
    "kernel32_lib_dir": attr.label(
        doc = "Directory containing kernel32.lib on Windows with MSVC.",
        allow_single_file = True,
    ),
    "darwin_sdk_dir": attr.label(
        doc = "SDK root for Darwin targets, including headers and frameworks.",
        allow_single_file = True,
    ),
}

def _zig_libc_impl(ctx):
    config = ctx.actions.declare_file(ctx.label.name + ".txt")
    headers = {
        "include_dir": ctx.file.include_dir,
        "sys_include_dir": ctx.file.sys_include_dir or ctx.file.include_dir,
        "darwin_sdk_dir": ctx.file.darwin_sdk_dir,
    }
    libraries = {
        "crt_dir": ctx.file.crt_dir,
        # Zig 0.17 accepts the older spelling as an alias for cc_dir.
        "gcc_dir": ctx.file.cc_dir,
        "msvc_lib_dir": ctx.file.msvc_lib_dir,
        "kernel32_lib_dir": ctx.file.kernel32_lib_dir,
    }

    # Zig requires every key, including empty platform-specific fields.
    content = ctx.actions.args()
    content.set_param_file_format("multiline")
    for key, directory in (headers | libraries).items():
        if directory:
            content.add_all([directory], format_each = key + "=%s", expand_directories = False)
        else:
            content.add(key + "=")
    ctx.actions.write(config, content)

    compile_inputs = depset([config] + [d for d in headers.values() if d])
    return [
        DefaultInfo(files = depset([config])),
        ZigLibcInfo(
            config = config,
            compile_inputs = compile_inputs,
            link_inputs = depset([d for d in libraries.values() if d], transitive = [compile_inputs]),
        ),
    ]

zig_libc = rule(
    implementation = _zig_libc_impl,
    doc = DOC,
    attrs = ATTRS,
)

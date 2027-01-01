"""Implementations of the zig_libc and zig_path_libc rules."""

load("//zig/private/common:absolute_path.bzl", "validate_absolute_path")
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

PATH_DOC = """\
Defines a libc installation from absolute paths for `zig_target_toolchain`.

Use this rule for directories provided by the execution environment, for
example in the Nix store or a pinned build image. Every execution machine
using the installation must provide the same files at these paths.
Bazel tracks the generated configuration file and cannot track changes
inside the directories.

```bzl
load("@rules_zig//zig:toolchain.bzl", "zig_path_libc")

zig_path_libc(
    name = "system_glibc",
    include_dir_path = "/usr/include",
    sys_include_dir_path = "/usr/include/x86_64-linux-gnu",
    crt_dir_path = "/usr/lib/x86_64-linux-gnu",
    cc_dir_path = "/usr/lib/gcc/x86_64-linux-gnu/14",
)
```
"""

_HEADER_DIRS = {
    "include_dir": "Directory containing stdlib.h.",
    "sys_include_dir": "System-specific headers. Defaults to the main include directory.",
    "darwin_sdk_dir": "SDK root for Darwin targets, including headers and frameworks.",
}

_LIBRARY_DIRS = {
    "crt_dir": "Directory containing startup objects such as crt1.o.",
    "cc_dir": "Directory containing crtbegin.o and crtend.o. Required on Linux, Haiku and SerenityOS.",
    "msvc_lib_dir": "Directory containing vcruntime.lib on Windows with MSVC.",
    "kernel32_lib_dir": "Directory containing kernel32.lib on Windows with MSVC.",
}

_DIRS = _HEADER_DIRS | _LIBRARY_DIRS
_REQUIRED = ["include_dir", "crt_dir"]

ATTRS = {
    name: attr.label(
        doc = doc,
        allow_single_file = True,
        mandatory = name in _REQUIRED,
    )
    for name, doc in _DIRS.items()
}

PATH_ATTRS = {
    name + "_path": attr.string(
        doc = doc,
        mandatory = name in _REQUIRED,
    )
    for name, doc in _DIRS.items()
}

def _libc(ctx, directories, *, headers = [], libraries = []):
    config = ctx.actions.declare_file(ctx.label.name + ".txt")
    directories["sys_include_dir"] = directories["sys_include_dir"] or directories["include_dir"]

    # Zig requires every key, including empty platform-specific fields.
    content = ctx.actions.args()
    content.set_param_file_format("multiline")
    for name, directory in directories.items():
        # Zig 0.17 accepts the older spelling as an alias for cc_dir.
        key = "gcc_dir" if name == "cc_dir" else name
        if directory:
            content.add_all([directory], format_each = key + "=%s", expand_directories = False)
        else:
            content.add(key + "=")
    ctx.actions.write(config, content)

    compile_inputs = depset([config] + headers)
    return [
        DefaultInfo(files = depset([config])),
        ZigLibcInfo(
            config = config,
            compile_inputs = compile_inputs,
            link_inputs = depset(libraries, transitive = [compile_inputs]),
        ),
    ]

def _zig_libc_impl(ctx):
    directories = {name: getattr(ctx.file, name) for name in _DIRS}
    return _libc(
        ctx,
        directories,
        headers = [directories[name] for name in _HEADER_DIRS if directories[name]],
        libraries = [directories[name] for name in _LIBRARY_DIRS if directories[name]],
    )

def _zig_path_libc_impl(ctx):
    directories = {}
    for name in _DIRS:
        attr_name = name + "_path"
        path = getattr(ctx.attr, attr_name)
        if path or name in _REQUIRED:
            validate_absolute_path(attr_name = attr_name, path = path)
        directories[name] = path
    return _libc(ctx, directories)

zig_libc = rule(
    implementation = _zig_libc_impl,
    doc = DOC,
    attrs = ATTRS,
)

zig_path_libc = rule(
    implementation = _zig_path_libc_impl,
    doc = PATH_DOC,
    attrs = PATH_ATTRS,
)

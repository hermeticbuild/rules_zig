"""Implementation of the zig_library rule."""

load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load(
    "//zig/private/common:bazel_builtin.bzl",
    "bazel_builtin_module",
    BAZEL_BUILTIN_ATTRS = "ATTRS",
)
load("//zig/private/common:data.bzl", "zig_collect_data", "zig_create_runfiles")
load("//zig/private/common:escape_label.bzl", "escape_label")
load("//zig/private/common:filetypes.bzl", "ZIG_SOURCE_EXTENSIONS")
load(
    "//zig/private/providers:zig_module_info.bzl",
    "ZigModuleInfo",
    "zig_module_info",
)

DOC = """\
Defines a Zig library.

A Zig library is a collection of Zig sources with a main source file
that defines the module's entry point.

This rule does not perform compilation by itself.
Instead, modules are compiled at the use-site.
Zig performs whole program compilation.

**EXAMPLE**

```bzl
load("@rules_zig//zig:defs.bzl", "zig_library")

zig_library(
    name = "my-module",
    main = "main.zig",
    srcs = [
        "utils.zig",  # to support `@import("utils.zig")`.
    ],
    deps = [
        ":other-module",  # to support `@import("other-module")`.
    ],
)
```
"""

ATTRS = {
    "main": attr.label(
        allow_single_file = ZIG_SOURCE_EXTENSIONS,
        doc = "The main source file.",
        mandatory = True,
    ),
    "import_name": attr.string(
        doc = "The import name of the module.",
        mandatory = False,
    ),
    "srcs": attr.label_list(
        allow_files = ZIG_SOURCE_EXTENSIONS,
        doc = "Other Zig source files required when building the module, e.g. files imported using `@import`.",
        mandatory = False,
    ),
    "extra_srcs": attr.label_list(
        allow_files = True,
        doc = "Other files required when building the module, e.g. files embedded using `@embedFile`.",
        mandatory = False,
    ),
    "deps": attr.label_list(
        doc = "Other modules required when building the module.",
        mandatory = False,
        providers = [[ZigModuleInfo], [CcInfo]],
    ),
    "import_names": attr.label_keyed_string_dict(
        doc = """\
Override the import name under which a dependency is imported.

Maps a dependency in `deps` to the name used to `@import` it from this target's
sources. By default a Zig module dependency is imported under its own
`import_name` or its target name.
""",
        mandatory = False,
        providers = [[ZigModuleInfo]],
    ),
    "data": attr.label_list(
        allow_files = True,
        doc = "Files required by the module during runtime.",
        mandatory = False,
    ),
    "zigopts": attr.string_list(
        doc = """Additional list of flags passed to the zig compiler for this module.

This is an advanced feature that can conflict with attributes, build settings, and other flags defined by the toolchain itself.
Use this at your own risk of hitting undefined behaviors.
""",
        mandatory = False,
    ),
} | BAZEL_BUILTIN_ATTRS

def _zig_library_impl(ctx):
    transitive_data = []
    transitive_runfiles = []

    zig_collect_data(
        data = ctx.attr.data,
        deps = ctx.attr.deps,
        transitive_data = transitive_data,
        transitive_runfiles = transitive_runfiles,
    )

    default = DefaultInfo(
        runfiles = zig_create_runfiles(
            ctx_runfiles = ctx.runfiles,
            direct_data = [],
            transitive_data = transitive_data,
            transitive_runfiles = transitive_runfiles,
        ),
    )

    zdeps = []
    cdeps = []
    dep_canonical_names = {}
    for dep in ctx.attr.deps:
        if ZigModuleInfo in dep:
            zdeps.append(dep[ZigModuleInfo])
            dep_canonical_names[dep[ZigModuleInfo].canonical_name] = None
        elif CcInfo in dep:
            cdeps.append(dep[CcInfo])

    import_names = {}
    for dep, override in ctx.attr.import_names.items():
        canonical_name = dep[ZigModuleInfo].canonical_name
        if canonical_name not in dep_canonical_names:
            fail("import_names: '{}' must also be listed in deps.".format(dep.label))
        import_names[canonical_name] = override

    import_name = ctx.attr.import_name or ctx.label.name
    module = zig_module_info(
        name = import_name,
        # Zig doesn't allow having a different module name and import name for std
        # This is to ensure that all modules depend on the same std.
        # It is only helpful when compiling Zig itself with rules_zig
        canonical_name = "std" if import_name == "std" else escape_label(label = ctx.label),
        main = ctx.file.main,
        srcs = ctx.files.srcs,
        extra_srcs = ctx.files.extra_srcs,
        deps = zdeps + [bazel_builtin_module(ctx)],
        cdeps = cdeps,
        zigopts = ctx.attr.zigopts,
        import_names = import_names,
    )

    return [default, module]

zig_library = rule(
    _zig_library_impl,
    attrs = ATTRS,
    doc = DOC,
)

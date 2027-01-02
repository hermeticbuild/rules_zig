"""Common implementation of the zig_binary|library|test rules."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@build_bazel_rules_android//:cc_common_link.bzl", "cc_common_link")
load("@rules_cc//cc:find_cc_toolchain.bzl", "use_cc_toolchain")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_helper.bzl", "cc_helper")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("//zig/private:cc_helper.bzl", "find_cc_toolchain", "need_translate_c")
load(
    "//zig/private/common:bazel_builtin.bzl",
    "bazel_builtin_module",
    BAZEL_BUILTIN_ATTRS = "ATTRS",
)
load("//zig/private/common:cc_codegen.bzl", "zig_cc_codegen", "zig_cc_codegen_validate")
load("//zig/private/common:cdeps.bzl", "zig_cdeps_libc_flags", "zig_cdeps_libcxx_flags", "zig_cdeps_linker_inputs")
load("//zig/private/common:csrcs.bzl", "zig_csrcs")
load("//zig/private/common:data.bzl", "zig_collect_data", "zig_create_runfiles")
load("//zig/private/common:escape_label.bzl", "escape_label")
load(
    "//zig/private/common:exec_groups.bzl",
    "ZIG_EXEC_GROUPS",
    "ZIG_TOOLCHAIN_TYPE",
    "translate_c_exec_group_toolchain",
    "zig_exec_group_action_kwargs",
    "zig_exec_group_toolchain",
    "zig_path_mapping_requirements",
)
load(
    "//zig/private/common:filetypes.bzl",
    "ZIG_C_SOURCE_EXTENSIONS",
    "ZIG_SOURCE_EXTENSIONS",
)
load("//zig/private/common:linker_script.bzl", "zig_linker_script")
load("//zig/private/common:location_expansion.bzl", "location_expansion")
load("//zig/private/common:semver.bzl", "semver")
load("//zig/private/common:thin_lto.bzl", "zig_thin_lto_prelink", "zig_thin_lto_validate")
load("//zig/private/common:translate_c.bzl", "zig_translate_c")
load("//zig/private/common:zig_cache.bzl", "zig_cache_output")
load("//zig/private/common:zig_lib_dir.bzl", "zig_lib_dir")
load(
    "//zig/private/providers:zig_module_info.bzl",
    "ZigModuleInfo",
    "zig_module_info",
    "zig_module_specifications",
    "zig_module_supports_path_mapping",
)
load(
    "//zig/private/providers:zig_settings_info.bzl",
    "ZigSettingsInfo",
    "zig_settings",
)
load("//zig/private/providers:zig_target_info.bzl", "zig_target_platform")
load(
    "//zig/private/providers:zig_toolchain_info.bzl",
    "zig_toolchain_executable",
    "zig_toolchain_lib_dir",
)

ATTRS = {
    "_compiler_rt_src": attr.label(
        default = Label("//zig/private:compiler_rt_root.zig"),
        allow_single_file = True,
    ),
    "_worker": attr.label(
        default = "//zig/private/worker:tool",
        cfg = config.exec("zig"),
    ),
    "main": attr.label(
        allow_single_file = ZIG_SOURCE_EXTENSIONS,
        doc = """\
The main source file.

If not set, deps must contain exactly one Zig module dependency which will be used as the root module.
Note that in that case, 'srcs', 'extra_srcs' and 'csrcs' must also be empty as they are taken from the root module instead.
""",
        mandatory = False,
    ),
    "srcs": attr.label_list(
        allow_files = ZIG_SOURCE_EXTENSIONS,
        doc = "Other Zig source files required to build the target, e.g. files imported using `@import`.",
        mandatory = False,
    ),
    "extra_srcs": attr.label_list(
        allow_files = True,
        doc = "Other files required to build the target, e.g. files embedded using `@embedFile`.",
        mandatory = False,
    ),
    "extra_docs": attr.label_list(
        allow_files = True,
        doc = "Other files required to generate documentation, e.g. guides referenced using `//!zig-autodoc-guide:`.",
        mandatory = False,
    ),
    "csrcs": attr.label_list(
        allow_files = ZIG_C_SOURCE_EXTENSIONS,
        doc = "C source files required to build the target.",
        mandatory = False,
    ),
    "copts": attr.string_list(
        doc = "C compiler flags required to build the C sources of the target. Subject to location expansion.",
        mandatory = False,
    ),
    "deps": attr.label_list(
        doc = "The list of other modules or C/C++ libraries that the library target depends upon.",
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
    "compiler_runtime": attr.string(
        doc = """\
Whether to include Zig compiler runtime symbols in the generated output.
The default behavior is to include them in executables and shared libraries.
""",
        mandatory = False,
        values = ["exclude", "include", "default"],
        default = "default",
    ),
    "linker_script": attr.label(
        doc = """\
Custom linker script for the target.

Note, as of Zig version 0.15.1 linker-scripts require the LLVM/LLD backend to be
enabled, see https://github.com/ziglang/zig/issues/25069. Set
`zigopts=["-fllvm", "-flld"]` to that end.
""",
        allow_single_file = True,
        mandatory = False,
    ),
    "strip_debug_symbols": attr.bool(
        doc = "Whether to force passing '-fstrip' to the zig compiler to remove debug symbols. Bazel's `--strip` flag is also supported globally.",
        mandatory = False,
        default = False,
    ),
    "data": attr.label_list(
        allow_files = True,
        doc = "Files required by the target during runtime.",
        mandatory = False,
    ),
    "zigopts": attr.string_list(
        doc = """Additional list of flags passed to the zig compiler. Subject to location expansion.

This is an advanced feature that can conflict with attributes, build settings, and other flags defined by the toolchain itself.
Use this at your own risk of hitting undefined behaviors.
""",
        mandatory = False,
    ),
    "linkopts": attr.string_list(
        doc = "Additional list of flags passed to the linker. Subject to location expansion.",
        mandatory = False,
    ),
    "_settings": attr.label(
        default = "//zig/settings",
        doc = "Zig build settings.",
        providers = [ZigSettingsInfo],
    ),
} | BAZEL_BUILTIN_ATTRS

COMMON_EMIT_ATTRS = {
    "emit_asm": attr.bool(
        doc = "Emit the assembly in the `asm` output group.",
        mandatory = False,
        default = False,
    ),
    "emit_llvm_ir": attr.bool(
        doc = "Emit the LLVM IR in the `llvm_ir` output group. With ThinLTO, this is raw Zig IR before Clang optimization.",
        mandatory = False,
        default = False,
    ),
    "emit_llvm_bc": attr.bool(
        doc = "Emit the LLVM bytecode in the `llvm_bc` output group. With ThinLTO, this is raw Zig bitcode before Clang optimization.",
        mandatory = False,
        default = False,
    ),
}

STATIC_LIBRARY_ATTRS = {
    "emit_bin": attr.bool(
        doc = "Emit the binary.",
        mandatory = False,
        default = True,
    ),
} | COMMON_EMIT_ATTRS

SHARED_LIBRARY_ATTRS = {
    "shared_lib_name": attr.string(
        doc = "",
        mandatory = False,
    ),
} | COMMON_EMIT_ATTRS

BINARY_ATTRS = {
    "env": attr.string_dict(
        doc = """\
Additional environment variables to set when executed by `bazel run`.
Subject to location expansion.
NOTE: The environment variables are not set when you run the target outside of Bazel (for example, by manually executing the binary in bazel-bin/).
        """,
        mandatory = False,
    ),
} | COMMON_EMIT_ATTRS

TEST_ATTRS = {
    "env": attr.string_dict(
        doc = """\
Additional environment variables to set when executed by `bazel run` or `bazel test`.
Subject to location expansion.
        """,
        mandatory = False,
    ),
    "env_inherit": attr.string_list(
        doc = """\
Environment variables to inherit from external environment when executed by `bazel test`.
        """,
        mandatory = False,
    ),
    "test_runner": attr.label(
        allow_single_file = ZIG_SOURCE_EXTENSIONS,
        doc = "Optional Zig file to specify a custom test runner",
        mandatory = False,
    ),
} | COMMON_EMIT_ATTRS

TOOLCHAINS = [
    "//zig/target:toolchain_type",
] + use_cc_toolchain(mandatory = False)

EXEC_GROUPS = ZIG_EXEC_GROUPS | {
    # Apply Zig SDK constraints to Clang without making Zig placement depend on C++.
    "zig_cpp_compile": exec_group(
        toolchains = [ZIG_TOOLCHAIN_TYPE] + use_cc_toolchain(mandatory = False),
    ),
    # cc_common.link uses this group when it is declared. Require the Zig SDK
    # so its execution constraints also apply to the final C/C++ link.
    "cpp_link": exec_group(
        toolchains = [ZIG_TOOLCHAIN_TYPE] + use_cc_toolchain(mandatory = False),
    ),
}

FRAGMENTS = ["cpp"]

def _lib_prefix(os):
    return "" if os == "windows" else "lib"

def _static_lib_extension(os):
    return ".lib" if os == "windows" else ".a"

def _shared_lib_extension(os):
    return {
        "windows": ".dll",
        "darwin": ".dylib",
        "macos": ".dylib",
    }.get(os, ".so")

def _executable_extension(os):
    return ".exe" if os == "windows" else ""

def _object_extension(os):
    return ".obj" if os == "windows" else ".o"

def _is_fully_static_link(feature_configuration, linkopts, global_linkopts, linker_inputs):
    if cc_common.is_enabled(feature_configuration = feature_configuration, feature_name = "fully_static_link"):
        return True

    static_flags = ("-static", "-static-pie")
    if any([flag in linkopts or flag in global_linkopts for flag in static_flags]):
        return True

    # cc_common.link also forwards flags from native dependencies. Check them
    # once at the final link, where we have to choose the archive group.
    for linker_input in linker_inputs.to_list():
        for flag in linker_input.user_link_flags:
            if flag in static_flags:
                return True
    return False

def _references_auto_c(root_module):
    """Whether any module imports the automatic `c` module; if none does, skip generating it."""
    contexts = [root_module.module_context] + root_module.transitive_module_contexts.to_list()
    for context in contexts:
        for mapping in context.dependency_mappings:
            if mapping.name == "c" and mapping.canonical_name == "c":
                return True
    return False

def _common_zig_args(*, zigtoolchaininfo, settings, zigtargetinfo, args):
    zig_lib_dir(
        zigtoolchaininfo = zigtoolchaininfo,
        args = args,
    )
    zig_cache_output(
        zigtoolchaininfo = zigtoolchaininfo,
        args = args,
    )
    zig_settings(
        settings = settings,
        args = args,
    )
    zig_target_platform(
        target = zigtargetinfo,
        args = args,
    )

def _compile(ctx, *, compilation_name, zigtoolchaininfo, command, compiler_args, supports_path_mapping, incremental = False, worker = None, **kwargs):
    """Register a compilation through the selected execution adapter."""
    executable = zig_toolchain_executable(zigtoolchaininfo)
    startup = ctx.actions.args()

    if worker != None:
        compiler_args.use_param_file("@%s", use_always = True)
        compiler_args.set_param_file_format("multiline")
        startup.add(executable, format = "--zig=%s")
        zig_lib_dir(
            zigtoolchaininfo = zigtoolchaininfo,
            args = startup,
        )

        kwargs["tools"] = [executable, zig_toolchain_lib_dir(zigtoolchaininfo)]
        executable = worker

        # The adapter also supports one-shot execution. Let the selected
        # execution platform determine whether the action may run remotely.
        kwargs["execution_requirements"] = kwargs["execution_requirements"] | {
            "supports-workers": "1",
            "requires-worker-protocol": "json",
        }
        if incremental:
            # The final delimiter separates the Zig arguments from worker metadata.
            compiler_args.add("--")
            compiler_args.add(compilation_name, format = "name=%s")
            compiler_args.add_all(kwargs["inputs"], format_each = "input=%s")

            # One output anchors the whole incremental invocation, including auxiliary outputs.
            startup.add(kwargs["outputs"][0], format = "--compilation-output=%s")
            startup.add("--incremental")
            kwargs["mnemonic"] = "ZigIncrementalCompile"
            kwargs["execution_requirements"]["no-remote-cache"] = "1"
        else:
            kwargs["mnemonic"] = "ZigWorkerCompile"
    elif supports_path_mapping:
        kwargs["execution_requirements"] = kwargs["execution_requirements"] | zig_path_mapping_requirements(ctx)
    ctx.actions.run(
        executable = executable,
        arguments = [command, startup, compiler_args],
        **kwargs
    )

def zig_build_impl(ctx, *, kind):
    """Common implementation for Zig build rules.

    Args:
      ctx: Bazel rule context object.
      kind: String; The kind of the rule, one of `zig_binary`, `zig_static_library`, `zig_shared_library`, `zig_test`.

    Returns:
      List of providers.
    """
    root_module_is_only_dep = len(ctx.attr.deps) == 1 and ZigModuleInfo in ctx.attr.deps[0] and ctx.attr.main == None
    if root_module_is_only_dep:
        if len(ctx.attr.srcs) > 0:
            fail("'srcs' cannot be set without a 'main'. They are taken from the root module defined by the single zig dependency.")
        if len(ctx.attr.extra_srcs) > 0:
            fail("'extra_srcs' cannot be set without a 'main'. They are taken from the root module defined by the single zig dependency.")
        if len(ctx.attr.csrcs) > 0:
            fail("'csrcs' cannot be set without a 'main'. They are taken from the root module defined by the single zig dependency.")
    if kind == "zig_static_library":
        if not (ctx.attr.emit_bin or ctx.attr.emit_asm or ctx.attr.emit_llvm_ir or ctx.attr.emit_llvm_bc):
            fail("At least one emitted output must be enabled.")

    # Resolve toolchains and select the execution and link modes.
    zigtoolchaininfo = zig_exec_group_toolchain(ctx)
    zigtargetinfo = ctx.toolchains["//zig/target:toolchain_type"].zigtargetinfo
    translate_c_toolchain = translate_c_exec_group_toolchain(ctx)
    translatectoolchaininfo = translate_c_toolchain.translatectoolchaininfo if translate_c_toolchain else None

    settings = ctx.attr._settings[ZigSettingsInfo]
    cc_codegen = settings.use_cc_toolchain_codegen
    cc_toolchain, feature_configuration = find_cc_toolchain(
        ctx,
        mandatory = cc_codegen or (settings.use_cc_common_link and kind != "zig_static_library"),
        exec_group = "cpp_link",
    )
    thin_lto = cc_toolchain != None and cc_common.is_enabled(
        feature_configuration = feature_configuration,
        feature_name = "thin_lto",
    )
    use_cc_common_link = (settings.use_cc_common_link or thin_lto or cc_codegen) and kind != "zig_static_library"
    build_object = use_cc_common_link or thin_lto or cc_codegen
    emit_raw_ir = thin_lto or cc_codegen

    incremental = settings.incremental
    codegen_toolchain, codegen_features = None, None
    if cc_codegen:
        codegen_toolchain, codegen_features = find_cc_toolchain(
            ctx,
            mandatory = True,
            exec_group = "zig_cpp_compile",
            disabled_features = ["thin_lto"],
        )
        if settings.use_worker and not incremental:
            fail("C/C++ toolchain code generation does not support non-incremental worker compilation.")

        # Zig writes raw bitcode and raw LLVM IR outside its cache. The worker
        # tracks one such file, so targets that want both compile in one shot.
        if ctx.attr.emit_llvm_ir:
            incremental = False

    if incremental and thin_lto:
        fail("ThinLTO is incompatible with incremental Zig compilation.")
    if settings.use_zig_new_linker and thin_lto:
        fail("ThinLTO is incompatible with Zig's new linker.")

    worker = None
    if incremental or settings.use_worker:
        mode = "Incremental compilation" if incremental else "Zig worker compilation"
        if zigtoolchaininfo.mode != "file" or zigtoolchaininfo.zig_exe.file.basename.endswith(".exe"):
            fail("{} requires a hermetic Zig toolchain with a POSIX worker adapter.".format(mode))
        version = zigtoolchaininfo.zig_version
        if not version.startswith("0.17.") or not semver.gte(version, "0.17.0"):
            fail("{} requires Zig 0.17.x (at least 0.17.0).".format(mode))
        worker = ctx.attr._worker[DefaultInfo].files_to_run
        if not worker.executable:
            fail("{} requires the worker tool dependency.".format(mode))

    if incremental:
        # Zig's own backends limit the targets. Bitcode does not involve them.
        if not cc_codegen and (zigtargetinfo.triple.arch != "x86_64" or zigtargetinfo.triple.os != "linux"):
            fail("Incremental compilation currently supports x86_64-linux targets only.")
        if ctx.attr.csrcs or ctx.attr.copts or ctx.file.linker_script:
            fail("Incremental compilation requires no C sources/compiler options or linker scripts.")

    if settings.use_zig_new_linker:
        version = zigtoolchaininfo.zig_version
        if not version.startswith("0.17.") or not semver.gte(version, "0.17.0"):
            fail("Zig's new linker requires Zig 0.17.x (at least 0.17.0).")
        if zigtargetinfo.triple.arch != "x86_64" or zigtargetinfo.triple.os != "linux":
            fail("Zig's new linker currently supports x86_64-linux targets only.")

    generate_dsym_file = False
    if use_cc_common_link:
        generate_dsym_file = cc_common.is_enabled(
            feature_configuration = feature_configuration,
            feature_name = "generate_dsym_file",
        )

    providers = []
    exported_library_to_link = None
    direct_data = []
    transitive_data = []
    transitive_runfiles = []

    output_groups = {}

    direct_inputs = []
    transitive_inputs = []

    zig_collect_data(
        data = ctx.attr.data,
        deps = ctx.attr.deps,
        transitive_data = transitive_data,
        transitive_runfiles = transitive_runfiles,
    )

    location_targets = ctx.attr.data

    # Declare the final artifacts and the outputs produced by Zig.
    bin_output_is_executable = False
    bin_output_name = None
    bin_output = None
    solib_parents = []

    if kind == "zig_binary" or kind == "zig_test":
        bin_output_name = ctx.label.name + _executable_extension(zigtargetinfo.triple.os)
        bin_output = ctx.actions.declare_file(bin_output_name)
        bin_output_is_executable = True

        # Calculate the RPATH components to discover the solib tree.
        # See https://github.com/bazelbuild/bazel/blob/7.0.0/src/main/java/com/google/devtools/build/lib/rules/cpp/LibrariesToLinkCollector.java#L177
        # TODO: Implement case 8b.
        solib_parents = [
            "/".join([".." for _ in ctx.label.package.split("/")]),
            paths.join(bin_output.basename + ".runfiles", ctx.workspace_name),
        ]
    elif kind == "zig_static_library":
        if ctx.attr.emit_bin:
            bin_output_name = _lib_prefix(zigtargetinfo.triple.os) + ctx.label.name + _static_lib_extension(zigtargetinfo.triple.os)
            bin_output = ctx.actions.declare_file(bin_output_name)
    elif kind == "zig_shared_library":
        if (ctx.attr.shared_lib_name):
            bin_output_name = ctx.attr.shared_lib_name
            bin_output = ctx.actions.declare_file(bin_output_name)
        else:
            bin_output_name = _lib_prefix(zigtargetinfo.triple.os) + ctx.label.name + _shared_lib_extension(zigtargetinfo.triple.os)
            bin_output = ctx.actions.declare_file(bin_output_name)
        solib_parents = [""]
    else:
        fail("Unknown rule kind '{}'.".format(kind))

    cc_link_kwargs = {}
    if generate_dsym_file:
        dsym_file = ctx.actions.declare_directory(ctx.label.name + ".dSYM", sibling = bin_output)
        cc_link_kwargs = {
            "additional_outputs": [dsym_file],
            "variables_extension": {"dsym_path": dsym_file.path},
        }
        output_groups["dsyms"] = depset([dsym_file])

    if thin_lto and use_cc_common_link:
        cc_link_kwargs["test_only_target"] = kind == "zig_test" or cc_helper.is_test_target(ctx)

    # Only zig_static_library can omit its primary output through emit_bin.
    outputs = [bin_output] if bin_output else []

    compile_bin_output = bin_output
    if emit_raw_ir and (bin_output or ctx.attr.emit_llvm_bc):
        compile_bin_output = ctx.actions.declare_file(ctx.label.name + ".raw.bc")
    elif use_cc_common_link:
        # Zig produces the object; the separate C/C++ link produces bin_output.
        compile_bin_output = ctx.actions.declare_file(ctx.label.name + _object_extension(zigtargetinfo.triple.os))

    primary_emission = None
    if compile_bin_output:
        primary_emission = struct(
            kind = "bin",
            file = compile_bin_output,
            flag = "--verbose-llvm-bc=%s" if emit_raw_ir else "-femit-bin=%s",
        )

    auxiliary_emissions = []
    if ctx.attr.emit_asm:
        auxiliary_emissions.append(struct(
            kind = "asm",
            file = ctx.actions.declare_file(ctx.label.name + ".s"),
            flag = "-femit-asm=%s",
        ))
    if ctx.attr.emit_llvm_ir:
        auxiliary_emissions.append(struct(
            kind = "llvm_ir",
            file = ctx.actions.declare_file(ctx.label.name + ".ll"),
            flag = "--verbose-llvm-ir=%s" if emit_raw_ir else "-femit-llvm-ir=%s",
        ))

    if ctx.attr.emit_llvm_bc:
        if emit_raw_ir:
            output_groups["llvm_bc"] = depset([compile_bin_output])
        else:
            auxiliary_emissions.append(struct(
                kind = "llvm_bc",
                file = ctx.actions.declare_file(ctx.label.name + ".bc"),
                flag = "-femit-llvm-bc=%s",
            ))

    for emission in auxiliary_emissions:
        output_groups[emission.kind] = depset([emission.file])

    emissions = ([primary_emission] if primary_emission else []) + auxiliary_emissions
    compile_outputs = [emission.file for emission in emissions]

    # Resolve the root module and its dependencies.
    zigopts = location_expansion(
        ctx = ctx,
        targets = location_targets,
        outputs = outputs,
        attribute_name = "zigopts",
        strings = ctx.attr.zigopts,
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
    for dep, import_name in ctx.attr.import_names.items():
        canonical_name = dep[ZigModuleInfo].canonical_name
        if canonical_name not in dep_canonical_names:
            fail("import_names: '{}' must also be listed in deps.".format(dep.label))
        import_names[canonical_name] = import_name

    if root_module_is_only_dep:
        if ctx.attr.import_names:
            fail("import_names has no effect when a single dependency is used as the root module; set `main` to define a module.")
        root_module = ctx.attr.deps[0][ZigModuleInfo]
    else:
        root_module = zig_module_info(
            name = ctx.attr.name,
            canonical_name = escape_label(label = ctx.label),
            main = ctx.file.main,
            srcs = ctx.files.srcs,
            extra_srcs = ctx.files.extra_srcs,
            deps = zdeps + [bazel_builtin_module(ctx)],
            cdeps = cdeps,
            zigopts = zigopts,
            import_names = import_names,
        )

    if cc_codegen:
        zig_cc_codegen_validate(
            ctx,
            zigtoolchaininfo = zigtoolchaininfo,
            settings = settings,
            root_module = root_module,
        )

    if thin_lto:
        if not bin_output:
            fail("ThinLTO requires emit_bin=True for a Zig static library.")
        zig_thin_lto_validate(
            ctx,
            zigtoolchaininfo = zigtoolchaininfo,
            settings = settings,
            root_module = root_module,
        )

    # Assemble and register the primary Zig compilation.
    if build_object:
        command, output_kind, mnemonic = {
            "zig_binary": ("build-obj", "object", "ZigBuildObj"),
            "zig_test": ("test-obj", "object", "ZigBuildTest"),
            "zig_static_library": ("build-obj", "object", "ZigBuildObj"),
            "zig_shared_library": ("build-obj", "object", "ZigBuildObj"),
        }[kind]
    else:
        command, output_kind, mnemonic = {
            "zig_binary": ("build-exe", "executable", "ZigBuildExe"),
            "zig_test": ("test", "executable", "ZigBuildTest"),
            "zig_static_library": ("build-lib", "static_library", "ZigBuildStaticLib"),
            "zig_shared_library": ("build-lib", "shared_library", "ZigBuildSharedLib"),
        }[kind]

    args = ctx.actions.args()
    args.use_param_file("@%s")

    _common_zig_args(
        zigtoolchaininfo = zigtoolchaininfo,
        settings = settings,
        zigtargetinfo = zigtargetinfo,
        args = args,
    )

    if settings.use_zig_new_linker:
        if output_kind == "executable":
            args.add("-fnew-linker")
        elif output_kind == "shared_library" and incremental:
            # Zig 0.17 defaults to the new ELF linker in incremental Debug builds.
            # Shared libraries linked with it can crash on load.
            args.add_all(["-fllvm", "-flld"])

    if emit_raw_ir:
        # Zig 0.17 emits raw bitcode as a diagnostic dump. Disable its regular
        # object output and leave LLVM optimization to the C/C++ toolchain.
        mnemonic = "ZigEmitBitcode"
        args.add_all([
            "-fllvm",
            "-fno-libllvm",
            "-fno-lld",
            "-fno-emit-bin",
        ])

    if command in ("test", "test-obj"):
        args.add("--test-no-exec")
    if output_kind == "shared_library":
        args.add("-dynamic")

    if use_cc_common_link:
        # Compile for the C runtime that supplies process startup.
        args.add("-lc")

    # The C/C++ link gets compiler-rt from a separate object when enabled.
    if build_object or ctx.attr.compiler_runtime == "exclude":
        args.add("-fno-compiler-rt")
    elif ctx.attr.compiler_runtime == "include":
        args.add("-fcompiler-rt")

    if ctx.attr.strip_debug_symbols:
        if generate_dsym_file:
            fail("'strip_debug_symbols' cannot be enabled when generating a dSYM")
        if not settings.strip:
            args.add("-fstrip")

    if kind == "zig_test" and ctx.attr.test_runner:
        args.add("--test-runner", ctx.file.test_runner)
        direct_inputs.append(ctx.file.test_runner)

    copts = location_expansion(
        ctx = ctx,
        targets = location_targets,
        outputs = outputs,
        attribute_name = "copts",
        strings = ctx.attr.copts,
    )

    zig_csrcs(
        copts = copts,
        csrcs = ctx.files.csrcs,
        inputs = direct_inputs,
        args = args,
    )

    zig_linker_script(
        linker_script = ctx.file.linker_script,
        inputs = direct_inputs,
        args = args,
    )

    c_module = None
    if need_translate_c(root_module.cc_info) and _references_auto_c(root_module):
        translate_c_args = None

        if not translatectoolchaininfo:
            translate_c_args = ctx.actions.args()
            translate_c_args.use_param_file("@%s")

            _common_zig_args(
                zigtoolchaininfo = zigtoolchaininfo,
                settings = settings,
                zigtargetinfo = zigtargetinfo,
                args = translate_c_args,
            )

        c_module = zig_translate_c(
            ctx = ctx,
            name = "c",
            canonical_name = "c",
            zigtoolchaininfo = zigtoolchaininfo,
            global_args = translate_c_args,
            settings_args = settings.args,
            cc_infos = [root_module.cc_info],
            translatectoolchaininfo = translatectoolchaininfo,
        )
        transitive_inputs.append(c_module.transitive_inputs)

    has_native_inputs = False
    if root_module.cc_info:
        args.add_all(
            root_module.cc_info.linking_context.linker_inputs,
            # The C++ link route already adds -lc, so only forward an explicit libc++ request.
            map_each = zig_cdeps_libcxx_flags if use_cc_common_link else zig_cdeps_libc_flags,
            uniquify = True,
        )

        # Static archives forward native link dependencies to their consumers.
        if not use_cc_common_link and kind != "zig_static_library":
            cdeps_inputs = []

            # Add all cdeps linker inputs to the sandbox and zig args.
            has_native_inputs = zig_cdeps_linker_inputs(
                linking_context = root_module.cc_info.linking_context,
                solib_parents = solib_parents,
                os = zigtargetinfo.triple.os,
                abi = zigtargetinfo.triple.abi,
                prefer_pic = output_kind == "shared_library",
                inputs = cdeps_inputs,
                args = args,
                data = direct_data,
            )

            if incremental and cdeps_inputs:
                # Intentional user-facing warning for the accepted compiler limitation.
                # buildifier: disable=print
                print(
                    "{}: warning: Zig incremental linking may reuse stale native inputs ".format(ctx.label) +
                    "or retain previous link errors. Native input changes do not restart the compiler. " +
                    "Use use_cc_common_link or disable incremental compilation to avoid retained native-link state.",
                )

            transitive_inputs.append(depset(cdeps_inputs))

    if build_object:
        # The C/C++ toolchain can select PIC inputs even for an executable.
        args.add("-fPIC")

    if command == "test-obj" and not emit_raw_ir:
        # Zig 0.16's LLVM StackProtector pass crashes for test-obj when
        # compiler-rt provides __stack_chk_fail as an alias.
        # See: https://codeberg.org/ziglang/zig/issues/31702
        # TODO[CK]: Remove once we bump to 0.17.0.
        args.add("-fno-stack-protector")

    # Direct tools may use Zig's bundled runtime. Native links can also carry
    # opaque flags and runtime search paths that depend on the output layout.
    map_executable = (
        mnemonic == "ZigBuildExe" and
        (settings.strip or ctx.attr.strip_debug_symbols) and
        not auxiliary_emissions and
        not settings.use_zig_new_linker and
        not ctx.attr.linkopts and
        not ctx.file.linker_script and
        not has_native_inputs and
        not root_module.cc_info.compilation_context.headers
    )
    map_common_paths = not any(["bazel-out/" in opt for opt in settings.args])
    map_compile_paths = (
        map_common_paths and
        worker == None and
        (mnemonic == "ZigBuildObj" or map_executable) and
        not ctx.attr.csrcs and
        not ctx.attr.copts and
        zig_module_supports_path_mapping(root_module, ctx.bin_dir) and
        (not c_module or zig_module_supports_path_mapping(c_module, ctx.bin_dir))
    )
    zig_module_specifications(
        root_module = root_module,
        args = args,
        c_module = c_module,
        output = compile_outputs[0] if map_compile_paths else None,
    )

    transitive_inputs.append(root_module.transitive_inputs)
    transitive_inputs.append(depset([zigtoolchaininfo.validation]))
    if zigtoolchaininfo.zig_lib.file != None:
        transitive_inputs.append(depset([zigtoolchaininfo.zig_lib.file]))

    inputs = depset(
        direct = direct_inputs,
        transitive = transitive_inputs,
        order = "preorder",
    )

    zig_build_kwargs = dict(
        execution_requirements = {tag: "" for tag in ctx.attr.tags},
        env = {
            "ZIG_GLOBAL_CACHE_DIR": zigtoolchaininfo.zig_cache,
            "ZIG_LOCAL_CACHE_DIR": zigtoolchaininfo.zig_cache,
        },
    ) | zig_exec_group_action_kwargs()

    linkopts = location_expansion(
        ctx = ctx,
        targets = location_targets,
        outputs = outputs,
        attribute_name = "linkopts",
        strings = ctx.attr.linkopts,
    )

    # Pass linkopts to the final linker. Static archives have no final link.
    # The C/C++ path passes the same linkopts to cc_common.link below.
    if not use_cc_common_link and kind != "zig_static_library":
        args.add_all(linkopts)

    if output_kind == "shared_library":
        # Match the library identity to the output filename, including shared_lib_name.
        if zigtargetinfo.triple.os in ["darwin", "ios", "macos", "tvos", "visionos", "watchos"]:
            # Mach-O ignores SONAME and otherwise embeds the build-output path.
            # Use @rpath so consumers can find the library through their runfiles.
            args.add("-install_name", "@rpath/" + bin_output_name)
        else:
            # Zig defaults SONAME to the main module's name, which can differ from
            # our target-derived filename or an explicit shared_lib_name.
            args.add(bin_output_name, format = "-fsoname=%s")

    # Direct Zig uses these paths. The worker decodes this final block to
    # publish the same outputs from its private compiler cache.
    for emission in auxiliary_emissions:
        args.add(emission.file, format = emission.flag)
    if primary_emission:
        args.add(primary_emission.file, format = primary_emission.flag)
    else:
        args.add("-fno-emit-bin")

    _compile(
        ctx,
        compilation_name = root_module.canonical_name,
        zigtoolchaininfo = zigtoolchaininfo,
        command = command,
        compiler_args = args,
        incremental = incremental,
        worker = worker,
        outputs = compile_outputs,
        inputs = inputs,
        mnemonic = mnemonic,
        supports_path_mapping = map_compile_paths,
        progress_message = "zig {} %{{label}}".format("build-lib -dynamic" if output_kind == "shared_library" else command),
        **zig_build_kwargs
    )

    # Perform any separate C/C++ link and prepare library link metadata.
    compilation_outputs = None
    if build_object and bin_output:
        if thin_lto:
            compilation_outputs = zig_thin_lto_prelink(
                ctx,
                raw = compile_bin_output,
                cc_toolchain = cc_toolchain,
                feature_configuration = feature_configuration,
                mode = settings.mode,
                arch = zigtargetinfo.triple.arch,
            )
        elif cc_codegen:
            object_file = ctx.actions.declare_file(ctx.label.name + _object_extension(zigtargetinfo.triple.os))
            compilation_outputs = zig_cc_codegen(
                ctx,
                raw = compile_bin_output,
                output = object_file,
                cc_toolchain = codegen_toolchain,
                feature_configuration = codegen_features,
                mode = settings.mode,
                arch = zigtargetinfo.triple.arch,
            )
        else:
            # The same PIC object can be used for either C/C++ link mode.
            objects = depset([compile_bin_output])
            compilation_outputs = cc_common.create_compilation_outputs(
                objects = objects,
                pic_objects = objects,
            )

        if ctx.attr.compiler_runtime == "include" or (use_cc_common_link and ctx.attr.compiler_runtime == "default"):
            # Zig 0.17 omits compiler-rt exports from test-obj. Zig 0.16 can
            # crash when LLVM emits stack protection and compiler-rt into the
            # same object. Build the runtime separately with the same SDK and
            # target, including Zig-specific symbols such as __zig_probe_stack.
            # Keep this as a native object even under LTO, matching Zig
            # disabling LTO for its separate compiler-rt builds due to LLD bugs.
            compiler_rt = ctx.actions.declare_file(ctx.label.name + ".compiler_rt" + _object_extension(zigtargetinfo.triple.os))

            runtime_args = ctx.actions.args()
            runtime_args.use_param_file("@%s")

            _common_zig_args(
                zigtoolchaininfo = zigtoolchaininfo,
                settings = settings,
                zigtargetinfo = zigtargetinfo,
                args = runtime_args,
            )

            # -lc sets builtin.link_libc, affecting runtime/panic code and
            # platform-specific exports even with an empty root. Match the
            # current C/C++ link path, which already includes libc.
            runtime_args.add("-lc")

            # Match Zig's target-aware default compiler-rt optimization mode.
            runtime_release_small = settings.mode == "release_small" or (
                settings.mode in ("debug", "release_safe") and
                zigtargetinfo.triple.arch in ("wasm32", "wasm64") and
                zigtargetinfo.triple.os == "freestanding"
            )
            runtime_args.add_all([
                "-fPIC",
                "-fno-lto",
                "-fcompiler-rt",
                "-OReleaseSmall" if runtime_release_small else "-OReleaseFast",
                "-fno-stack-protector",
            ])
            runtime_output = compiler_rt
            if cc_codegen:
                runtime_output = ctx.actions.declare_file(ctx.label.name + ".compiler_rt.raw.bc")
                runtime_args.add_all(["-fllvm", "-fno-libllvm", "-fno-lld", "-fno-emit-bin"])
            runtime_args.add(runtime_output, format = "--verbose-llvm-bc=%s" if cc_codegen else "-femit-bin=%s")
            runtime_args.add(ctx.file._compiler_rt_src)
            runtime_inputs = [ctx.file._compiler_rt_src, zigtoolchaininfo.validation]
            if zigtoolchaininfo.zig_lib.file:
                runtime_inputs.append(zigtoolchaininfo.zig_lib.file)

            _compile(
                ctx,
                compilation_name = None,
                zigtoolchaininfo = zigtoolchaininfo,
                command = "build-obj",
                compiler_args = runtime_args,
                worker = None,
                outputs = [runtime_output],
                inputs = runtime_inputs,
                mnemonic = "ZigCompilerRuntime",
                supports_path_mapping = map_common_paths and not cc_codegen,
                progress_message = "zig build-obj compiler-rt for %{label}",
                **zig_build_kwargs
            )
            if cc_codegen:
                runtime_outputs = zig_cc_codegen(
                    ctx,
                    raw = runtime_output,
                    output = compiler_rt,
                    cc_toolchain = codegen_toolchain,
                    feature_configuration = codegen_features,
                    mode = "release_small" if runtime_release_small else "release_fast",
                    arch = zigtargetinfo.triple.arch,
                    # Zig puts standalone compiler-rt functions and data in separate sections
                    # in every optimization mode so the linker can discard unused helpers.
                    # https://codeberg.org/ziglang/zig/src/tag/0.17.1/src/Compilation.zig#L7446-L7447
                    user_compile_flags = ["-fno-lto", "-ffunction-sections", "-fdata-sections"],
                )
            else:
                runtime_objects = depset([compiler_rt])
                runtime_outputs = cc_common.create_compilation_outputs(
                    objects = runtime_objects,
                    pic_objects = runtime_objects,
                )
            compilation_outputs = cc_common.merge_compilation_outputs(
                compilation_outputs = [
                    compilation_outputs,
                    runtime_outputs,
                ],
            )

    if use_cc_common_link:
        is_shared_library = kind == "zig_shared_library"

        # Match Zig's libcFullLinkFlags for an external GNU/Linux libc. Keep
        # --as-needed local to these libraries and rescan static archives.
        triple = zigtargetinfo.triple
        if triple.os == "linux" and triple.abi and triple.abi.startswith("gnu"):
            fully_static = _is_fully_static_link(
                feature_configuration,
                linkopts,
                ctx.fragments.cpp.linkopts,
                root_module.cc_info.linking_context.linker_inputs,
            )
            linkopts.append("-Wl,--push-state,--as-needed")
            if fully_static:
                linkopts.append("-Wl,--start-group")
            linkopts.extend(["-lm", "-lpthread", "-lc", "-ldl", "-lrt", "-lutil"])
            if fully_static:
                linkopts.append("-Wl,--end-group")
            linkopts.append("-Wl,--pop-state")

        # ThinLTO uses the rules_cc allowlist available with Bazel 9.
        # Ordinary links retain the compatibility wrapper for Bazel 8.
        link = cc_common.link if thin_lto else cc_common_link
        link_outputs = link(
            actions = ctx.actions,
            feature_configuration = feature_configuration,
            cc_toolchain = cc_toolchain,
            name = ctx.label.name,
            output_type = "dynamic_library" if is_shared_library else "executable",
            main_output = bin_output,
            compilation_outputs = compilation_outputs,
            linking_contexts = [root_module.cc_info.linking_context],
            user_link_flags = linkopts,
            **cc_link_kwargs
        )
        if is_shared_library:
            exported_library_to_link = link_outputs.library_to_link

    elif build_object and bin_output:
        # Preserve archive members, including LTO metadata when present.
        _, link_outputs = cc_common.create_linking_context_from_compilation_outputs(
            actions = ctx.actions,
            name = ctx.label.name,
            feature_configuration = feature_configuration,
            cc_toolchain = cc_toolchain,
            compilation_outputs = compilation_outputs,
            disallow_dynamic_library = True,
        )
        exported_library_to_link = link_outputs.library_to_link
        archive = exported_library_to_link.static_library or exported_library_to_link.pic_static_library
        if archive != bin_output:
            ctx.actions.symlink(output = bin_output, target_file = archive)
    elif kind == "zig_static_library":
        if ctx.attr.emit_bin:
            cc_toolchain, feature_configuration = find_cc_toolchain(ctx, mandatory = False)
            if cc_toolchain:
                exported_library_to_link = cc_common.create_library_to_link(
                    actions = ctx.actions,
                    feature_configuration = feature_configuration,
                    cc_toolchain = cc_toolchain,
                    static_library = bin_output,
                )

    elif kind == "zig_shared_library":
        cc_toolchain, feature_configuration = find_cc_toolchain(ctx, mandatory = False)
        if cc_toolchain:
            exported_library_to_link = cc_common.create_library_to_link(
                actions = ctx.actions,
                feature_configuration = feature_configuration,
                cc_toolchain = cc_toolchain,
                dynamic_library = bin_output,
            )

    # Publish the target's outputs, runfiles, and providers.
    if root_module.cc_info:
        transitive_data.append(depset(cc_helper.get_dynamic_libraries_for_runtime(root_module.cc_info.linking_context, True)))

    providers.extend([
        DefaultInfo(
            executable = bin_output if bin_output_is_executable else None,
            files = depset(outputs),
            runfiles = zig_create_runfiles(
                ctx_runfiles = ctx.runfiles,
                direct_data = direct_data,
                transitive_data = transitive_data,
                transitive_runfiles = transitive_runfiles,
            ),
        ),
    ])

    if exported_library_to_link:
        providers.extend([
            cc_common.merge_cc_infos(
                direct_cc_infos = [
                    CcInfo(
                        linking_context = cc_common.create_linking_context(
                            linker_inputs = depset([
                                cc_common.create_linker_input(
                                    owner = ctx.label,
                                    libraries = depset([exported_library_to_link]),
                                ),
                            ]),
                        ),
                    ),
                ],
                cc_infos = [root_module.cc_info],
            ),
        ])

    if kind in ["zig_binary", "zig_test"]:
        run_environment = RunEnvironmentInfo(
            environment = dict(zip(ctx.attr.env.keys(), location_expansion(
                ctx = ctx,
                targets = location_targets,
                outputs = outputs,
                attribute_name = "env",
                strings = ctx.attr.env.values(),
            ))),
            inherited_environment = getattr(ctx.attr, "env_inherit", []),
        )
        providers.append(run_environment)

    return providers, output_groups

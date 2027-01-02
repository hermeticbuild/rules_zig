# Bazel build rules for Zig

Build [Zig code][zig] with the [Bazel build system][bazel].

[zig]: https://ziglang.org/
[bazel]: https://bazel.build/

## Status

Take a look at the [planned functionality][planned-functionality] tracking
issue to get a picture of which functionality is already implemented and what
is still missing.

[planned-functionality]: https://github.com/hermeticbuild/rules_zig/issues/1

## Motivation

Why would you use Bazel to build Zig code,
when Zig comes with its own perfectly fine [build system][zig-build]?

These Bazel rules are not meant as competition to the Zig build system.
If your project fits well within the scope of Zig's build system,
in particular, it only uses Zig code and perhaps C/C++ code,
then Zig's build system will probably work very well for your use-case.

Bazel is useful for polyglot, monorepo projects,
especially if they are very large.
If your project involves multiple programming languages
and if some of them are not supported by Zig's build system,
or if your project involves complex code-generation steps
or requires a lot of [custom build steps][zig-build-command-step],
then Bazel may be a good choice.
If your project is already a Bazel project
and you want to add Zig code to it
then this rule set is for you.

Bazel has builtin support for [cross-compilation][bazel-platforms]
and [build configuration][bazel-configurations],
meaning it can support Zig's cross-compilation
and build configuration features well.

[zig-build]: https://ziglang.org/documentation/master/#Zig-Build-System
[zig-build-command-step]: https://ikrima.dev/dev-notes/zig/zig-build/#run-commands-as-build-steps
[bazel-platforms]: https://bazel.build/extending/platforms
[bazel-configurations]: https://bazel.build/extending/config

## Installation

The instructions assume basic familiarity with the Bazel build system.
Take a look at [Bazel's documentation][bazel-intro] if you are unfamiliar.

Consider the [_Additional Setup_](#additional-setup) section as well.

[bazel-intro]: https://bazel.build/about/intro

Bazel dependencies are managed using Bzlmod, you can read more about it in the
[Bazel documentation][bzlmod-doc].
Note, the old WORKSPACE mechanmism is no longer supported by rules_zig.

[bzlmod-doc]: https://bazel.build/external/overview#bzlmod

To install a [release version of rules_zig][rules-zig-releases] follow the
installation instructions given in the corresponding release notes.

[rules-zig-releases]: https://github.com/hermeticbuild/rules_zig/releases

To install a development version add the following to your MODULE.bazel file:

```bzl
bazel_dep(name = "rules_zig")
archive_override(
    module_name = "rules_zig",
    integrity = "sha256-$SHA256",
    strip_prefix = "rules_zig-$COMMIT",
    urls = ["https://github.com/hermeticbuild/rules_zig/archive/$COMMIT.tar.gz"],
)
```

Note, `$SHA256` and `$COMMIT` are placeholders that you need to fill in. Take a
look at the [Bazel documentation][archive-override-doc] for further
information.

[archive-override-doc]: https://bazel.build/versions/7.0.0/rules/lib/globals/module#archive_override

<!-- TODO[AH] Write a user-guide
  https://github.com/hermeticbuild/rules_zig/issues/59

## User Guide Documentation

-->

### Additional Setup

#### Zig Cache

The Zig compiler caches intermediate outputs on disk. This cache is shared and
persisted between Bazel builds and build actions. You can configure the cache
directory using the following set of environment variables, you can configure
them through Bazel by using the `--repo_env` flag.

- `RULES_ZIG_CACHE_PREFIX_LINUX`: Cache directory on Linux, default `/tmp/zig-cache`.
- `RULES_ZIG_CACHE_PREFIX_MACOS`: Cache directory on MacOS, default `/var/tmp/zig-cache`.
- `RULES_ZIG_CACHE_PREFIX_WINDOWS`: Cache directory on Windows, default `C:\Temp\zig-cache`.
- `RULES_ZIG_CACHE_PREFIX`: Cache directory fall-back for all platforms, default `/tmp/zig-cache`.

> [!Note]
> On Bazel 7 and above you need to explicitly allow persistence in the sandbox.
> You can use the following `.bazelrc` snippet, adjust the paths depending on
> your cache configuration.
>
> ```
> common --enable_platform_specific_config
> # You can configure `/tmp/zig-cache`, or similar, specifically,
> # if you can ensure that the directory exists before the build.
> build:linux --sandbox_add_mount_pair=/tmp
> build:macos --sandbox_add_mount_pair=/var/tmp
> build:windows --sandbox_add_mount_pair=C:\Temp
> ```

#### Sharing Zig actions across configurations

With `--experimental_output_paths=strip`, Bazel can reuse Zig SDK validation,
native compiler runtime objects and one-shot `ZigBuildObj` actions across
configurations that differ only in their output paths. Object compilation
requires `use_cc_common_link` without `csrcs` or `copts`. C dependencies
are supported when generated headers and include paths share the object's
output root and defines contain no configured output paths.

Stripped, single-output `ZigBuildExe` tools can also share results when
linked directly by Zig. They can use the SDK's libc and libc++ helpers.
External native inputs, C headers or sources, custom linker options or
scripts, and the experimental Zig linker keep their configured paths.

Built-in and standalone `ZigTranslateC` actions can share results under the
same header and include path constraints. Translation keeps configured paths
when the C toolchain flags, expanded `copts` or built-in Zig options reference
Bazel outputs.

Use `tags = ["no-path-mapping"]` on a build target if custom flags or tools
depend on the original configured paths.

#### Private caches with a persistent worker

Use a persistent Bazel worker for ordinary target compilations with a
hermetic Zig 0.17.x SDK on a POSIX execution platform:

```text
build --@rules_zig//zig/settings:use_worker
build --strategy=ZigWorkerCompile=worker
```

The worker starts a fresh Zig process per action and keeps the local and
global Zig caches in a private directory. Compilations using the same worker
reuse those caches without a shared cache mount. Direct actions, including
the worker's own build, use the cache configuration above. If you also
enable `incremental`, it takes precedence for target compilations.

#### Zig's new ELF linker

With Zig 0.17.x on x86-64 Linux, `--@rules_zig//zig/settings:use_zig_new_linker`
selects Zig's new ELF linker for binaries and tests. Zig still chooses the code
generator based on the build mode, normally its native backend in Debug and
LLVM in release modes.

Shared libraries built with the new ELF linker can crash when loaded.
With this setting enabled, ordinary shared-library builds use Zig's defaults.
Incremental builds use LLVM and LLD for shared libraries because Zig would
otherwise select the new ELF linker in Debug.
The linker flags follow workspace `zigopt` and precede target `zigopts`.

Use `host_use_zig_new_linker` for build tools. The `zig_configure*` rules accept
both settings. Enabling the new linker with `use_cc_common_link`,
`use_cc_toolchain_codegen`, or ThinLTO in the same configuration fails during
analysis.

#### Execution Groups

Zig compiler actions use the `zig` execution group. When `use_cc_common_link`
is enabled, the final C/C++ link uses `cpp_link`. This group resolves both the
Zig SDK and the C/C++ toolchain, so the SDK's execution constraints also apply
to the final link. Use Bazel's `exec_group_compatible_with` and group-prefixed
`exec_properties` attributes to configure these groups. C preprocessing and
other linking helper actions may still use the default execution context.

#### C and C++ Standard Libraries

Add `@rules_zig//zig/lib:libc` to a Zig target's `deps` to enable libc, or
`@rules_zig//zig/lib:libc++` to enable libc++ as well. These dependencies
configure Zig compilation and carry the library requirements to the final link.

`use_cc_common_link` enables libc in the Zig compilation so the C runtime can
call Zig's C ABI `main`. Use Zig's own linker for libc-free executables.

#### C/C++ Toolchain Code Generation

`--@rules_zig//zig/settings:use_cc_toolchain_codegen` delegates Zig machine-code
generation to the resolved C/C++ toolchain's Clang (GNU-style driver). The
corresponding `host_use_cc_toolchain_codegen` setting controls tools built for execution.
Both default to false and are also available on `zig_configure*` rules.

Zig 0.17.1 or later emits raw LLVM bitcode without using libLLVM. Clang then
optimizes it and produces an object in the `zig_cpp_compile` execution group.
Like Zig's built-in libLLVM backend, Clang runs on a platform that supports
the Zig SDK. Bazel resolves `zig` and `zig_cpp_compile` independently, so
set any shared `exec_group_compatible_with` constraints on both groups.

The caller must select compatible Zig/Clang versions and align target, ABI and
CPU settings. Backend options belong to the C/C++ toolchain; Zig options are not
translated into arbitrary Clang flags. This path uses Clang's optimization
pipeline, retaining function merging;
it does not promise identical code or performance to Zig's libLLVM pipeline.

Compilation uses `build-obj`/`test-obj`, so `builtin.output_mode` is `.Obj`.
LLVM output groups expose raw IR before Clang optimization. Auxiliary-only
static-library targets (`emit_bin = False`) skip native compilation and linking.
Assembly output, `use_worker`, embedded C sources, custom linker scripts and
Zig fuzzing instrumentation (`-ffuzz`) are currently unsupported. Build C
sources in `cc_library` dependencies.

Combine it with `incremental` to keep Zig's analysis warm between edits, on any
target platform. Clang still compiles the entire module. Targets that set
`emit_llvm_ir` compile in one shot. With Zig 0.17, restart the worker after removing or renaming an `export`: its LLVM backend keeps the old
symbol until then.

ThreadSanitizer and trace-pc-guard coverage require configuring both Zig's
instrumentation options and the C/C++ toolchain's corresponding passes and
runtimes. Zig options are not translated into C/C++ sanitizer flags.

Without the `thin_lto` feature, matching C/C++ compile and link options such as
`--copt=-flto=full --linkopt=-flto=full` select linker-managed LTO. Use
`-flto=thin` for linker-managed ThinLTO. Configure LTO through the C/C++ toolchain
or options, not Zig's `-flto` option.

With `thin_lto`, the main module keeps the existing distributed ThinLTO path.
The separate compiler-rt remains native in all modes. Codegen without that
feature supports Bazel 8 and does not require the private ThinLTO providers.

This setting avoids libLLVM in the selected Zig code-generation actions. It
does not change SDK construction or C translation, or imply an LLVM-free SDK.

#### Cross-language ThinLTO

`--features=thin_lto` enables ThinLTO for Zig targets when the resolved C/C++
toolchain provides it. Zig binaries, tests, and shared libraries then use the
C/C++ link. Static libraries expose their ThinLTO members through `CcInfo` for
downstream C/C++ links. Enable the feature on each compilation that should
participate and on the final link. Keep bitcode archives on links with a
compatible LLVM toolchain.

The C/C++ toolchain's `thin_lto` feature must make its compile action emit
ThinLTO bitcode and, when requested, matching minimized indexing bitcode.

This path currently requires Bazel 9, rules_cc 0.2.29 or newer, and Zig 0.17.x
(at least 0.17.1) with a matching Clang toolchain.
Configure Zig and C/C++ toolchains for compatible target architectures and ABIs.
LLVM IR and bitcode output groups expose raw Zig output before Clang optimization.
Incremental compilation and auxiliary assembly outputs are unsupported in this
mode. Build C sources in `cc_library` dependencies.

## Usage Examples

<!-- TODO[AH] Create an instructive example.
  https://github.com/hermeticbuild/rules_zig/issues/58
-->

Examples can be found among the end-to-end tests under
[`./e2e/workspace`](./e2e/workspace).

## ZLS

ZLS toolchains are provided by a separate extension and selected by the active
Zig SDK version.

See [how the ZLS integration works](./zig/zls/README.md) for the 0.17 flow and
the responsibilities of each component.

```starlark
zls = use_extension("@rules_zig//zig/zls:extensions.bzl", "zls")
zls.index(file = "@rules_zig//zig/zls/private:versions.json")
zls.toolchain(
    zig_version = "0.16.0",
    zls_version = "0.16.0",
)
use_repo(zls, "zls_toolchains")
register_toolchains("@zls_toolchains//:all")
```

Use `zig_version` as the selector and `zls_version` as the artifact version.
Patch versions may differ within a supported stable minor; arbitrary development
builds are not necessarily compatible.

Zig 0.17.0 and 0.17.1 require the ZLS absolute-path correction from
[upstream commit bbd60390](https://github.com/zigtools/zls/commit/bbd60390ffc1c12cd1aa91688fd2940b22966ee9),
which is absent from released ZLS 0.17.0. The catalog includes
[HermeticBuild's CI-built prebuilt backport](https://github.com/hermeticbuild/zls-prebuilt/releases/tag/0.17.0%2Bhermetic.1),
identified as `0.17.0+hermetic.1`:

```starlark
zls.toolchain(
    zig_version = "0.17.0",  # Use "0.17.1" for that SDK instead.
    zls_version = "0.17.0+hermetic.1",
)
```

This uses the same extension and registration shown above and downloads a
checksum-pinned binary for x86_64/aarch64 Linux/macOS. Register one mapping per
Zig SDK in use; keep the 0.16 mapping when supporting both minors.

Custom prebuilts already work through `zls.index(file = "//:zls-versions.json")`:
provide a version-to-platform JSON mapping using `tarball` and `shasum` fields,
then select that version with `zls.toolchain`. Archives must contain `zls` at
their root (`zls.exe` on Windows). A consumer can alternatively declare its own
`zls_toolchain(bin = ...)` and native Bazel `toolchain` registration.

Use the [`zls_completion`](./zig/zls/zls_completion.bzl) macro to define a ZLS
entry point for the Zig targets you want to expose to the language server.
For example, in `tools/BUILD.bazel`:

```starlark
load("@rules_zig//zig/zls:defs.bzl", "zls_completion")

zls_completion(
    name = "zls",
    deps = ["//src:app"],
)
```

Then point your editor's ZLS binary setting at a wrapper script that runs that
target.

The launcher selects runtime Zig and ZLS tools for the editor's local host, even
when build actions execute remotely. The entry point's target platform must match
the editor host; the remote execution platform may differ.

```bash
#!/usr/bin/env bash
cd "$(dirname "${BASH_SOURCE[0]}")/.."
exec bazel run -- //tools:zls "${@}"
```

The integration exposes one selected Bazel configuration. An existing
`build.zig` in the source ancestry serves as ZLS's discovery marker; the native
adapter does not execute it. Configuration reload (for example, saving that
marker) queries Bazel again, including changed build/module metadata and source
producers. Bazel files are not watched automatically. Application compilation
and Zig build-on-save are unsupported; use Bazel to build. Higher-priority
editor settings enabling build-on-save produce an explicit failure.

Native protocol support currently targets Linux/macOS; Windows retains the
legacy 0.16 route. Existing source-based module merging and external documents'
transitive named-import association limits remain. This migration does not add
conflicting configurations or full target/builtin semantics.

## Reference Documentation

Generated API documentation for the provided rules is available in
[`./docs/rules.md`](./docs/rules.md).

Generated API documentation for the module extensions is available in
[`./docs/extensions.md`](./docs/extensions.md).

Generated API documentation for the experimental `zig_packages` module
extension, which imports Zig package dependencies, is available in
[`./docs/packages.md`](./docs/packages.md).

Generated API documentation for the toolchain rules is available in
[`./docs/toolchains.md`](./docs/toolchains.md).

## Runfiles Library Documentation

Documentation for the Zig runfiles library can be found in
[`./zig/runfiles/guide.md`](./zig/runfiles/guide.md).

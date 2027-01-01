<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Rules to declare Zig toolchains.

<a id="zig_libc"></a>

## zig_libc

<pre>
load("@rules_zig//zig:toolchain.bzl", "zig_libc")

zig_libc(<a href="#zig_libc-name">name</a>, <a href="#zig_libc-cc_dir">cc_dir</a>, <a href="#zig_libc-crt_dir">crt_dir</a>, <a href="#zig_libc-darwin_sdk_dir">darwin_sdk_dir</a>, <a href="#zig_libc-include_dir">include_dir</a>, <a href="#zig_libc-kernel32_lib_dir">kernel32_lib_dir</a>, <a href="#zig_libc-msvc_lib_dir">msvc_lib_dir</a>,
         <a href="#zig_libc-sys_include_dir">sys_include_dir</a>)
</pre>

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

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="zig_libc-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="zig_libc-cc_dir"></a>cc_dir |  Directory containing crtbegin.o and crtend.o. Required on Linux, Haiku and SerenityOS.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="zig_libc-crt_dir"></a>crt_dir |  Directory containing startup objects such as crt1.o.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="zig_libc-darwin_sdk_dir"></a>darwin_sdk_dir |  SDK root for Darwin targets, including headers and frameworks.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="zig_libc-include_dir"></a>include_dir |  Directory containing stdlib.h.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="zig_libc-kernel32_lib_dir"></a>kernel32_lib_dir |  Directory containing kernel32.lib on Windows with MSVC.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="zig_libc-msvc_lib_dir"></a>msvc_lib_dir |  Directory containing vcruntime.lib on Windows with MSVC.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="zig_libc-sys_include_dir"></a>sys_include_dir |  System-specific headers. Defaults to the main include directory.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |


<a id="zig_path_libc"></a>

## zig_path_libc

<pre>
load("@rules_zig//zig:toolchain.bzl", "zig_path_libc")

zig_path_libc(<a href="#zig_path_libc-name">name</a>, <a href="#zig_path_libc-cc_dir_path">cc_dir_path</a>, <a href="#zig_path_libc-crt_dir_path">crt_dir_path</a>, <a href="#zig_path_libc-darwin_sdk_dir_path">darwin_sdk_dir_path</a>, <a href="#zig_path_libc-include_dir_path">include_dir_path</a>,
              <a href="#zig_path_libc-kernel32_lib_dir_path">kernel32_lib_dir_path</a>, <a href="#zig_path_libc-msvc_lib_dir_path">msvc_lib_dir_path</a>, <a href="#zig_path_libc-sys_include_dir_path">sys_include_dir_path</a>)
</pre>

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

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="zig_path_libc-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="zig_path_libc-cc_dir_path"></a>cc_dir_path |  Directory containing crtbegin.o and crtend.o. Required on Linux, Haiku and SerenityOS.   | String | optional |  `""`  |
| <a id="zig_path_libc-crt_dir_path"></a>crt_dir_path |  Directory containing startup objects such as crt1.o.   | String | required |  |
| <a id="zig_path_libc-darwin_sdk_dir_path"></a>darwin_sdk_dir_path |  SDK root for Darwin targets, including headers and frameworks.   | String | optional |  `""`  |
| <a id="zig_path_libc-include_dir_path"></a>include_dir_path |  Directory containing stdlib.h.   | String | required |  |
| <a id="zig_path_libc-kernel32_lib_dir_path"></a>kernel32_lib_dir_path |  Directory containing kernel32.lib on Windows with MSVC.   | String | optional |  `""`  |
| <a id="zig_path_libc-msvc_lib_dir_path"></a>msvc_lib_dir_path |  Directory containing vcruntime.lib on Windows with MSVC.   | String | optional |  `""`  |
| <a id="zig_path_libc-sys_include_dir_path"></a>sys_include_dir_path |  System-specific headers. Defaults to the main include directory.   | String | optional |  `""`  |


<a id="zig_path_toolchain"></a>

## zig_path_toolchain

<pre>
load("@rules_zig//zig:toolchain.bzl", "zig_path_toolchain")

zig_path_toolchain(<a href="#zig_path_toolchain-name">name</a>, <a href="#zig_path_toolchain-zig_cache">zig_cache</a>, <a href="#zig_path_toolchain-zig_exe_path">zig_exe_path</a>, <a href="#zig_path_toolchain-zig_lib_path">zig_lib_path</a>, <a href="#zig_path_toolchain-zig_version">zig_version</a>)
</pre>

Defines a non-hermetic Zig compiler toolchain from absolute paths.

Use this rule when Zig is installed outside Bazel and cannot be exposed as
Bazel files. The executable and library directory paths must be absolute and
available on every execution machine that can run actions using this toolchain.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="zig_path_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="zig_path_toolchain-zig_cache"></a>zig_cache |  The Zig cache directory prefix. Used for both the global and local cache.   | String | required |  |
| <a id="zig_path_toolchain-zig_exe_path"></a>zig_exe_path |  Absolute path to an existing Zig executable for the target platform.   | String | required |  |
| <a id="zig_path_toolchain-zig_lib_path"></a>zig_lib_path |  Absolute path to an existing Zig library directory for the target platform.   | String | required |  |
| <a id="zig_path_toolchain-zig_version"></a>zig_version |  The Zig toolchain's version.   | String | required |  |


<a id="zig_target_toolchain"></a>

## zig_target_toolchain

<pre>
load("@rules_zig//zig:toolchain.bzl", "zig_target_toolchain")

zig_target_toolchain(<a href="#zig_target_toolchain-name">name</a>, <a href="#zig_target_toolchain-dynamic_linker">dynamic_linker</a>, <a href="#zig_target_toolchain-libc">libc</a>, <a href="#zig_target_toolchain-target">target</a>)
</pre>

Defines a Zig target configuration toolchain.

The Zig compiler toolchain, defined by the `zig_toolchain` rule,
has builtin cross-compilation support.
Meaning, most Zig toolchains can target any platform supported by Zig
independent of the execution platform.

Therefore, there is no need to couple the execution platform
with the target platform, at least not by default.

Use this rule to configure a Zig target platform
and declare the corresponding Bazel target platform constraints
using the builtin `toolchain` rule.

Use the target `@rules_zig//zig/target:resolved_toolchain`
to access the resolved toolchain for the current target platform.
You can build this target to obtain a JSON file
capturing the relevant Zig compiler flags.

See https://bazel.build/extending/toolchains#defining-toolchains.

**EXAMPLE**

```bzl
zig_target_toolchain(
    name = "x86_64-linux",
    target = "x86_64-linux",
)

toolchain(
    name = "x86_64-linux_toolchain",
    target_compatible_with = [
        "@platforms//os:linux",
        "@platforms//cpu:x86_64",
    ],
    toolchain = ":x86_64-linux",
    toolchain_type = "@rules_zig//zig/target:toolchain_type",
)
```

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="zig_target_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="zig_target_toolchain-dynamic_linker"></a>dynamic_linker |  The value of the --dynamic-linker flag.   | String | optional |  `""`  |
| <a id="zig_target_toolchain-libc"></a>libc |  Optional zig_libc or zig_path_libc installation for Zig compilation, linking and C translation.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="zig_target_toolchain-target"></a>target |  The value of the -target flag.   | String | required |  |


<a id="zig_toolchain"></a>

## zig_toolchain

<pre>
load("@rules_zig//zig:toolchain.bzl", "zig_toolchain")

zig_toolchain(<a href="#zig_toolchain-name">name</a>, <a href="#zig_toolchain-zig_cache">zig_cache</a>, <a href="#zig_toolchain-zig_exe">zig_exe</a>, <a href="#zig_toolchain-zig_h">zig_h</a>, <a href="#zig_toolchain-zig_lib">zig_lib</a>, <a href="#zig_toolchain-zig_version">zig_version</a>)
</pre>

Defines a Zig compiler toolchain.

The Zig compiler toolchain, defined by the `zig_toolchain` rule,
has builtin cross-compilation support.
Meaning, most Zig toolchains can target any platform supported by Zig
independent of the execution platform.

Therefore, there is no need to couple the execution platform
with the target platform, at least not by default.

This rule configures a Zig compiler toolchain
and the corresponding Bazel execution platform constraints
can be declared using the builtin `toolchain` rule.

You will rarely need to invoke this rule directly.
Instead, use the `zig` module extension
provided by `@rules_zig//zig:extensions.bzl`.

Use the target `@rules_zig//zig:resolved_toolchain`
to access the resolved toolchain for the current execution platform.

See https://bazel.build/extending/toolchains#defining-toolchains.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="zig_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="zig_toolchain-zig_cache"></a>zig_cache |  The Zig cache directory prefix. Used for both the global and local cache.   | String | required |  |
| <a id="zig_toolchain-zig_exe"></a>zig_exe |  A hermetically downloaded Zig executable for the target platform.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="zig_toolchain-zig_h"></a>zig_h |  The Zig header at the root of the Zig library directory.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="zig_toolchain-zig_lib"></a>zig_lib |  A source directory containing the hermetic Zig library for the target platform.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="zig_toolchain-zig_version"></a>zig_version |  The Zig toolchain's version.   | String | required |  |



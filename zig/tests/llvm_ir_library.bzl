"""Exercise the shared LLVM IR compiler without the Zig frontend."""

load("@rules_cc//cc:find_cc_toolchain.bzl", "CC_TOOLCHAIN_TYPE")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("@rules_zig//zig/private:cc_helper.bzl", "find_cc_toolchain")
load("@rules_zig//zig/private/common:cc_common.bzl", "cc_common_ext")

def _llvm_ir_library_impl(ctx):
    cc_toolchain, features = find_cc_toolchain(ctx, mandatory = True)
    outputs = cc_common_ext.llvm_ir_compile(
        actions = ctx.actions,
        feature_configuration = features,
        cc_toolchain = cc_toolchain,
        src = ctx.file.src,
        name = ctx.label.name,
        use_pic = True,
        exec_group = None,
        user_compile_flags = ctx.fragments.cpp.copts,
    )
    linking_context, _ = cc_common.create_linking_context_from_compilation_outputs(
        actions = ctx.actions,
        feature_configuration = features,
        cc_toolchain = cc_toolchain,
        compilation_outputs = outputs,
        name = ctx.label.name,
        disallow_dynamic_library = True,
    )
    return [
        DefaultInfo(files = depset(outputs.objects)),
        CcInfo(linking_context = linking_context),
    ]

llvm_ir_library = rule(
    implementation = _llvm_ir_library_impl,
    attrs = {"src": attr.label(allow_single_file = True, mandatory = True)},
    fragments = ["cpp"],
    toolchains = [CC_TOOLCHAIN_TYPE],
)

"""Execution groups shared by Zig rules."""

ZIG_EXEC_GROUP = "zig"
ZIG_TOOLCHAIN_TYPE = "//zig:toolchain_type"
TRANSLATE_C_TOOLCHAIN_TYPE = "//zig/translate-c:toolchain_type"

ZIG_EXEC_GROUPS = {
    ZIG_EXEC_GROUP: exec_group(toolchains = [
        ZIG_TOOLCHAIN_TYPE,
        config_common.toolchain_type(TRANSLATE_C_TOOLCHAIN_TYPE, mandatory = False),
    ]),
}

def zig_exec_group_toolchain(ctx):
    return ctx.exec_groups[ZIG_EXEC_GROUP].toolchains[ZIG_TOOLCHAIN_TYPE].zigtoolchaininfo

def zig_path_mapping_requirements(ctx):
    """Allow a target to opt out when a custom option needs configured paths."""
    return {} if "no-path-mapping" in ctx.attr.tags else {"supports-path-mapping": ""}

def zig_exec_group_action_kwargs():
    return {
        "exec_group": ZIG_EXEC_GROUP,
        "toolchain": ZIG_TOOLCHAIN_TYPE,
    }

def translate_c_exec_group_toolchain(ctx):
    return ctx.exec_groups[ZIG_EXEC_GROUP].toolchains[TRANSLATE_C_TOOLCHAIN_TYPE]

def translate_c_exec_group_action_kwargs():
    return {
        "exec_group": ZIG_EXEC_GROUP,
        "toolchain": TRANSLATE_C_TOOLCHAIN_TYPE,
    }

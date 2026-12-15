"""thrift_toolchain: the thrift compiler that language rules run."""

load(":providers.bzl", "ThriftToolchainInfo")

def _thrift_toolchain_impl(ctx):
    return [platform_common.ToolchainInfo(
        thrift = ThriftToolchainInfo(
            compiler = ctx.attr.compiler[DefaultInfo].files_to_run,
            compiler_flags = ctx.attr.compiler_flags,
            data = depset(ctx.files.data),
            env = {key: ctx.expand_location(value, ctx.attr.data) for key, value in ctx.attr.env.items()},
        ),
    )]

thrift_toolchain = rule(
    implementation = _thrift_toolchain_impl,
    doc = "Declares a thrift compiler. Register it with a toolchain() of type @rules_thrift//thrift:toolchain_type.",
    attrs = {
        "compiler": attr.label(
            mandatory = True,
            executable = True,
            cfg = "exec",
            doc = "The thrift compiler, for example fbthrift's thrift1.",
        ),
        "compiler_flags": attr.string_list(
            doc = "Flags for every invocation, before the generator flags.",
        ),
        "data": attr.label_list(
            allow_files = True,
            cfg = "exec",
            doc = "Files the compiler reads at run time.",
        ),
        "env": attr.string_dict(
            doc = "Environment for every invocation. Values may use $(execpath) on data.",
        ),
    },
)

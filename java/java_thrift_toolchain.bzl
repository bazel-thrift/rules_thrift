"""java_thrift_toolchain: how Java is generated from thrift and what it compiles against."""

load("@rules_java//java/common:java_common.bzl", "java_common")
load("@rules_java//java/common:java_info.bzl", "JavaInfo")
load(":providers.bzl", "JavaThriftToolchainInfo")

def _java_thrift_toolchain_impl(ctx):
    return [platform_common.ToolchainInfo(
        java_thrift = JavaThriftToolchainInfo(
            generator = ctx.attr.generator,
            generator_options = ctx.attr.generator_options,
            runtime = java_common.merge([dep[JavaInfo] for dep in ctx.attr.runtime]),
            javacopts = ctx.attr.javacopts,
        ),
    )]

java_thrift_toolchain = rule(
    implementation = _java_thrift_toolchain_impl,
    doc = "Declares Java code generation. Register it with a toolchain() of type @rules_thrift//java:toolchain_type.",
    attrs = {
        "generator": attr.string(
            default = "java",
            doc = "The compiler's --gen name.",
        ),
        "generator_options": attr.string_list(
            doc = "Generator options for every library, for example generated_annotations=suppress.",
        ),
        "runtime": attr.label_list(
            providers = [JavaInfo],
            mandatory = True,
            allow_empty = False,
            doc = "The libraries the generated code uses, such as org.apache.thrift:libthrift. Each generated library compiles against them, but does not export them: code that uses their classes depends on them itself.",
        ),
        "javacopts": attr.string_list(
            doc = "javac flags for the generated sources.",
        ),
    },
)

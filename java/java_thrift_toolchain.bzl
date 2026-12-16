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
            include_path_validator = ctx.attr.include_path_validator[DefaultInfo].files_to_run,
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
        "include_path_validator": attr.label(
            default = "//cc/private:validate_include_paths",
            executable = True,
            cfg = "exec",
            doc = "Checks that no include path names two .thrift files. The default builds from source with the C++ toolchain of the execution platform; set a prebuilt one where there is none. It runs as <tool> <output> <param file>, see the README.",
        ),
    },
)

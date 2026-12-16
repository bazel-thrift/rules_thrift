"""py_thrift_toolchain: how Python sources and type stubs are generated from thrift."""

load(":providers.bzl", "PyThriftToolchainInfo")

def _py_thrift_toolchain_impl(ctx):
    if not ctx.attr.generator:
        fail("py_thrift_toolchain.generator must be non-empty")
    return [platform_common.ToolchainInfo(
        py_thrift = PyThriftToolchainInfo(
            generator = ctx.attr.generator,
            generator_options = ctx.attr.generator_options,
            pyi_generator = ctx.attr.pyi_generator,
            pyi_generator_options = ctx.attr.pyi_generator_options,
            strip_empty_init_files = ctx.attr.strip_empty_init_files,
            stager = ctx.attr.stager[DefaultInfo].files_to_run,
            include_path_validator = ctx.attr.include_path_validator[DefaultInfo].files_to_run,
        ),
    )]

py_thrift_toolchain = rule(
    implementation = _py_thrift_toolchain_impl,
    doc = """Declares Python code generation from thrift.

Register it with a toolchain() of type @rules_thrift//python:toolchain_type. The Python runtime
library itself is passed through make_py_thrift_library(runtime = [...]) or the Bzlmod binding
extension so it stays in the consumer's Python ruleset without coupling rules_thrift to any
Python provider.""",
    attrs = {
        "generator": attr.string(
            default = "py",
            doc = "The compiler's --gen name for Python sources, for example py.",
        ),
        "generator_options": attr.string_list(
            doc = "Generator options for every library, for example enum and type_hints.",
        ),
        "pyi_generator": attr.string(
            default = "",
            doc = """Optional second --gen name that generates .pyi type stubs, for example mstch_pyi.
When empty, no second compiler invocation runs, and any .pyi files emitted by generator itself are
still separated into the stub tree.""",
        ),
        "pyi_generator_options": attr.string_list(
            doc = "Generator options for pyi_generator, before each library's own generator_options.",
        ),
        "strip_empty_init_files": attr.bool(
            default = True,
            doc = """Drop 0-byte __init__.py files when staging so parent namespace packages become
PEP 420 implicit namespace packages and sibling Python thrift targets do not shadow each other.""",
        ),
        "stager": attr.label(
            default = "//python/private:stage_py_thrift",
            executable = True,
            cfg = "exec",
            doc = """Stages generated trees into separate .py and .pyi trees, strips empty __init__.py
files when configured, and fails on module path collisions within a closure. The default builds
from source with the execution platform's C++ toolchain (POSIX: Linux and macOS); override with a
prebuilt tool where needed.""",
        ),
        "include_path_validator": attr.label(
            default = "//cc/private:validate_include_paths",
            executable = True,
            cfg = "exec",
            doc = "Checks that no include path names two .thrift files under different include roots.",
        ),
    },
)

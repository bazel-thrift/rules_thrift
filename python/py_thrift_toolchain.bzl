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
            init_file_policy = ctx.attr.init_file_policy,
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
When empty, no second compiler invocation runs and PyThriftInfo.generated_stubs is empty, while
the per-node stub stager still scans direct generated_sources for any .pyi files emitted alongside .py.""",
        ),
        "pyi_generator_options": attr.string_list(
            doc = "Generator options for pyi_generator, before each library's own generator_options.",
        ),
        "init_file_policy": attr.string(
            default = "all",
            values = [
                "none",
                "empty",
                "all",
            ],
            doc = """How generated __init__.py and __init__.pyi files are handled during per-node staging:
- "all" (default): drop every generated __init__.py and __init__.pyi file so a library with
  namespace py acme and another with namespace py acme.alpha in separate per-thrift_library trees
  compose across sys.path and type-checker search paths via PEP 420 out of the box (omitting
  generated __all__ lists).
- "empty": drop only 0-byte __init__.py and __init__.pyi files; sibling subpackages under an empty
  parent namespace still compose while non-empty leaf __init__.py / __init__.pyi files are kept
  (a parent namespace that defines its own types will shadow child subpackages in separate trees).
- "none": keep every generated __init__.py and __init__.pyi file verbatim; if two thrift_library
  targets in a closure emit the same __init__.py or __init__.pyi path, validation reports a
  collision.""",
        ),
        "stager": attr.label(
            default = "//python/private:stage_py_thrift",
            executable = True,
            cfg = "exec",
            doc = """Stages each thrift_library's direct generated outputs into .py and .pyi trees with
module manifests, applies init_file_policy, copies a single direct tree for cross-repo fallback
when needed, and validates dependency coverage and cross-tree module collisions. The default
builds from source with the execution platform's C++ toolchain (POSIX: Linux and macOS); override
with a prebuilt tool where needed.""",
        ),
        "include_path_validator": attr.label(
            default = "//cc/private:validate_include_paths",
            executable = True,
            cfg = "exec",
            doc = "Checks that no include path names two .thrift files under different include roots.",
        ),
    },
)

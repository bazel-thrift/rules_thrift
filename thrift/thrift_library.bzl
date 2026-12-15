"""thrift_library: the .thrift files of a library and the libraries they include."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load(":providers.bzl", "ThriftInfo")

def _include_root(ctx):
    roots = {src.root.path: None for src in ctx.files.srcs}
    if len(roots) != 1:
        fail("srcs of %s mix source and generated files; split them into separate thrift_library targets" % ctx.label)
    prefix = ctx.attr.strip_include_prefix
    if prefix.startswith("/"):
        base = paths.join(ctx.label.workspace_root, prefix[1:])
    else:
        base = paths.join(ctx.label.workspace_root, ctx.label.package, prefix)
    root = ctx.files.srcs[0].root.path
    base = paths.normalize(base)
    if base == ".":
        return root or "."
    return paths.join(root, base) if root else base

def _thrift_library_impl(ctx):
    include_root = _include_root(ctx)
    for src in ctx.files.srcs:
        if include_root != "." and not src.path.startswith(include_root + "/"):
            fail("%s is not under strip_include_prefix %r" % (src.short_path, ctx.attr.strip_include_prefix))

    deps = [dep[ThriftInfo] for dep in ctx.attr.deps]
    return [
        DefaultInfo(files = depset(ctx.files.srcs)),
        ThriftInfo(
            direct_sources = ctx.files.srcs,
            transitive_sources = depset(ctx.files.srcs, transitive = [dep.transitive_sources for dep in deps]),
            include_root = include_root,
            transitive_include_roots = depset([include_root], transitive = [dep.transitive_include_roots for dep in deps]),
            generator_options = ctx.attr.generator_options,
        ),
    ]

thrift_library = rule(
    implementation = _thrift_library_impl,
    doc = """A set of .thrift files and the thrift_library targets they include.

Every `include "path"` in srcs must name a file in srcs or in the srcs of a transitive dep,
relative to that library's include root. Language rules, such as cc_thrift_library, generate
code once for each thrift_library in the graph, from its own srcs.
""",
    attrs = {
        "srcs": attr.label_list(
            allow_files = [".thrift"],
            allow_empty = False,
            mandatory = True,
            doc = "The .thrift files of this library. All must be source files, or all generated.",
        ),
        "deps": attr.label_list(
            providers = [ThriftInfo],
            doc = "The thrift_library targets that srcs include.",
        ),
        "cc_deps": attr.label_list(
            providers = [CcInfo],
            doc = "The C++ libraries that the cpp_include statements in srcs name.",
        ),
        "strip_include_prefix": attr.string(
            default = "/",
            doc = """The directory that `include` paths are relative to, for srcs and for files
that include them. Relative to the package, or to the repository root when it starts with /.
The default is the repository root, so `include` paths start with the package path. "." and ""
name the package directory.""",
        ),
        "generator_options": attr.string_list_dict(
            doc = """Extra generator options for srcs, by generator name. For example,
{"mstch_cpp2": ["types_cpp_splits=8"]}. They apply to this library only, not to its deps.""",
        ),
    },
    provides = [ThriftInfo],
)

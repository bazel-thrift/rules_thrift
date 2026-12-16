"""java_thrift_library: Java code for a graph of thrift_library targets."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@rules_java//java/common:java_common.bzl", "java_common")
load("@rules_java//java/common:java_info.bzl", "JavaInfo")
load("//thrift:providers.bzl", "ThriftInfo")
load(":providers.bzl", "JavaThriftInfo")

_THRIFT_TOOLCHAIN = Label("//thrift:toolchain_type")
_JAVA_THRIFT_TOOLCHAIN = Label("//java:toolchain_type")
_JAVA_TOOLCHAIN = Label("@bazel_tools//tools/jdk:toolchain_type")
_OUTPUT_DIR = "_java_thrift"

def _srcjar_entry(file):
    return "%s=%s" % (file.tree_relative_path, file.path)

def _generate(ctx, thrift, java_thrift, info, src):
    stem = paths.replace_extension(src.basename, "")
    out_tree = ctx.actions.declare_directory("%s/%s/%s/gen" % (_OUTPUT_DIR, ctx.label.name, stem))
    options = java_thrift.generator_options + info.generator_options.get(java_thrift.generator, [])
    args = ctx.actions.args()
    args.add_all(thrift.compiler_flags)
    args.add("--gen", "%s:%s" % (java_thrift.generator, ",".join(options)) if options else java_thrift.generator)
    args.add_all(info.transitive_include_roots, before_each = "-I")
    args.add("-out", out_tree.path)
    args.add(src)
    ctx.actions.run(
        executable = thrift.compiler,
        arguments = [args],
        inputs = depset(transitive = [info.transitive_sources, thrift.data]),
        outputs = [out_tree],
        env = thrift.env,
        mnemonic = "ThriftJavaGen",
        progress_message = "Generating Java from %{label} " + src.short_path,
    )
    return out_tree

def _srcjar(ctx, trees):
    srcjar = ctx.actions.declare_file("%s/%s.srcjar" % (_OUTPUT_DIR, ctx.label.name))
    args = ctx.actions.args()
    args.add("c")
    args.add(srcjar)
    args.add_all(trees, map_each = _srcjar_entry)
    ctx.actions.run(
        executable = ctx.executable._zipper,
        arguments = [args],
        inputs = trees,
        outputs = [srcjar],
        mnemonic = "ThriftJavaSrcJar",
        progress_message = "Packing generated Java of %{label}",
    )
    return srcjar

def _java_thrift_aspect_impl(target, ctx):
    info = target[ThriftInfo]
    thrift = ctx.toolchains[_THRIFT_TOOLCHAIN].thrift
    java_thrift = ctx.toolchains[_JAVA_THRIFT_TOOLCHAIN].java_thrift

    thrift_deps = [dep[JavaThriftInfo].java_info for dep in getattr(ctx.rule.attr, "deps", []) if JavaThriftInfo in dep]
    trees = [_generate(ctx, thrift, java_thrift, info, src) for src in info.direct_sources]
    java_info = java_common.compile(
        ctx,
        source_jars = [_srcjar(ctx, trees)],
        output = ctx.actions.declare_file("%s/lib%s.jar" % (_OUTPUT_DIR, ctx.label.name)),
        java_toolchain = ctx.toolchains[_JAVA_TOOLCHAIN].java,
        deps = thrift_deps + [java_thrift.runtime],
        exports = thrift_deps,
        javac_opts = java_thrift.javacopts,
    )
    return [JavaThriftInfo(java_info = java_info)]

java_thrift_aspect = aspect(
    implementation = _java_thrift_aspect_impl,
    doc = "Generates and compiles Java for each thrift_library reachable through deps, and returns JavaThriftInfo for it.",
    attr_aspects = ["deps"],
    attrs = {
        "_zipper": attr.label(
            default = Label("@bazel_tools//tools/zip:zipper"),
            executable = True,
            cfg = "exec",
        ),
    },
    required_providers = [ThriftInfo],
    provides = [JavaThriftInfo],
    toolchains = [str(_THRIFT_TOOLCHAIN), str(_JAVA_THRIFT_TOOLCHAIN), str(_JAVA_TOOLCHAIN)],
    fragments = ["java"],
)

def _java_thrift_library_impl(ctx):
    java_info = java_common.merge([dep[JavaThriftInfo].java_info for dep in ctx.attr.deps])
    return [
        DefaultInfo(files = depset(java_info.runtime_output_jars)),
        java_info,
    ]

java_thrift_library = rule(
    implementation = _java_thrift_library_impl,
    doc = """The Java code for thrift_library targets.

Code is generated and compiled once per thrift_library in the graph, so two java_thrift_library
targets that reach the same thrift_library share its classes. The classes of a library export
those of its deps, so code that uses a struct can use the types its fields name.
""",
    attrs = {
        "deps": attr.label_list(
            providers = [ThriftInfo],
            aspects = [java_thrift_aspect],
            mandatory = True,
            allow_empty = False,
            doc = "The thrift_library targets to generate Java for.",
        ),
    },
    provides = [JavaInfo],
)

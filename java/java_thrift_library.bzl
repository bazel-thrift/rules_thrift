"""java_thrift_library: Java code for a graph of thrift_library targets."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@rules_java//java/common:java_common.bzl", "java_common")
load("@rules_java//java/common:java_info.bzl", "JavaInfo")
load("//thrift:providers.bzl", "ThriftInfo")
load(":providers.bzl", "JavaThriftInfo")

_THRIFT_TOOLCHAIN = Label("//thrift:toolchain_type")
_JAVA_THRIFT_TOOLCHAIN = Label("//java:toolchain_type")
_JAVA_TOOLCHAIN = "@bazel_tools//tools/jdk:toolchain_type"
_VALIDATOR = Label("//java/private:validate")
_VALIDATOR_JVM_FLAGS = ["-XX:+UseSerialGC", "-XX:TieredStopAtLevel=1", "-Xshare:auto"]
_DEFAULT_ASPECT_NAME = "java"
_ASPECT_NAME_CHARACTERS = "abcdefghijklmnopqrstuvwxyz0123456789_"

_JavaThriftNodeInfo = provider(
    doc = "What the aspect knows about the Java generated for a thrift_library and its closure.",
    fields = {
        "class_closure": "File: one line per Java file generated for the closure of the thrift_library: its path in the source jar, a tab and the label of the library that generates it.",
    },
)

_ThriftSourcesInfo = provider(
    doc = "The .thrift files in the closure of a thrift target, to find include paths that two files share.",
    fields = {
        "sources": "depset[tuple[str, str]]: (path of a .thrift file, label of the target whose direct_sources have it).",
    },
)

def _pair_args(pair):
    return [pair[0], pair[1]]

def _srcjar_resource(file):
    if file.is_directory:
        return None
    return "%s:%s" % (file.path, file.tree_relative_path)

def aspect_name_error(name):
    """Returns why name cannot name a java_thrift_aspect, or "" when it can.

    Args:
        name: the name passed to java_thrift_aspect.

    Returns:
        An error message, or "".
    """
    if not name or name.strip(_ASPECT_NAME_CHARACTERS):
        return "java_thrift_aspect name %r must match [a-z0-9_]+" % name
    if name == _DEFAULT_ASPECT_NAME:
        return "java_thrift_aspect name %r is reserved for default_java_thrift_aspect" % name
    return ""

def _source_stem(ctx, src):
    package_dir = "/".join([part for part in ["..", ctx.label.workspace_name, ctx.label.package] if part]) if ctx.label.workspace_name else ctx.label.package
    path = src.short_path
    if package_dir and path.startswith(package_dir + "/"):
        path = path[len(package_dir) + 1:]
    return paths.replace_extension(path.replace("../", "_external/"), "")

def _output_dir(ctx):
    return "_java_thrift_" + ctx.attr._aspect_name

def _generate(ctx, thrift, java_thrift, info, src):
    out_tree = ctx.actions.declare_directory("%s/%s/%s/gen" % (_output_dir(ctx), ctx.label.name, _source_stem(ctx, src)))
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

def _srcjar(ctx, java_toolchain, trees):
    srcjar = ctx.actions.declare_file("%s/%s.srcjar" % (_output_dir(ctx), ctx.label.name))
    args = ctx.actions.args()
    args.use_param_file("@%s", use_always = True)
    args.set_param_file_format("shell")
    args.add("--output", srcjar)
    args.add_all(["--compression", "--normalize", "--exclude_build_data"])
    args.add_all("--resources", trees, map_each = _srcjar_resource)
    ctx.actions.run(
        executable = java_toolchain.single_jar,
        arguments = [args],
        inputs = trees,
        outputs = [srcjar],
        mnemonic = "ThriftJavaSrcJar",
        progress_message = "Packing generated Java of %{label}",
        toolchain = _JAVA_TOOLCHAIN,
    )
    return srcjar

def _thrift_deps(target, ctx):
    deps = getattr(ctx.rule.attr, "deps", [])
    if type(deps) != "list":
        fail("%s (%s): a target that provides ThriftInfo must name its thrift deps in a list attribute called deps, got %s" % (
            target.label,
            ctx.rule.kind,
            type(deps),
        ))
    thrift_deps = []
    for dep in deps:
        if JavaThriftInfo in dep:
            thrift_deps.append(dep)
        elif ThriftInfo in dep:
            fail("%s provides ThriftInfo but the Java aspect did not visit it: its rule must declare provides = [ThriftInfo]" % dep.label)
    return thrift_deps

def _validate(ctx, output, owner, include_roots, sources, trees, dep_closures):
    java_runtime = ctx.toolchains[_JAVA_TOOLCHAIN].java.java_runtime
    validator = ctx.attr._validator[JavaInfo].runtime_output_jars
    jvm_args = ctx.actions.args()
    jvm_args.add_all(_VALIDATOR_JVM_FLAGS)
    jvm_args.add_joined("-cp", validator, join_with = ctx.configuration.host_path_separator)
    jvm_args.add("rules_thrift.java.Validate")
    jvm_args.add(output)
    args = ctx.actions.args()
    args.use_param_file("%s", use_always = True)
    args.set_param_file_format("multiline")
    args.add(owner)
    args.add_all(include_roots)
    args.add("--sources")
    args.add_all(sources, map_each = _pair_args)
    args.add("--trees")
    args.add_all(trees, expand_directories = False)
    args.add("--closures")
    args.add_all(dep_closures)
    ctx.actions.run(
        executable = java_runtime.java_executable_exec_path,
        arguments = [jvm_args, args],
        inputs = depset(trees + dep_closures + validator, transitive = [java_runtime.files]),
        outputs = [output],
        mnemonic = "ThriftJavaValidate",
        progress_message = "Checking include paths and generated Java classes of %{label}",
        toolchain = _JAVA_TOOLCHAIN,
    )

def _java_thrift_aspect_impl(target, ctx):
    info = target[ThriftInfo]
    thrift_deps = _thrift_deps(target, ctx)
    thrift = ctx.toolchains[ctx.attr._thrift_toolchain_type.label].thrift
    java_thrift = ctx.toolchains[ctx.attr._java_thrift_toolchain_type.label].java_thrift

    trees = [_generate(ctx, thrift, java_thrift, info, src) for src in info.direct_sources]
    java_toolchain = ctx.toolchains[_JAVA_TOOLCHAIN].java
    srcjar = _srcjar(ctx, java_toolchain, trees)
    dep_java_infos = [dep[JavaThriftInfo].java_info for dep in thrift_deps]
    java_info = java_common.compile(
        ctx,
        source_jars = [srcjar],
        output = ctx.actions.declare_file("%s/lib%s.jar" % (_output_dir(ctx), ctx.label.name)),
        java_toolchain = java_toolchain,
        deps = dep_java_infos + [java_thrift.runtime],
        exports = dep_java_infos,
        javac_opts = java_thrift.javacopts,
    )

    sources = depset(
        [(src.path, str(target.label)) for src in info.direct_sources],
        transitive = [dep[_ThriftSourcesInfo].sources for dep in thrift_deps],
    )
    class_closure = ctx.actions.declare_file("%s/%s.classes" % (_output_dir(ctx), ctx.label.name))
    _validate(
        ctx,
        class_closure,
        str(target.label),
        info.transitive_include_roots,
        sources,
        trees,
        [dep[_JavaThriftNodeInfo].class_closure for dep in thrift_deps],
    )

    return [
        _ThriftSourcesInfo(sources = sources),
        _JavaThriftNodeInfo(class_closure = class_closure),
        OutputGroupInfo(_validation = depset([class_closure])),
        JavaThriftInfo(
            java_info = java_info,
            srcjars = depset([srcjar], transitive = [dep[JavaThriftInfo].srcjars for dep in thrift_deps]),
        ),
    ]

def _java_thrift_aspect(name, thrift_toolchain_type, java_thrift_toolchain_type):
    return aspect(
        implementation = _java_thrift_aspect_impl,
        doc = "Generates and compiles Java for each thrift_library reachable through deps, and returns JavaThriftInfo for it. A rule that attaches it to an attribute gets the same actions and outputs as java_thrift_library on the same libraries.",
        attr_aspects = ["deps"],
        attrs = {
            "_aspect_name": attr.string(default = name),
            "_java_thrift_toolchain_type": attr.label(default = java_thrift_toolchain_type),
            "_thrift_toolchain_type": attr.label(default = thrift_toolchain_type),
            "_validator": attr.label(
                default = _VALIDATOR,
                cfg = "exec",
                providers = [JavaInfo],
            ),
        },
        required_providers = [ThriftInfo],
        provides = [JavaThriftInfo],
        toolchains = [str(thrift_toolchain_type), str(java_thrift_toolchain_type), _JAVA_TOOLCHAIN],
        fragments = ["java"],
    )

def java_thrift_aspect(name, thrift_toolchain_type = _THRIFT_TOOLCHAIN, java_thrift_toolchain_type = _JAVA_THRIFT_TOOLCHAIN):
    """Returns an aspect that generates Java with the toolchains of the given types.

    Assign the result to a global in a .bzl file and pass it to java_thrift_library_rule.
    Each aspect is a variant: it generates into _java_thrift_<name> in each package, so one build
    can use several thrift compilers. Two aspects with the same name declare the same outputs,
    and Bazel reports conflicting actions.

    Args:
        name: the name of the variant, matching [a-z0-9_]+. "java" is reserved for
            default_java_thrift_aspect.
        thrift_toolchain_type: the toolchain type of the thrift compiler.
        java_thrift_toolchain_type: the toolchain type of the Java generator and runtime.

    Returns:
        An aspect.
    """
    error = aspect_name_error(name)
    if error:
        fail(error)
    return _java_thrift_aspect(name, thrift_toolchain_type, java_thrift_toolchain_type)

def _java_thrift_library_impl(ctx):
    validations = []
    if len(ctx.attr.deps) > 1:
        output = ctx.actions.declare_file("_java_thrift_library/%s.classes" % ctx.label.name)
        _validate(
            ctx,
            output,
            "",
            [],
            depset(),
            [],
            [dep[_JavaThriftNodeInfo].class_closure for dep in ctx.attr.deps],
        )
        validations.append(output)
    java_info = java_common.merge([dep[JavaThriftInfo].java_info for dep in ctx.attr.deps])
    return [
        DefaultInfo(files = depset(java_info.runtime_output_jars)),
        OutputGroupInfo(
            thrift_generated_sources = depset(transitive = [dep[JavaThriftInfo].srcjars for dep in ctx.attr.deps]),
            _validation = depset(validations),
        ),
        java_info,
    ]

def java_thrift_library_rule(aspect):
    """Returns a java_thrift_library rule that generates Java through the given aspect.

    Args:
        aspect: an aspect from java_thrift_aspect.

    Returns:
        A rule.
    """
    return rule(
        implementation = _java_thrift_library_impl,
        doc = """The Java code for thrift_library targets.

Code is generated and compiled once per thrift_library in the graph, so two targets of the same
rule that reach the same thrift_library share its classes. The classes of a library export those
of its deps, so code that uses a struct can use the types its fields name. The runtime of the
toolchain is not exported: code that uses its classes, such as TSerializer, depends on it itself.
No two libraries in the closure of a thrift_library, or of the deps of one java_thrift_library,
may generate the same Java file, which would put two classes with one name on the classpath, and
no include path may name two .thrift files of a closure: a validation action checks both, and
--norun_validations skips it.
""",
        attrs = {
            "_validator": attr.label(
                default = _VALIDATOR,
                cfg = "exec",
                providers = [JavaInfo],
            ),
            "deps": attr.label_list(
                providers = [ThriftInfo],
                aspects = [aspect],
                mandatory = True,
                allow_empty = False,
                doc = "The thrift_library targets to generate Java for.",
            ),
        },
        provides = [JavaInfo],
        toolchains = [_JAVA_TOOLCHAIN],
    )

default_java_thrift_aspect = _java_thrift_aspect(_DEFAULT_ASPECT_NAME, _THRIFT_TOOLCHAIN, _JAVA_THRIFT_TOOLCHAIN)

java_thrift_library = java_thrift_library_rule(default_java_thrift_aspect)

"""java_thrift_library: Java code for a graph of thrift_library targets."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@rules_java//java/common:java_common.bzl", "java_common")
load("@rules_java//java/common:java_info.bzl", "JavaInfo")
load("//thrift:providers.bzl", "ThriftInfo")
load(":providers.bzl", "JavaThriftInfo")

_THRIFT_TOOLCHAIN = Label("//thrift:toolchain_type")
_JAVA_THRIFT_TOOLCHAIN = Label("//java:toolchain_type")
_JAVA_TOOLCHAIN = "@bazel_tools//tools/jdk:toolchain_type"
_CLASS_PATH_VALIDATOR = Label("//java/private:validate_class_paths")
_DEFAULT_ASPECT_NAME = "java"
_ASPECT_NAME_CHARACTERS = "abcdefghijklmnopqrstuvwxyz0123456789_"

_JavaThriftNodeInfo = provider(
    doc = "What the aspect knows about the Java generated for a thrift_library and its closure.",
    fields = {
        "class_manifests": "depset[File]: for each thrift_library of the closure, a file with one line per generated Java file: its path in the source jar, a tab and the label of the library.",
        "java_thrift_toolchain_type": "Label: the java_thrift toolchain type of the aspect that generated them.",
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

def _srcjar_entry(file):
    if file.is_directory:
        return None
    return "%s=%s" % (file.tree_relative_path, file.path)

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

def _srcjar(ctx, trees):
    srcjar = ctx.actions.declare_file("%s/%s.srcjar" % (_output_dir(ctx), ctx.label.name))
    args = ctx.actions.args()
    args.add("c")
    args.add(srcjar)
    args.add("META-INF/rules_thrift/srcjar=%s" % ctx.file._srcjar_placeholder.path)
    args.add_all(trees, map_each = _srcjar_entry)
    ctx.actions.run(
        executable = ctx.executable._zipper,
        arguments = [args],
        inputs = trees + [ctx.file._srcjar_placeholder],
        outputs = [srcjar],
        mnemonic = "ThriftJavaSrcJar",
        progress_message = "Packing generated Java of %{label}",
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

def _validate_include_paths(ctx, java_thrift, info, sources):
    output = ctx.actions.declare_file("%s/%s.include_paths" % (_output_dir(ctx), ctx.label.name))
    output_arg = ctx.actions.args()
    output_arg.add(output)
    args = ctx.actions.args()
    args.use_param_file("%s", use_always = True)
    args.set_param_file_format("multiline")
    args.add_all(info.transitive_include_roots)
    args.add("--sources")
    args.add_all(sources, map_each = _pair_args)
    args.add("--headers")
    ctx.actions.run(
        executable = java_thrift.include_path_validator,
        arguments = [output_arg, args],
        outputs = [output],
        mnemonic = "ThriftJavaValidateIncludePaths",
        progress_message = "Checking include paths of %{label}",
    )
    return output

def _validate_class_paths(ctx, validator, output, owner, trees, manifests):
    output_arg = ctx.actions.args()
    output_arg.add(output)
    args = ctx.actions.args()
    args.use_param_file("%s", use_always = True)
    args.set_param_file_format("multiline")
    args.add(owner)
    args.add("--trees")
    args.add_all(trees, expand_directories = False)
    args.add("--manifests")
    args.add_all(manifests)
    ctx.actions.run(
        executable = validator,
        arguments = [output_arg, args],
        inputs = depset(trees, transitive = [manifests]),
        outputs = [output],
        mnemonic = "ThriftJavaValidateClassPaths",
        progress_message = "Checking generated Java classes of %{label}",
    )

def _java_thrift_aspect_impl(target, ctx):
    info = target[ThriftInfo]
    thrift_deps = _thrift_deps(target, ctx)
    thrift = ctx.toolchains[ctx.attr._thrift_toolchain_type.label].thrift
    java_thrift = ctx.toolchains[ctx.attr._java_thrift_toolchain_type.label].java_thrift

    trees = [_generate(ctx, thrift, java_thrift, info, src) for src in info.direct_sources]
    srcjar = _srcjar(ctx, trees)
    dep_java_infos = [dep[JavaThriftInfo].java_info for dep in thrift_deps]
    java_info = java_common.compile(
        ctx,
        source_jars = [srcjar],
        output = ctx.actions.declare_file("%s/lib%s.jar" % (_output_dir(ctx), ctx.label.name)),
        java_toolchain = ctx.toolchains[_JAVA_TOOLCHAIN].java,
        deps = dep_java_infos + [java_thrift.runtime],
        exports = dep_java_infos,
        javac_opts = java_thrift.javacopts,
    )

    sources = depset(
        [(src.path, str(target.label)) for src in info.direct_sources],
        transitive = [dep[_ThriftSourcesInfo].sources for dep in thrift_deps],
    )
    dep_manifests = depset(transitive = [dep[_JavaThriftNodeInfo].class_manifests for dep in thrift_deps])
    manifest = ctx.actions.declare_file("%s/%s.classes" % (_output_dir(ctx), ctx.label.name))
    _validate_class_paths(ctx, ctx.executable._class_path_validator, manifest, str(target.label), trees, dep_manifests)
    validations = [_validate_include_paths(ctx, java_thrift, info, sources), manifest]

    return [
        _ThriftSourcesInfo(sources = sources),
        _JavaThriftNodeInfo(
            class_manifests = depset([manifest], transitive = [dep_manifests]),
            java_thrift_toolchain_type = ctx.attr._java_thrift_toolchain_type.label,
        ),
        OutputGroupInfo(_validation = depset(validations)),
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
            "_class_path_validator": attr.label(
                default = _CLASS_PATH_VALIDATOR,
                executable = True,
                cfg = "exec",
            ),
            "_java_thrift_toolchain_type": attr.label(default = java_thrift_toolchain_type),
            "_srcjar_placeholder": attr.label(
                default = Label("//java/private:srcjar_placeholder"),
                allow_single_file = True,
            ),
            "_thrift_toolchain_type": attr.label(default = thrift_toolchain_type),
            "_zipper": attr.label(
                default = Label("@bazel_tools//tools/zip:zipper"),
                executable = True,
                cfg = "exec",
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

def _check_toolchain_type(ctx):
    expected = ctx.attr._java_thrift_toolchain_type.label
    for dep in ctx.attr.deps:
        actual = dep[_JavaThriftNodeInfo].java_thrift_toolchain_type
        if actual != expected:
            fail("%s was generated by an aspect for the java_thrift toolchain type %s, but this rule resolves %s: pass the same java_thrift_toolchain_type to java_thrift_aspect and java_thrift_library_rule." % (dep.label, actual, expected))

def _java_thrift_library_impl(ctx):
    _check_toolchain_type(ctx)
    validations = []
    if len(ctx.attr.deps) > 1:
        output = ctx.actions.declare_file("_java_thrift_library/%s.classes" % ctx.label.name)
        manifests = depset(transitive = [dep[_JavaThriftNodeInfo].class_manifests for dep in ctx.attr.deps])
        _validate_class_paths(ctx, ctx.executable._class_path_validator, output, "", [], manifests)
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

def java_thrift_library_rule(aspect, java_thrift_toolchain_type):
    """Returns a java_thrift_library rule that generates Java through the given aspect.

    Args:
        aspect: an aspect from java_thrift_aspect.
        java_thrift_toolchain_type: the java_thrift_toolchain_type passed to java_thrift_aspect,
            as a Label. The rule fails in analysis when a dep was generated with another type.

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
may generate the same Java file, which would put two classes with one name on the classpath: a
validation action checks it, and --norun_validations skips it.
""",
        attrs = {
            "_class_path_validator": attr.label(
                default = _CLASS_PATH_VALIDATOR,
                executable = True,
                cfg = "exec",
            ),
            "_java_thrift_toolchain_type": attr.label(default = java_thrift_toolchain_type),
            "deps": attr.label_list(
                providers = [ThriftInfo],
                aspects = [aspect],
                mandatory = True,
                allow_empty = False,
                doc = "The thrift_library targets to generate Java for.",
            ),
        },
        provides = [JavaInfo],
    )

default_java_thrift_aspect = _java_thrift_aspect(_DEFAULT_ASPECT_NAME, _THRIFT_TOOLCHAIN, _JAVA_THRIFT_TOOLCHAIN)

java_thrift_library = java_thrift_library_rule(default_java_thrift_aspect, _JAVA_THRIFT_TOOLCHAIN)

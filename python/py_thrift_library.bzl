"""py_thrift_library: provider-agnostic Python code and stub generation for thrift_library targets."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("//thrift:providers.bzl", "ThriftInfo")
load(":providers.bzl", "PyThriftInfo")

_THRIFT_TOOLCHAIN = Label("//thrift:toolchain_type")
_PY_THRIFT_TOOLCHAIN = Label("//python:toolchain_type")
_DEFAULT_ASPECT_NAME = "py"
_ASPECT_NAME_CHARACTERS = "abcdefghijklmnopqrstuvwxyz0123456789_"

_PyThriftMetaInfo = provider(
    doc = "Internal metadata carried by the Python thrift aspect for staging and toolchain checks.",
    fields = {
        "source_trees": "depset[tuple[File, str]]: (generated source directory, owning thrift_library label).",
        "stub_trees": "depset[tuple[File, str]]: (generated stub directory, owning thrift_library label).",
        "py_thrift_toolchain_type": "Label: the Python thrift toolchain type resolved by the aspect.",
    },
)

_ThriftSourcesInfo = provider(
    doc = "The .thrift files in the closure of a thrift target, to find ambiguous include paths.",
    fields = {
        "sources": "depset[tuple[str, str]]: (path of a .thrift file, label of the target whose direct_sources have it).",
        "include_roots": "depset[str]: transitive include roots.",
    },
)

def _pair_args(pair):
    return [pair[0], pair[1]]

def _tree_owner_args(pair):
    return [pair[0].path, pair[1]]

def aspect_name_error(name):
    """Returns why name cannot name a py_thrift_aspect, or empty string when it can.

    Args:
        name: the name passed to py_thrift_aspect.

    Returns:
        An error message, or "".
    """
    if not name or name.strip(_ASPECT_NAME_CHARACTERS):
        return "py_thrift_aspect name %r must match [a-z0-9_]+" % name
    if name == _DEFAULT_ASPECT_NAME:
        return "py_thrift_aspect name %r is reserved for default_py_thrift_aspect" % name
    return ""

def _output_dir(ctx):
    return "_py_thrift_" + ctx.attr._aspect_name

def _source_stem(info, src):
    rel = src.path if info.include_root == "." else paths.relativize(src.path, info.include_root)
    rel = paths.normalize(rel)
    if rel.startswith("../") or rel.startswith("/"):
        return paths.replace_extension(src.basename, "")
    return paths.replace_extension(rel, "")

def _run_compiler(ctx, thrift, info, generator, options, src, subdir, mnemonic, progress_label):
    stem = _source_stem(info, src)
    out_tree = ctx.actions.declare_directory("%s/%s/%s/%s" % (_output_dir(ctx), ctx.label.name, stem, subdir))
    args = ctx.actions.args()
    args.add_all(thrift.compiler_flags)
    args.add("--gen", "%s:%s" % (generator, ",".join(options)) if options else generator)
    args.add_all(info.transitive_include_roots, before_each = "-I")
    args.add("-out", out_tree.path)
    args.add(src)
    ctx.actions.run(
        executable = thrift.compiler,
        arguments = [args],
        inputs = depset(transitive = [info.transitive_sources, thrift.data]),
        outputs = [out_tree],
        env = thrift.env,
        mnemonic = mnemonic,
        progress_message = "%s from %%{label} %s" % (progress_label, src.short_path),
    )
    return out_tree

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
        if PyThriftInfo in dep:
            thrift_deps.append(dep)
        elif ThriftInfo in dep:
            fail("%s provides ThriftInfo but the Python aspect did not visit it: its rule must declare provides = [ThriftInfo]" % dep.label)
    return thrift_deps

def _validate_include_paths(ctx, validator, include_roots, sources, output_path):
    output = ctx.actions.declare_file(output_path)
    output_arg = ctx.actions.args()
    output_arg.add(output)
    args = ctx.actions.args()
    args.use_param_file("%s", use_always = True)
    args.set_param_file_format("multiline")
    args.add_all(include_roots)
    args.add("--sources")
    args.add_all(sources, map_each = _pair_args)
    args.add("--headers")
    ctx.actions.run(
        executable = validator,
        arguments = [output_arg, args],
        outputs = [output],
        mnemonic = "ThriftPyValidateIncludePaths",
        progress_message = "Checking include paths of %{label}",
    )
    return output

def _py_thrift_aspect_impl(target, ctx):
    info = target[ThriftInfo]
    thrift_deps = _thrift_deps(target, ctx)
    thrift = ctx.toolchains[ctx.attr._thrift_toolchain_type.label].thrift
    py_thrift = ctx.toolchains[ctx.attr._py_thrift_toolchain_type.label].py_thrift

    owner = str(target.label)
    direct_source_trees = []
    direct_stub_trees = []
    py_options = py_thrift.generator_options + info.generator_options.get(py_thrift.generator, [])
    pyi_options = py_thrift.pyi_generator_options + info.generator_options.get(py_thrift.pyi_generator, []) if py_thrift.pyi_generator else []

    for src in info.direct_sources:
        py_tree = _run_compiler(
            ctx,
            thrift,
            info,
            py_thrift.generator,
            py_options,
            src,
            "py",
            "ThriftPyGen",
            "Generating Python",
        )
        direct_source_trees.append(py_tree)
        if py_thrift.pyi_generator:
            pyi_tree = _run_compiler(
                ctx,
                thrift,
                info,
                py_thrift.pyi_generator,
                pyi_options,
                src,
                "pyi",
                "ThriftPyiGen",
                "Generating Python stubs",
            )
            direct_stub_trees.append(pyi_tree)

    generated_sources = depset(
        direct_source_trees,
        transitive = [dep[PyThriftInfo].generated_sources for dep in thrift_deps],
    )
    source_meta = depset(
        [(tree, owner) for tree in direct_source_trees],
        transitive = [dep[_PyThriftMetaInfo].source_trees for dep in thrift_deps],
    )
    if py_thrift.pyi_generator:
        generated_stubs = depset(
            direct_stub_trees,
            transitive = [dep[PyThriftInfo].generated_stubs for dep in thrift_deps],
        )
        stub_meta = depset(
            [(tree, owner) for tree in direct_stub_trees],
            transitive = [dep[_PyThriftMetaInfo].stub_trees for dep in thrift_deps],
        )
    else:
        generated_stubs = depset()
        stub_meta = source_meta

    sources = depset(
        [(src.path, owner) for src in info.direct_sources],
        transitive = [dep[_ThriftSourcesInfo].sources for dep in thrift_deps],
    )
    include_roots = depset(
        transitive = [info.transitive_include_roots] + [dep[_ThriftSourcesInfo].include_roots for dep in thrift_deps],
    )
    validation = _validate_include_paths(
        ctx,
        py_thrift.include_path_validator,
        include_roots,
        sources,
        "%s/%s.include_paths" % (_output_dir(ctx), ctx.label.name),
    )

    return [
        _PyThriftMetaInfo(
            source_trees = source_meta,
            stub_trees = stub_meta,
            py_thrift_toolchain_type = ctx.attr._py_thrift_toolchain_type.label,
        ),
        _ThriftSourcesInfo(
            sources = sources,
            include_roots = include_roots,
        ),
        OutputGroupInfo(_validation = depset([validation])),
        PyThriftInfo(
            generated_sources = generated_sources,
            generated_stubs = generated_stubs,
        ),
    ]

def _py_thrift_aspect(name, thrift_toolchain_type, py_thrift_toolchain_type):
    return aspect(
        implementation = _py_thrift_aspect_impl,
        doc = "Generates Python sources (and optional .pyi stubs) once per thrift_library reachable through deps, returning PyThriftInfo.",
        attr_aspects = ["deps"],
        attrs = {
            "_aspect_name": attr.string(default = name),
            "_py_thrift_toolchain_type": attr.label(default = py_thrift_toolchain_type),
            "_thrift_toolchain_type": attr.label(default = thrift_toolchain_type),
        },
        required_providers = [ThriftInfo],
        provides = [PyThriftInfo],
        toolchains = [str(thrift_toolchain_type), str(py_thrift_toolchain_type)],
    )

def py_thrift_aspect(name, thrift_toolchain_type = _THRIFT_TOOLCHAIN, py_thrift_toolchain_type = _PY_THRIFT_TOOLCHAIN):
    """Returns an aspect that generates Python code with the given toolchain types.

    Assign the result to a global in a .bzl file and pass it to make_py_thrift_library.
    Each aspect variant writes to _py_thrift_<name> in each package so one build can use
    multiple thrift compilers or generator configurations without action collisions.

    Args:
        name: the name of the variant, matching [a-z0-9_]+. "py" is reserved for
            default_py_thrift_aspect.
        thrift_toolchain_type: the toolchain type of the thrift compiler.
        py_thrift_toolchain_type: the toolchain type of the Python generator and stager.

    Returns:
        An aspect.
    """
    error = aspect_name_error(name)
    if error:
        fail(error)
    return _py_thrift_aspect(name, thrift_toolchain_type, py_thrift_toolchain_type)

def _check_toolchain_type(ctx):
    expected = ctx.attr._py_thrift_toolchain_type.label
    for dep in ctx.attr.deps:
        actual = dep[_PyThriftMetaInfo].py_thrift_toolchain_type
        if actual != expected:
            fail("%s was generated by an aspect for the py_thrift toolchain type %s, but this rule resolves %s: pass the same py_thrift_toolchain_type to py_thrift_aspect and py_thrift_stage_rule." % (dep.label, actual, expected))

def _stage_impl(ctx):
    _check_toolchain_type(ctx)
    toolchain = ctx.toolchains[ctx.attr._py_thrift_toolchain_type.label]
    if not toolchain:
        fail("no toolchain of type %s matches the execution platforms of %s" % (ctx.attr._py_thrift_toolchain_type.label, ctx.label))
    py_thrift = toolchain.py_thrift

    mode = ctx.attr.mode
    subdir = "pyi" if mode == "pyi" else "py"
    out_tree = ctx.actions.declare_directory("_py_thrift/%s/%s" % (ctx.attr.library_name, subdir))

    generated_sources = depset(transitive = [dep[PyThriftInfo].generated_sources for dep in ctx.attr.deps])
    generated_stubs = depset(transitive = [dep[PyThriftInfo].generated_stubs for dep in ctx.attr.deps])

    if mode == "py":
        tree_meta = depset(transitive = [dep[_PyThriftMetaInfo].source_trees for dep in ctx.attr.deps])
        inputs = generated_sources
        mnemonic = "ThriftPyStage"
        progress = "Staging Python sources for %{label}"
    elif mode == "pyi":
        tree_meta = depset(transitive = [dep[_PyThriftMetaInfo].stub_trees for dep in ctx.attr.deps])
        inputs = generated_stubs if py_thrift.pyi_generator else generated_sources
        mnemonic = "ThriftPyiStage"
        progress = "Staging Python stubs for %{label}"
    else:
        tree_meta = depset(transitive = [dep[_PyThriftMetaInfo].source_trees for dep in ctx.attr.deps] + [dep[_PyThriftMetaInfo].stub_trees for dep in ctx.attr.deps])
        inputs = depset(transitive = [generated_sources, generated_stubs])
        mnemonic = "ThriftPyStage"
        progress = "Staging Python sources and stubs for %{label}"

    fixed_args = ctx.actions.args()
    fixed_args.add(mode)
    fixed_args.add(py_thrift.init_file_policy)
    fixed_args.add(out_tree.path)

    param_args = ctx.actions.args()
    param_args.use_param_file("%s", use_always = True)
    param_args.set_param_file_format("multiline")
    param_args.add_all(tree_meta, map_each = _tree_owner_args)

    ctx.actions.run(
        executable = py_thrift.stager,
        arguments = [fixed_args, param_args],
        inputs = inputs,
        outputs = [out_tree],
        mnemonic = mnemonic,
        progress_message = progress,
    )

    py_thrift_info = PyThriftInfo(
        generated_sources = generated_sources,
        generated_stubs = generated_stubs,
    )

    if mode == "pyi":
        return [
            DefaultInfo(files = depset([out_tree])),
            py_thrift_info,
        ]

    providers = [
        DefaultInfo(
            files = depset([out_tree]),
            runfiles = ctx.runfiles(files = [out_tree]),
        ),
        py_thrift_info,
    ]
    if len(ctx.attr.deps) > 1:
        validation = _validate_include_paths(
            ctx,
            py_thrift.include_path_validator,
            depset(transitive = [dep[_ThriftSourcesInfo].include_roots for dep in ctx.attr.deps]),
            depset(transitive = [dep[_ThriftSourcesInfo].sources for dep in ctx.attr.deps]),
            "_py_thrift/%s.include_paths" % ctx.attr.library_name,
        )
        providers.append(OutputGroupInfo(_validation = depset([validation])))
    return providers

def py_thrift_stage_rule(aspect, py_thrift_toolchain_type):
    """Returns a staging rule that stages Python sources or stubs produced by aspect.

    Assign the result to a global in a .bzl file and pass it as stage_rule to
    make_py_thrift_library when using a custom py_thrift_aspect variant.

    Args:
        aspect: an aspect from py_thrift_aspect.
        py_thrift_toolchain_type: the py_thrift_toolchain_type passed to py_thrift_aspect,
            as a Label. The rule checks in analysis that each dep was visited by an aspect
            using the same toolchain type.

    Returns:
        A rule.
    """
    return rule(
        implementation = _stage_impl,
        doc = "Stages generated Python sources or .pyi stubs from thrift_library deps into a single directory artifact.",
        attrs = {
            "library_name": attr.string(
                mandatory = True,
                doc = "Name of the enclosing py_thrift_library, used to place the staged directory at _py_thrift/<library_name>/<py|pyi>.",
            ),
            "mode": attr.string(
                default = "py",
                values = ["py", "pyi", "inline"],
                doc = "Which generated files to stage: py (.py only), pyi (.pyi only), or inline (.py and .pyi together).",
            ),
            "deps": attr.label_list(
                providers = [ThriftInfo],
                aspects = [aspect],
                mandatory = True,
                allow_empty = False,
                doc = "The thrift_library targets whose generated Python files are staged.",
            ),
            "_py_thrift_toolchain_type": attr.label(default = py_thrift_toolchain_type),
        },
        provides = [PyThriftInfo],
        toolchains = [config_common.toolchain_type(str(py_thrift_toolchain_type), mandatory = False)],
    )

default_py_thrift_aspect = _py_thrift_aspect(_DEFAULT_ASPECT_NAME, _THRIFT_TOOLCHAIN, _PY_THRIFT_TOOLCHAIN)

default_py_thrift_stage = py_thrift_stage_rule(default_py_thrift_aspect, _PY_THRIFT_TOOLCHAIN)

def make_py_thrift_library(
        *,
        py_library,
        stage_rule = default_py_thrift_stage,
        runtime = [],
        pyi_srcs_attr = "pyi_srcs",
        type_deps_attr = "pyi_deps"):
    """Returns a py_thrift_library macro bound to the caller's py_library rule.

    Thrift compilation runs once per thrift_library via the aspect attached to stage_rule,
    and the staged directory artifact(s) are handed to py_library via DefaultInfo without
    referencing any Python ruleset provider or using OutputGroupInfo for .pyi stubs.

    When type_deps_attr is set (default "pyi_deps"; also supports "type_deps" or any other
    type-only dependency attribute name), .py runtime sources and .pyi type stubs are staged
    into separate directories (_py_thrift/<name>/py and _py_thrift/<name>/pyi). The stub tree
    is wrapped in a private py_library using pyi_srcs_attr and attached to the main py_library
    via type_deps_attr so type checkers see the stub import root while runtime sys.path and
    runfiles stay free of .pyi files.

    When type_deps_attr is None, .py and .pyi files are staged together in one PEP 561 inline
    tree passed to py_library(srcs = ...). This works with any minimal custom py_library that
    accepts (name, srcs, imports, deps, data), at the cost of including .pyi files in runtime
    runfiles.

    Args:
        py_library: the consumer's py_library rule or macro.
        stage_rule: a staging rule from py_thrift_stage_rule (defaults to default_py_thrift_stage).
        runtime: list of Python runtime library targets passed to py_library(deps = ...).
        pyi_srcs_attr: attribute name on the private stub py_library that receives the staged
            .pyi tree (for example "pyi_srcs" or "srcs"). Ignored when type_deps_attr is None.
        type_deps_attr: attribute name on py_library for type-checking-only dependencies
            (for example "pyi_deps" or "type_deps"), or None for PEP 561 inline staging in srcs.

    Returns:
        A py_thrift_library(name, deps, data = [], visibility = None, tags = [], **kwargs) macro.
    """
    if type_deps_attr != None:
        if type(type_deps_attr) != "string" or not type_deps_attr:
            fail("make_py_thrift_library: type_deps_attr must be a non-empty string or None, got %r" % (type_deps_attr,))
        if type(pyi_srcs_attr) != "string" or not pyi_srcs_attr:
            fail("make_py_thrift_library: pyi_srcs_attr must be a non-empty string when type_deps_attr is set, got %r" % (pyi_srcs_attr,))

    runtime_deps = list(runtime)
    reserved = {
        "srcs": True,
        "imports": True,
        "pyi_srcs": True,
        "pyi_deps": True,
        "type_deps": True,
    }
    if type_deps_attr != None:
        reserved[type_deps_attr] = True
        reserved[pyi_srcs_attr] = True

    def py_thrift_library(name, deps, data = [], visibility = None, tags = [], **kwargs):
        if not deps:
            fail("py_thrift_library(%r): deps must be a non-empty list of thrift_library targets" % name)
        for key in kwargs:
            if key in reserved:
                fail("py_thrift_library(%r): attribute %r is managed by py_thrift_library" % (name, key))

        helper_kwargs = {}
        if "testonly" in kwargs:
            helper_kwargs["testonly"] = kwargs["testonly"]
        if "target_compatible_with" in kwargs:
            helper_kwargs["target_compatible_with"] = kwargs["target_compatible_with"]

        py_stage_name = "_" + name + "_py"
        if type_deps_attr != None:
            pyi_stage_name = "_" + name + "_pyi"
            pyi_lib_name = "_" + name + "_pyi_lib"
            stage_rule(
                name = py_stage_name,
                library_name = name,
                mode = "py",
                deps = deps,
                tags = tags,
                visibility = ["//visibility:private"],
                **helper_kwargs
            )
            stage_rule(
                name = pyi_stage_name,
                library_name = name,
                mode = "pyi",
                deps = deps,
                tags = tags,
                visibility = ["//visibility:private"],
                **helper_kwargs
            )
            pyi_lib_kwargs = dict(helper_kwargs)
            pyi_lib_kwargs[pyi_srcs_attr] = [":" + pyi_stage_name]
            py_library(
                name = pyi_lib_name,
                imports = ["_py_thrift/" + name + "/pyi"],
                tags = tags,
                visibility = ["//visibility:private"],
                **pyi_lib_kwargs
            )
            lib_kwargs = dict(kwargs)
            lib_kwargs[type_deps_attr] = [":" + pyi_lib_name]
            py_library(
                name = name,
                srcs = [":" + py_stage_name],
                imports = ["_py_thrift/" + name + "/py"],
                deps = list(runtime_deps),
                data = data,
                visibility = visibility,
                tags = tags,
                **lib_kwargs
            )
        else:
            stage_rule(
                name = py_stage_name,
                library_name = name,
                mode = "inline",
                deps = deps,
                tags = tags,
                visibility = ["//visibility:private"],
                **helper_kwargs
            )
            py_library(
                name = name,
                srcs = [":" + py_stage_name],
                imports = ["_py_thrift/" + name + "/py"],
                deps = list(runtime_deps),
                data = data,
                visibility = visibility,
                tags = tags,
                **kwargs
            )

    return py_thrift_library

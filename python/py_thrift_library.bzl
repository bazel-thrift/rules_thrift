"""py_thrift_library: provider-agnostic Python code and stub generation for thrift_library targets."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("//thrift:providers.bzl", "ThriftInfo")
load(":providers.bzl", "PyThriftInfo")

_THRIFT_TOOLCHAIN = Label("//thrift:toolchain_type")
_PY_THRIFT_TOOLCHAIN = Label("//python:toolchain_type")
_DEFAULT_ASPECT_NAME = "py"
_ASPECT_NAME_CHARACTERS = "abcdefghijklmnopqrstuvwxyz0123456789_"

_PyThriftMetaInfo = provider(
    doc = "Internal per-node staging outputs and metadata carried by the Python thrift aspect.",
    fields = {
        "aspect_name": "str: aspect variant name used to build output paths.",
        "direct_label": "Label: canonical label of the thrift_library target visited by the aspect.",
        "direct_py_tree": "File: staged .py directory for this thrift_library only.",
        "direct_py_manifest": "File: sorted module path manifest for direct_py_tree.",
        "direct_pyi_tree": "File: staged .pyi directory for this thrift_library only.",
        "direct_pyi_manifest": "File: sorted module path manifest for direct_pyi_tree.",
        "direct_inline_tree": "File: staged inline .py+.pyi directory for this thrift_library only.",
        "direct_inline_manifest": "File: sorted module path manifest for direct_inline_tree.",
        "transitive_nodes": "depset[str]: canonical labels of this thrift_library and its transitive thrift_library deps.",
        "py_thrift_toolchain_type": "Label: the Python thrift toolchain type resolved by the aspect.",
    },
)

_PyThriftNodeInfo = provider(
    doc = "Internal coverage and manifest metadata emitted by a py_thrift_library bridge target.",
    fields = {
        "nodes": "depset[str]: thrift_library labels covered by this py_thrift_library and its deps.",
        "manifest_files": "depset[File]: runtime manifest files in the closure.",
        "manifest_entries": "depset[tuple[File, str]]: (runtime manifest file, owning thrift_library label).",
    },
)

_PyThriftDepInfo = provider(
    doc = "Internal metadata propagated across py_library deps without referencing any Python ruleset provider.",
    fields = {
        "nodes": "depset[str]: thrift_library labels covered by reachable py_thrift_library targets.",
        "manifest_files": "depset[File]: reachable runtime manifest files.",
        "manifest_entries": "depset[tuple[File, str]]: reachable (runtime manifest file, owning label).",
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

def _file_owner_args(pair):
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
    out_tree = ctx.actions.declare_directory("%s/%s/gen/%s/%s" % (_output_dir(ctx), ctx.label.name, stem, subdir))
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

def _stage_direct(ctx, py_thrift, mode, raw_trees, owner, subdir, mnemonic, progress):
    out_tree = ctx.actions.declare_directory("%s/%s/%s" % (_output_dir(ctx), ctx.label.name, subdir))
    manifest = ctx.actions.declare_file("%s/%s/%s.manifest" % (_output_dir(ctx), ctx.label.name, subdir))

    fixed_args = ctx.actions.args()
    fixed_args.add("stage")
    fixed_args.add(mode)
    fixed_args.add(py_thrift.init_file_policy)
    fixed_args.add(out_tree.path)
    fixed_args.add(manifest)

    param_args = ctx.actions.args()
    param_args.use_param_file("%s", use_always = True)
    param_args.set_param_file_format("multiline")
    param_args.add_all([(tree, owner) for tree in raw_trees], map_each = _file_owner_args)

    ctx.actions.run(
        executable = py_thrift.stager,
        arguments = [fixed_args, param_args],
        inputs = raw_trees,
        outputs = [out_tree, manifest],
        mnemonic = mnemonic,
        progress_message = progress,
    )
    return out_tree, manifest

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

    direct_py_tree, direct_py_manifest = _stage_direct(
        ctx,
        py_thrift,
        "py",
        direct_source_trees,
        owner,
        "py",
        "ThriftPyStage",
        "Staging Python sources for %{label}",
    )
    pyi_stage_inputs = direct_stub_trees if py_thrift.pyi_generator else direct_source_trees
    direct_pyi_tree, direct_pyi_manifest = _stage_direct(
        ctx,
        py_thrift,
        "pyi",
        pyi_stage_inputs,
        owner,
        "pyi",
        "ThriftPyiStage",
        "Staging Python stubs for %{label}",
    )
    inline_stage_inputs = direct_source_trees + direct_stub_trees
    direct_inline_tree, direct_inline_manifest = _stage_direct(
        ctx,
        py_thrift,
        "inline",
        inline_stage_inputs,
        owner,
        "inline",
        "ThriftPyInlineStage",
        "Staging Python sources and stubs for %{label}",
    )

    generated_sources = depset(
        direct_source_trees,
        transitive = [dep[PyThriftInfo].generated_sources for dep in thrift_deps],
    )
    if py_thrift.pyi_generator:
        generated_stubs = depset(
            direct_stub_trees,
            transitive = [dep[PyThriftInfo].generated_stubs for dep in thrift_deps],
        )
    else:
        generated_stubs = depset()
    staged_sources = depset(
        [direct_py_tree],
        transitive = [dep[PyThriftInfo].staged_sources for dep in thrift_deps],
    )
    staged_stubs = depset(
        [direct_pyi_tree],
        transitive = [dep[PyThriftInfo].staged_stubs for dep in thrift_deps],
    )
    transitive_nodes = depset(
        [owner],
        transitive = [dep[_PyThriftMetaInfo].transitive_nodes for dep in thrift_deps],
    )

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
            aspect_name = ctx.attr._aspect_name,
            direct_label = target.label,
            direct_py_tree = direct_py_tree,
            direct_py_manifest = direct_py_manifest,
            direct_pyi_tree = direct_pyi_tree,
            direct_pyi_manifest = direct_pyi_manifest,
            direct_inline_tree = direct_inline_tree,
            direct_inline_manifest = direct_inline_manifest,
            transitive_nodes = transitive_nodes,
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
            staged_sources = staged_sources,
            staged_stubs = staged_stubs,
        ),
    ]

def _py_thrift_aspect(name, thrift_toolchain_type, py_thrift_toolchain_type):
    return aspect(
        implementation = _py_thrift_aspect_impl,
        doc = "Generates and stages Python sources (and optional .pyi stubs) once per thrift_library reachable through deps, returning PyThriftInfo.",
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
    """Returns an aspect that generates and stages Python code with the given toolchain types.

    Assign the result to a global in a .bzl file and pass it to py_thrift_sources_rule.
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

def _py_thrift_dep_aspect_impl(target, ctx):
    nodes = []
    manifest_files = []
    manifest_entries = []
    if _PyThriftNodeInfo in target:
        info = target[_PyThriftNodeInfo]
        nodes.append(info.nodes)
        manifest_files.append(info.manifest_files)
        manifest_entries.append(info.manifest_entries)
    for attr_name in ("srcs", "deps"):
        attr_val = getattr(ctx.rule.attr, attr_name, None)
        if type(attr_val) != "list":
            continue
        for dep in attr_val:
            if _PyThriftDepInfo in dep:
                info = dep[_PyThriftDepInfo]
                nodes.append(info.nodes)
                manifest_files.append(info.manifest_files)
                manifest_entries.append(info.manifest_entries)
    return [_PyThriftDepInfo(
        nodes = depset(transitive = nodes),
        manifest_files = depset(transitive = manifest_files),
        manifest_entries = depset(transitive = manifest_entries),
    )]

_py_thrift_dep_aspect = aspect(
    implementation = _py_thrift_dep_aspect_impl,
    attr_aspects = ["srcs", "deps"],
)

def _validate_closure(ctx, stager, subject, required_nodes, provided_nodes, manifest_files, manifest_entries, output_path):
    output = ctx.actions.declare_file(output_path)
    fixed_args = ctx.actions.args()
    fixed_args.add("validate")
    fixed_args.add(output)

    param_args = ctx.actions.args()
    param_args.use_param_file("%s", use_always = True)
    param_args.set_param_file_format("multiline")
    param_args.add("--subject", subject)
    param_args.add("--required")
    param_args.add_all(required_nodes)
    param_args.add("--provided")
    param_args.add_all(provided_nodes)
    param_args.add("--manifests")
    param_args.add_all(manifest_entries, map_each = _file_owner_args)

    ctx.actions.run(
        executable = stager,
        arguments = [fixed_args, param_args],
        inputs = manifest_files,
        outputs = [output],
        mnemonic = "ThriftPyValidate",
        progress_message = "Validating Python thrift closure of %{label}",
    )
    return output

def _sources_impl(ctx):
    thrift_target = ctx.attr.thrift
    meta = thrift_target[_PyThriftMetaInfo]
    expected_toolchain = ctx.attr._py_thrift_toolchain_type.label
    if meta.py_thrift_toolchain_type != expected_toolchain:
        fail("%s was generated by an aspect for the py_thrift toolchain type %s, but this rule resolves %s: pass the same py_thrift_toolchain_type to py_thrift_aspect and py_thrift_sources_rule." % (
            thrift_target.label,
            meta.py_thrift_toolchain_type,
            expected_toolchain,
        ))
    if meta.aspect_name != ctx.attr.aspect_name:
        fail("py_thrift_library(%r): aspect_name %r does not match aspect variant %r; pass aspect_name = %r to make_py_thrift_library." % (
            ctx.attr.library_name,
            ctx.attr.aspect_name,
            meta.aspect_name,
            meta.aspect_name,
        ))

    if not ctx.attr.copy_direct:
        if (
            meta.direct_label.repo_name != ctx.label.repo_name or
            meta.direct_label.package != ctx.attr.expected_thrift_package or
            meta.direct_label.name != ctx.attr.expected_thrift_name
        ):
            fail("py_thrift_library(%r): thrift label %s resolved to %s (for example via alias); pass %s directly so imports resolve without copying." % (
                ctx.attr.library_name,
                ctx.attr.expected_thrift_raw,
                meta.direct_label,
                meta.direct_label,
            ))

    toolchain = ctx.toolchains[expected_toolchain]
    if not toolchain:
        fail("no toolchain of type %s matches the execution platforms of %s" % (expected_toolchain, ctx.label))
    py_thrift = toolchain.py_thrift

    mode = ctx.attr.mode
    if mode == "py":
        direct_tree = meta.direct_py_tree
        subdir = "py"
        copy_mnemonic = "ThriftPyCopyDirect"
    elif mode == "pyi":
        direct_tree = meta.direct_pyi_tree
        subdir = "pyi"
        copy_mnemonic = "ThriftPyiCopyDirect"
    else:
        direct_tree = meta.direct_inline_tree
        subdir = "inline"
        copy_mnemonic = "ThriftPyCopyDirect"

    if ctx.attr.copy_direct:
        out_tree = ctx.actions.declare_directory("_py_thrift/%s/%s" % (ctx.attr.library_name, subdir))
        copy_args = ctx.actions.args()
        copy_args.add("copy")
        copy_args.add(direct_tree.path)
        copy_args.add(out_tree.path)
        ctx.actions.run(
            executable = py_thrift.stager,
            arguments = [copy_args],
            inputs = [direct_tree],
            outputs = [out_tree],
            mnemonic = copy_mnemonic,
            progress_message = "Copying direct Python thrift tree for %{label}",
        )
    else:
        out_tree = direct_tree

    if mode == "pyi":
        return [
            DefaultInfo(files = depset([out_tree])),
            thrift_target[PyThriftInfo],
        ]

    owner = str(meta.direct_label)
    dep_infos = [dep[_PyThriftDepInfo] for dep in ctx.attr.py_deps]
    provided_nodes = depset(
        [owner],
        transitive = [info.nodes for info in dep_infos],
    )
    direct_manifest = meta.direct_inline_manifest if mode == "inline" else meta.direct_py_manifest
    manifest_files = depset(
        [direct_manifest],
        transitive = [info.manifest_files for info in dep_infos],
    )
    manifest_entries = depset(
        [(direct_manifest, owner)],
        transitive = [info.manifest_entries for info in dep_infos],
    )

    subject = str(ctx.label.same_package_label(ctx.attr.library_name))
    validation = _validate_closure(
        ctx,
        py_thrift.stager,
        subject,
        meta.transitive_nodes,
        provided_nodes,
        manifest_files,
        manifest_entries,
        "_py_thrift/%s.py.validated" % ctx.attr.library_name,
    )
    return [
        DefaultInfo(
            files = depset([out_tree]),
            runfiles = ctx.runfiles(files = [out_tree]),
        ),
        OutputGroupInfo(_validation = depset([validation])),
        _PyThriftNodeInfo(
            nodes = provided_nodes,
            manifest_files = manifest_files,
            manifest_entries = manifest_entries,
        ),
        thrift_target[PyThriftInfo],
    ]

def py_thrift_sources_rule(aspect, py_thrift_toolchain_type):
    """Returns a bridge rule that exposes one thrift_library's per-node staged Python tree.

    Assign the result to a global in a .bzl file and pass it as sources_rule (with the matching
    aspect_name) to make_py_thrift_library when using a custom py_thrift_aspect variant.

    Args:
        aspect: an aspect from py_thrift_aspect.
        py_thrift_toolchain_type: the py_thrift_toolchain_type passed to py_thrift_aspect,
            as a Label. The rule checks in analysis that thrift was visited by an aspect using
            the same toolchain type.

    Returns:
        A rule.
    """
    return rule(
        implementation = _sources_impl,
        doc = "Exposes one thrift_library's per-node staged Python sources or .pyi stubs and validates dependency coverage and cross-tree collisions.",
        attrs = {
            "library_name": attr.string(
                mandatory = True,
                doc = "Name of the enclosing py_thrift_library target.",
            ),
            "mode": attr.string(
                default = "py",
                values = ["py", "pyi", "inline"],
                doc = "Which per-node staged tree to expose: py (.py only), pyi (.pyi only), or inline (.py and .pyi together).",
            ),
            "aspect_name": attr.string(
                default = _DEFAULT_ASPECT_NAME,
                doc = "Variant name of the py_thrift_aspect, verified in analysis.",
            ),
            "thrift": attr.label(
                providers = [ThriftInfo],
                aspects = [aspect],
                mandatory = True,
                doc = "The thrift_library target wrapped by this py_thrift_library.",
            ),
            "py_deps": attr.label_list(
                aspects = [_py_thrift_dep_aspect],
                doc = "The py_thrift_library or py_library deps of the enclosing py_thrift_library, inspected for coverage and cross-tree collision validation.",
            ),
            "copy_direct": attr.bool(
                default = False,
                doc = "When true (external-repo thrift_library fallback), copies only this node's direct staged tree into the local package.",
            ),
            "expected_thrift_package": attr.string(
                default = "",
                doc = "Package of thrift computed at loading time for alias mismatch detection.",
            ),
            "expected_thrift_name": attr.string(
                default = "",
                doc = "Target name of thrift computed at loading time for alias mismatch detection.",
            ),
            "expected_thrift_raw": attr.string(
                default = "",
                doc = "Original thrift label string passed to py_thrift_library, for diagnostics.",
            ),
            "_py_thrift_toolchain_type": attr.label(default = py_thrift_toolchain_type),
        },
        provides = [PyThriftInfo],
        toolchains = [config_common.toolchain_type(str(py_thrift_toolchain_type), mandatory = False)],
    )

default_py_thrift_aspect = _py_thrift_aspect(_DEFAULT_ASPECT_NAME, _THRIFT_TOOLCHAIN, _PY_THRIFT_TOOLCHAIN)

default_py_thrift_sources = py_thrift_sources_rule(default_py_thrift_aspect, _PY_THRIFT_TOOLCHAIN)

def _same_repo_import_path(cur_pkg, thrift_pkg, aspect_name, thrift_name, subdir):
    tree_rel = paths.join(thrift_pkg, "_py_thrift_" + aspect_name, thrift_name, subdir)
    if thrift_pkg == cur_pkg:
        return "_py_thrift_%s/%s/%s" % (aspect_name, thrift_name, subdir)
    if not cur_pkg:
        return tree_rel
    up = "/".join([".."] * len(cur_pkg.split("/")))
    return up + "/" + tree_rel

def _combine_deps(deps, runtime_deps):
    if not runtime_deps:
        return deps
    if type(deps) != "list":
        return deps + list(runtime_deps)
    result = list(deps)
    seen = {}
    for dep in result:
        seen[str(native.package_relative_label(dep))] = True
    for rt in runtime_deps:
        key = str(native.package_relative_label(rt))
        if key not in seen:
            seen[key] = True
            result.append(rt)
    return result

def make_py_thrift_library(
        *,
        py_library,
        sources_rule = default_py_thrift_sources,
        aspect_name = _DEFAULT_ASPECT_NAME,
        runtime = [],
        pyi_srcs_attr = "pyi_srcs",
        type_deps_attr = "pyi_deps"):
    """Returns a py_thrift_library macro bound to the caller's py_library rule.

    Each py_thrift_library wraps one thrift_library 1:1 and mirrors its dependencies through deps
    (analogous to py_proto_library / go_proto_library). Thrift code generation and per-node staging
    run once per thrift_library inside py_thrift_aspect. For thrift_library targets in the same
    repository, py_thrift_library forwards the aspect's staged directory directly with zero copies
    and sets imports to that directory; the consumer's py_library composes transitive trees and
    type-checking stubs through deps without rules_thrift referencing any Python ruleset provider.

    When wrapping a thrift_library from an external repository that does not define its own
    py_thrift_library, the bridge falls back to an O(1) copy of only that single direct node's
    staged tree into the local package so imports stay within the workspace root.

    A _validation action (ThriftPyValidate) reads per-node module manifests across deps to fail the
    build on cross-tree module collisions or missing py_thrift_library deps. Validation covers the
    closure of each py_thrift_library and not unrelated py_thrift_library targets joined only at an
    arbitrary downstream consumer such as py_test or py_binary.

    When type_deps_attr is set (default "pyi_deps"; also supports "type_deps"), .py runtime sources
    and .pyi type stubs are staged into separate per-node directories. The stub tree is wrapped in
    a private py_library using pyi_srcs_attr and attached via type_deps_attr so type checkers see
    the stub import root while runtime sys.path and runfiles stay free of .pyi files.

    When type_deps_attr is None, .py and .pyi files are staged together in one PEP 561 inline tree
    passed to py_library(srcs = ...).

    Args:
        py_library: the consumer's py_library rule or macro.
        sources_rule: a bridge rule from py_thrift_sources_rule (defaults to default_py_thrift_sources).
        aspect_name: variant name of the py_thrift_aspect bound to sources_rule (defaults to "py").
        runtime: list of Python runtime library targets passed to py_library(deps = ...).
        pyi_srcs_attr: attribute name on the private stub py_library that receives the staged
            .pyi tree (for example "pyi_srcs" or "srcs"). Ignored when type_deps_attr is None.
        type_deps_attr: attribute name on py_library for type-checking-only dependencies
            (for example "pyi_deps" or "type_deps"), or None for PEP 561 inline staging in srcs.

    Returns:
        A py_thrift_library(name, thrift, deps = [], data = [], visibility = None, tags = [], **kwargs) macro.
    """
    if aspect_name != _DEFAULT_ASPECT_NAME:
        error = aspect_name_error(aspect_name)
        if error:
            fail("make_py_thrift_library: " + error)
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

    def py_thrift_library(name, thrift, deps = [], data = [], visibility = None, tags = [], **kwargs):
        if not thrift or type(thrift) not in ("string", "Label"):
            fail("py_thrift_library(%r): thrift must be a single thrift_library label" % name)
        for key in kwargs:
            if key in reserved:
                fail("py_thrift_library(%r): attribute %r is managed by py_thrift_library" % (name, key))

        current_label = native.package_relative_label(":" + name)
        thrift_label = native.package_relative_label(thrift)
        same_repo = thrift_label.repo_name == current_label.repo_name
        copy_direct = not same_repo

        helper_kwargs = {}
        if "testonly" in kwargs:
            helper_kwargs["testonly"] = kwargs["testonly"]
        if "target_compatible_with" in kwargs:
            helper_kwargs["target_compatible_with"] = kwargs["target_compatible_with"]

        bridge_common = dict(
            library_name = name,
            aspect_name = aspect_name,
            thrift = thrift,
            py_deps = deps,
            copy_direct = copy_direct,
            expected_thrift_package = thrift_label.package,
            expected_thrift_name = thrift_label.name,
            expected_thrift_raw = str(thrift),
            tags = tags,
            visibility = ["//visibility:private"],
            **helper_kwargs,
        )
        combined_deps = _combine_deps(deps, runtime_deps)

        py_sources_name = "_" + name + "_py"
        if type_deps_attr != None:
            pyi_sources_name = "_" + name + "_pyi"
            pyi_lib_name = "_" + name + "_pyi_lib"
            if same_repo:
                py_import = _same_repo_import_path(current_label.package, thrift_label.package, aspect_name, thrift_label.name, "py")
                pyi_import = _same_repo_import_path(current_label.package, thrift_label.package, aspect_name, thrift_label.name, "pyi")
            else:
                py_import = "_py_thrift/" + name + "/py"
                pyi_import = "_py_thrift/" + name + "/pyi"

            sources_rule(
                name = py_sources_name,
                mode = "py",
                **bridge_common,
            )
            sources_rule(
                name = pyi_sources_name,
                mode = "pyi",
                **bridge_common,
            )
            pyi_lib_kwargs = dict(helper_kwargs)
            pyi_lib_kwargs[pyi_srcs_attr] = [":" + pyi_sources_name]
            py_library(
                name = pyi_lib_name,
                imports = [pyi_import],
                tags = tags,
                visibility = ["//visibility:private"],
                **pyi_lib_kwargs,
            )
            lib_kwargs = dict(kwargs)
            lib_kwargs[type_deps_attr] = [":" + pyi_lib_name]
            py_library(
                name = name,
                srcs = [":" + py_sources_name],
                imports = [py_import],
                deps = combined_deps,
                data = data,
                visibility = visibility,
                tags = tags,
                **lib_kwargs,
            )
        else:
            if same_repo:
                inline_import = _same_repo_import_path(current_label.package, thrift_label.package, aspect_name, thrift_label.name, "inline")
            else:
                inline_import = "_py_thrift/" + name + "/inline"

            sources_rule(
                name = py_sources_name,
                mode = "inline",
                **bridge_common,
            )
            py_library(
                name = name,
                srcs = [":" + py_sources_name],
                imports = [inline_import],
                deps = combined_deps,
                data = data,
                visibility = visibility,
                tags = tags,
                **kwargs,
            )

    return py_thrift_library

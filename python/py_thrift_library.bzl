"""py_thrift_library: provider-agnostic Python code and stub generation for thrift_library targets."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("//thrift:providers.bzl", "ThriftInfo")
load(":providers.bzl", "PyThriftInfo")

_THRIFT_TOOLCHAIN = Label("//thrift:toolchain_type")
_PY_THRIFT_TOOLCHAIN = Label("//python:toolchain_type")
_DEFAULT_STAGER = Label("//python/private:stage_py_thrift")
_DEFAULT_ASPECT_NAME = "py"
_ASPECT_NAME_CHARACTERS = "abcdefghijklmnopqrstuvwxyz0123456789_"

_PyThriftMetaInfo = provider(
    doc = "Internal per-node staged outputs and metadata carried by the Python thrift aspect.",
    fields = {
        "aspect_name": "str: aspect variant name used to build output paths.",
        "direct_deps": "list[str]: canonical labels of direct thrift_library deps of this target.",
        "direct_inline_manifest": "File: sorted module path manifest for direct_inline_tree.",
        "direct_inline_tree": "File: staged inline .py+.pyi directory for this thrift_library only.",
        "direct_label": "Label: canonical label of the thrift_library target visited by the aspect.",
        "direct_py_manifest": "File: sorted module path manifest for direct_py_tree.",
        "direct_py_tree": "File: staged .py directory for this thrift_library only.",
        "direct_pyi_manifest": "File: sorted module path manifest for direct_pyi_tree.",
        "direct_pyi_tree": "File: staged .pyi directory for this thrift_library only.",
        "py_thrift_toolchain_type": "Label: the Python thrift toolchain type resolved by the aspect.",
    },
)

_PyThriftNodeInfo = provider(
    doc = "Internal closure summary emitted by a py_thrift_library bridge target.",
    fields = {
        "closure_file": "File: validated closure summary listing covered nodes and modules.",
    },
)

_PyThriftDepInfo = provider(
    doc = "Internal boundary closure metadata propagated across py_library deps without referencing any Python ruleset provider.",
    fields = {
        "closures": "depset[File]: nearest-boundary closure files reachable through deps.",
        "has_closures": "bool: whether closures is non-empty.",
    },
)

_PyThriftClosureAspectInfo = provider(
    doc = "Internal boundary closure and validation metadata propagated by py_thrift_closure_aspect.",
    fields = {
        "closures": "depset[File]: nearest-boundary closure files reachable through deps.",
        "has_closures": "bool: whether closures is non-empty.",
        "validations": "depset[File]: closure validation outputs from merged targets in the subgraph.",
    },
)

_ThriftSourcesInfo = provider(
    doc = "The .thrift files in the closure of a thrift target, to find ambiguous include paths.",
    fields = {
        "sources": "depset[tuple[str, str]]: (path of a .thrift file, label of the target whose direct_sources have it).",
    },
)

def _pair_args(pair):
    return [pair[0], pair[1]]

def _gen_spec(generator, options):
    return "%s:%s" % (generator, ",".join(options)) if options else generator

def format_label(label):
    """Formats a Label without a leading @// or @@// for main-repo targets.

    Args:
        label: a Bazel Label.

    Returns:
        A canonical label string without a redundant main-repo prefix.
    """
    if not label.repo_name:
        return "//%s:%s" % (label.package, label.name)
    return str(label)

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

def _compile_and_stage(
        ctx,
        thrift,
        py_thrift,
        info,
        owner,
        mnemonic,
        progress,
        py_gen = "",
        pyi_gen = "",
        py_out = None,
        pyi_out = None,
        inline_out = None):
    subcmd = ctx.actions.args()
    subcmd.add("compile-stage")

    param_args = ctx.actions.args()
    param_args.use_param_file("%s", use_always = True)
    param_args.set_param_file_format("multiline")
    param_args.add("--compiler", thrift.compiler.executable)
    param_args.add("--owner", owner)
    param_args.add("--init-policy", py_thrift.init_file_policy)
    if py_gen:
        param_args.add("--py-gen", py_gen)
    if pyi_gen:
        param_args.add("--pyi-gen", pyi_gen)

    outputs = []
    if py_out:
        param_args.add("--py-out", py_out[0].path)
        param_args.add(py_out[1])
        outputs.extend([py_out[0], py_out[1]])
    if pyi_out:
        param_args.add("--pyi-out", pyi_out[0].path)
        param_args.add(pyi_out[1])
        outputs.extend([pyi_out[0], pyi_out[1]])
    if inline_out:
        param_args.add("--inline-out", inline_out[0].path)
        param_args.add(inline_out[1])
        outputs.extend([inline_out[0], inline_out[1]])

    if thrift.compiler_flags:
        param_args.add("--compiler-flags")
        param_args.add_all(thrift.compiler_flags)
    param_args.add("--include-roots")
    param_args.add_all(info.transitive_include_roots)
    param_args.add("--sources")
    param_args.add_all(info.direct_sources)

    ctx.actions.run(
        executable = py_thrift.stager,
        tools = [thrift.compiler],
        arguments = [subcmd, param_args],
        inputs = depset(transitive = [info.transitive_sources, thrift.data]),
        outputs = outputs,
        env = thrift.env,
        mnemonic = mnemonic,
        progress_message = progress,
    )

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

    owner = format_label(target.label)
    out_prefix = "%s/%s" % (_output_dir(ctx), ctx.label.name)
    py_options = py_thrift.generator_options + info.generator_options.get(py_thrift.generator, [])
    py_gen_spec = _gen_spec(py_thrift.generator, py_options)
    pyi_options = py_thrift.pyi_generator_options + info.generator_options.get(py_thrift.pyi_generator, []) if py_thrift.pyi_generator else []
    pyi_gen_spec = _gen_spec(py_thrift.pyi_generator, pyi_options) if py_thrift.pyi_generator else ""

    direct_py_tree = ctx.actions.declare_directory("%s/py" % out_prefix)
    direct_py_manifest = ctx.actions.declare_file("%s/py.manifest" % out_prefix)
    direct_pyi_tree = ctx.actions.declare_directory("%s/pyi" % out_prefix)
    direct_pyi_manifest = ctx.actions.declare_file("%s/pyi.manifest" % out_prefix)
    direct_inline_tree = ctx.actions.declare_directory("%s/inline" % out_prefix)
    direct_inline_manifest = ctx.actions.declare_file("%s/inline.manifest" % out_prefix)

    if pyi_gen_spec:
        _compile_and_stage(
            ctx,
            thrift,
            py_thrift,
            info,
            owner,
            mnemonic = "ThriftPyGen",
            progress = "Generating Python for %{label}",
            py_gen = py_gen_spec,
            py_out = (direct_py_tree, direct_py_manifest),
        )
        _compile_and_stage(
            ctx,
            thrift,
            py_thrift,
            info,
            owner,
            mnemonic = "ThriftPyiGen",
            progress = "Generating Python stubs for %{label}",
            pyi_gen = pyi_gen_spec,
            pyi_out = (direct_pyi_tree, direct_pyi_manifest),
        )
    else:
        _compile_and_stage(
            ctx,
            thrift,
            py_thrift,
            info,
            owner,
            mnemonic = "ThriftPyGen",
            progress = "Generating Python for %{label}",
            py_gen = py_gen_spec,
            py_out = (direct_py_tree, direct_py_manifest),
            pyi_out = (direct_pyi_tree, direct_pyi_manifest),
        )

    _compile_and_stage(
        ctx,
        thrift,
        py_thrift,
        info,
        owner,
        mnemonic = "ThriftPyInlineGen",
        progress = "Generating inline Python sources and stubs for %{label}",
        py_gen = py_gen_spec,
        pyi_gen = pyi_gen_spec,
        inline_out = (direct_inline_tree, direct_inline_manifest),
    )

    generated_sources = depset(
        [direct_py_tree],
        transitive = [dep[PyThriftInfo].generated_sources for dep in thrift_deps],
    )
    generated_stubs = depset(
        [direct_pyi_tree],
        transitive = [dep[PyThriftInfo].generated_stubs for dep in thrift_deps],
    )

    sources = depset(
        [(src.path, owner) for src in info.direct_sources],
        transitive = [dep[_ThriftSourcesInfo].sources for dep in thrift_deps],
    )
    validation = _validate_include_paths(
        ctx,
        py_thrift.include_path_validator,
        info.transitive_include_roots,
        sources,
        "%s/%s.include_paths" % (_output_dir(ctx), ctx.label.name),
    )

    return [
        _PyThriftMetaInfo(
            aspect_name = ctx.attr._aspect_name,
            direct_deps = [format_label(dep.label) for dep in thrift_deps],
            direct_inline_manifest = direct_inline_manifest,
            direct_inline_tree = direct_inline_tree,
            direct_label = target.label,
            direct_py_manifest = direct_py_manifest,
            direct_py_tree = direct_py_tree,
            direct_pyi_manifest = direct_pyi_manifest,
            direct_pyi_tree = direct_pyi_tree,
            py_thrift_toolchain_type = ctx.attr._py_thrift_toolchain_type.label,
        ),
        _ThriftSourcesInfo(sources = sources),
        OutputGroupInfo(_validation = depset([validation])),
        PyThriftInfo(
            generated_sources = generated_sources,
            generated_stubs = generated_stubs,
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

def _collect_boundary_closures(target, ctx, info_provider, collect_validations = False):
    if _PyThriftNodeInfo in target:
        return [depset([target[_PyThriftNodeInfo].closure_file])], [], True
    bridge_closures = []
    other_closures = []
    other_validations = []
    srcs = getattr(ctx.rule.attr, "srcs", None)
    if type(srcs) == "list":
        for src in srcs:
            if _PyThriftNodeInfo in src:
                bridge_closures.append(depset([src[_PyThriftNodeInfo].closure_file]))
            elif info_provider in src:
                info = src[info_provider]
                if info.has_closures:
                    other_closures.append(info.closures)
                if collect_validations:
                    other_validations.append(info.validations)
    if bridge_closures:
        return bridge_closures, [], True
    for attr_name in ("deps", "venv"):
        attr_val = getattr(ctx.rule.attr, attr_name, None)
        if type(attr_val) == "list":
            for dep in attr_val:
                if info_provider in dep:
                    info = dep[info_provider]
                    if info.has_closures:
                        other_closures.append(info.closures)
                    if collect_validations:
                        other_validations.append(info.validations)
        elif attr_val != None and info_provider in attr_val:
            info = attr_val[info_provider]
            if info.has_closures:
                other_closures.append(info.closures)
            if collect_validations:
                other_validations.append(info.validations)
    return other_closures, other_validations, False

def _py_thrift_dep_aspect_impl(target, ctx):
    closures, _validations, _is_boundary = _collect_boundary_closures(target, ctx, _PyThriftDepInfo)
    return [_PyThriftDepInfo(
        closures = depset(transitive = closures),
        has_closures = bool(closures),
    )]

_py_thrift_dep_aspect = aspect(
    implementation = _py_thrift_dep_aspect_impl,
    attr_aspects = ["srcs", "deps", "venv"],
)

def _closure_stager(ctx):
    toolchain = ctx.toolchains[_PY_THRIFT_TOOLCHAIN]
    if toolchain:
        return toolchain.py_thrift.stager
    return ctx.attr._stager[DefaultInfo].files_to_run

def _validate_closure(
        ctx,
        stager,
        subject,
        required_nodes,
        provided_nodes,
        direct_manifest,
        direct_owner,
        dep_closures,
        output_path):
    output = ctx.actions.declare_file(output_path)
    fixed_args = ctx.actions.args()
    fixed_args.add("validate")
    fixed_args.add(output)

    param_args = ctx.actions.args()
    param_args.use_param_file("%s", use_always = True)
    param_args.set_param_file_format("multiline")
    param_args.add("--subject", subject)
    if required_nodes:
        param_args.add("--required")
        param_args.add_all(required_nodes)
    if provided_nodes:
        param_args.add("--provided")
        param_args.add_all(provided_nodes)
    if direct_manifest != None:
        param_args.add("--manifests")
        param_args.add(direct_manifest)
        param_args.add(direct_owner)
    param_args.add("--closures")
    param_args.add_all(dep_closures)

    inputs = depset(
        direct = [direct_manifest] if direct_manifest != None else [],
        transitive = [dep_closures],
    )
    ctx.actions.run(
        executable = stager,
        arguments = [fixed_args, param_args],
        inputs = inputs,
        outputs = [output],
        mnemonic = "ThriftPyValidate",
        progress_message = "Validating Python thrift closure of %{label}",
    )
    return output

def _py_thrift_closure_aspect_impl(target, ctx):
    closures, child_validations, is_boundary = _collect_boundary_closures(
        target,
        ctx,
        _PyThriftClosureAspectInfo,
        collect_validations = True,
    )
    validations = depset(transitive = child_validations)
    if is_boundary or len(closures) < 2:
        providers = [_PyThriftClosureAspectInfo(
            closures = depset(transitive = closures),
            has_closures = bool(closures),
            validations = validations,
        )]
        if child_validations:
            providers.append(OutputGroupInfo(_validation = validations))
        return providers

    merged = _validate_closure(
        ctx,
        _closure_stager(ctx),
        format_label(target.label),
        [],
        [],
        None,
        "",
        depset(transitive = closures),
        "_py_thrift_closure/%s.aspect.closure" % ctx.label.name,
    )
    all_validations = depset([merged], transitive = child_validations)
    return [
        _PyThriftClosureAspectInfo(
            closures = depset([merged]),
            has_closures = True,
            validations = all_validations,
        ),
        OutputGroupInfo(_validation = all_validations),
    ]

py_thrift_closure_aspect = aspect(
    implementation = _py_thrift_closure_aspect_impl,
    doc = """Opt-in aspect for validating aggregated Python thrift closures across unrelated py_thrift_library targets.

Activate on any downstream target (for example py_test or py_binary) with:
    bazel build --aspects=@rules_thrift//python:defs.bzl%py_thrift_closure_aspect --output_groups=+_validation <target>

The aspect collects nearest-boundary closure files across srcs and deps without referencing any
Python ruleset provider, creates a ThriftPyValidate action only on targets that merge two or more
dependency closures, and reports both exact module collisions and cross-owner package shadowing.

It runs the stager of the toolchain registered for @rules_thrift//python:toolchain_type, or the
default stager when only py_thrift_aspect variants with their own toolchain types are registered.""",
    attr_aspects = ["srcs", "deps", "venv"],
    attrs = {
        "_stager": attr.label(
            default = _DEFAULT_STAGER,
            executable = True,
            cfg = "exec",
        ),
    },
    toolchains = [config_common.toolchain_type(str(_PY_THRIFT_TOOLCHAIN), mandatory = False)],
)

def _py_thrift_closure_test_impl(ctx):
    dep_closures = depset(transitive = [dep[_PyThriftDepInfo].closures for dep in ctx.attr.deps])
    validated = _validate_closure(
        ctx,
        _closure_stager(ctx),
        format_label(ctx.label),
        [],
        [],
        None,
        "",
        dep_closures,
        "_py_thrift_closure/%s.closure" % ctx.label.name,
    )
    runner = ctx.actions.declare_file(ctx.label.name + ".sh")
    ctx.actions.write(
        output = runner,
        content = "#!/bin/sh\nexit 0\n",
        is_executable = True,
    )
    return [
        DefaultInfo(
            executable = runner,
            files = depset([validated]),
            runfiles = ctx.runfiles(files = [validated]),
        ),
    ]

py_thrift_closure_test = rule(
    implementation = _py_thrift_closure_test_impl,
    doc = """Validates that all py_thrift_library targets reachable from deps compose without module collisions or cross-owner package shadowing.

Validation runs as a build action of the test target, so module collisions and cross-owner package
shadowing fail during build (FAILED TO BUILD) before the test executes. Use this rule when a
consumer combines unrelated py_thrift_library targets directly (for example in a py_test or
py_binary) and wants an explicit test target checking their combined Python namespaces.

It runs the stager of the toolchain registered for @rules_thrift//python:toolchain_type, or the
default stager when only py_thrift_aspect variants with their own toolchain types are registered.""",
    attrs = {
        "_stager": attr.label(
            default = _DEFAULT_STAGER,
            executable = True,
            cfg = "exec",
        ),
        "deps": attr.label_list(
            aspects = [_py_thrift_dep_aspect],
            mandatory = True,
            allow_empty = False,
            doc = "Targets (py_thrift_library, py_library, or downstream Python targets) whose combined thrift closure is validated.",
        ),
    },
    test = True,
    toolchains = [config_common.toolchain_type(str(_PY_THRIFT_TOOLCHAIN), mandatory = False)],
)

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

    owner = format_label(meta.direct_label)
    direct_manifest = meta.direct_inline_manifest if mode == "inline" else meta.direct_py_manifest
    dep_closures = depset(transitive = [dep[_PyThriftDepInfo].closures for dep in ctx.attr.py_deps])
    subject = format_label(ctx.label.same_package_label(ctx.attr.library_name))
    closure_file = _validate_closure(
        ctx,
        py_thrift.stager,
        subject,
        meta.direct_deps,
        [owner],
        direct_manifest,
        owner,
        dep_closures,
        "_py_thrift/%s.py.closure" % ctx.attr.library_name,
    )
    return [
        DefaultInfo(
            files = depset([out_tree]),
            runfiles = ctx.runfiles(files = [out_tree]),
        ),
        OutputGroupInfo(_validation = depset([closure_file])),
        _PyThriftNodeInfo(closure_file = closure_file),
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
        doc = "Exposes one thrift_library's per-node staged Python sources or .pyi stubs and validates dependency coverage, module collisions, and cross-owner package shadowing.",
        attrs = {
            "_py_thrift_toolchain_type": attr.label(default = py_thrift_toolchain_type),
            "aspect_name": attr.string(
                default = _DEFAULT_ASPECT_NAME,
                doc = "Variant name of the py_thrift_aspect, verified in analysis.",
            ),
            "copy_direct": attr.bool(
                default = False,
                doc = "When true (external-repo thrift_library fallback), copies only this node's direct staged tree into the local package.",
            ),
            "expected_thrift_name": attr.string(
                default = "",
                doc = "Target name of thrift computed at loading time for alias mismatch detection.",
            ),
            "expected_thrift_package": attr.string(
                default = "",
                doc = "Package of thrift computed at loading time for alias mismatch detection.",
            ),
            "expected_thrift_raw": attr.string(
                default = "",
                doc = "Original thrift label string passed to py_thrift_library, for diagnostics.",
            ),
            "library_name": attr.string(
                mandatory = True,
                doc = "Name of the enclosing py_thrift_library target.",
            ),
            "mode": attr.string(
                default = "py",
                values = ["py", "pyi", "inline"],
                doc = "Which per-node staged tree to expose: py (.py only), pyi (.pyi only), or inline (.py and .pyi together).",
            ),
            "py_deps": attr.label_list(
                aspects = [_py_thrift_dep_aspect],
                doc = "The py_thrift_library or py_library deps of the enclosing py_thrift_library, inspected for boundary closure files.",
            ),
            "thrift": attr.label(
                providers = [ThriftInfo],
                aspects = [aspect],
                mandatory = True,
                doc = "The thrift_library target wrapped by this py_thrift_library.",
            ),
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
    run once per thrift_library in a single fused action inside py_thrift_aspect. For thrift_library
    targets in the same repository, py_thrift_library forwards the aspect's staged directory
    directly with zero copies and sets imports to that directory; the consumer's py_library composes
    transitive trees and type-checking stubs through deps without rules_thrift referencing any
    Python ruleset provider.

    When wrapping a thrift_library from an external repository that does not define its own
    py_thrift_library, the bridge copies only that node's staged tree into the local package so
    imports stay within the workspace root.

    A _validation action (ThriftPyValidate) reads this node's direct module manifest and the closure
    files of its direct deps to fail the build on missing py_thrift_library deps, exact module
    collisions, or cross-owner package shadowing (X.py or X/__init__.py shadowing X/...). Validation
    covers the closure of each py_thrift_library and not unrelated py_thrift_library targets joined
    only at an arbitrary downstream consumer such as py_test or py_binary; for those, use
    py_thrift_closure_aspect or py_thrift_closure_test.

    When type_deps_attr is set (default "pyi_deps"; also supports "type_deps"), .py runtime sources
    and .pyi type stubs are placed in separate per-node directories. The stub tree is wrapped in a
    private py_library using pyi_srcs_attr and attached via type_deps_attr so type checkers see the
    stub import root while runtime sys.path and runfiles stay free of .pyi files.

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
        "imports": True,
        "pyi_deps": True,
        "pyi_srcs": True,
        "srcs": True,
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
                py_deps = deps,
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
                py_deps = deps,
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

"""cc_thrift_library: C++ code for a graph of thrift_library targets."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@rules_cc//cc:find_cc_toolchain.bzl", "find_cc_toolchain", "use_cc_toolchain")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("//thrift:providers.bzl", "ThriftInfo")
load(":providers.bzl", "CcThriftHintInfo", "CcThriftInfo")

_THRIFT_TOOLCHAIN = Label("//thrift:toolchain_type")
_CC_THRIFT_TOOLCHAIN = Label("//cc:toolchain_type")
_DEFAULT_ASPECT_NAME = "cc"
_ASPECT_NAME_CHARACTERS = "abcdefghijklmnopqrstuvwxyz0123456789_"

_GeneratedHeadersInfo = provider(
    doc = "The C++ header paths generated in the closure of a thrift_library, to find two libraries that generate the same ones.",
    fields = {
        "headers": "depset[tuple[str, str]]: (header path without the _types.h-style suffix, label of the thrift_library).",
        "cc_thrift_toolchain_type": "Label: the cc_thrift toolchain type of the aspect that generated them.",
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

def aspect_name_error(name):
    """Returns why name cannot name a cc_thrift_aspect, or "" when it can.

    Args:
        name: the name passed to cc_thrift_aspect.

    Returns:
        An error message, or "".
    """
    if not name or name.strip(_ASPECT_NAME_CHARACTERS):
        return "cc_thrift_aspect name %r must match [a-z0-9_]+" % name
    if name == _DEFAULT_ASPECT_NAME:
        return "cc_thrift_aspect name %r is reserved for default_cc_thrift_aspect" % name
    return ""

def _output_dir(ctx):
    return "_cc_thrift_" + ctx.attr._aspect_name

def _header_prefix(info, src, include_prefix):
    src_dir = paths.dirname(src.path)
    if info.include_root == ".":
        under_root = src_dir
    elif src_dir == info.include_root:
        under_root = ""
    else:
        under_root = paths.relativize(src_dir, info.include_root)
    if not include_prefix:
        return under_root
    return paths.join(include_prefix, under_root) if under_root else include_prefix

def _generate(ctx, thrift, cc_thrift, info, src, include_prefix):
    header_prefix = _header_prefix(info, src, include_prefix)
    include_relative = paths.join(header_prefix, cc_thrift.output_dir)
    gen_root = "%s/%s/%s/gen" % (_output_dir(ctx), ctx.label.name, paths.replace_extension(src.basename, ""))
    out_tree = ctx.actions.declare_directory(paths.join(gen_root, include_relative))
    include_dir = out_tree.path[:-len(include_relative) - 1] if include_relative else out_tree.path

    options = cc_thrift.generator_options + info.generator_options.get(cc_thrift.generator, [])
    if cc_thrift.include_prefix_option:
        options = options + [cc_thrift.include_prefix_option.format(prefix = header_prefix or ".")]
    args = ctx.actions.args()
    args.add_all(thrift.compiler_flags)
    args.add("--gen", "%s:%s" % (cc_thrift.generator, ",".join(options)) if options else cc_thrift.generator)
    args.add_all(info.transitive_include_roots, before_each = "-I")
    args.add("-out", out_tree.path)
    args.add(src)

    ctx.actions.run(
        executable = thrift.compiler,
        arguments = [args],
        inputs = depset(transitive = [info.transitive_sources, thrift.data]),
        outputs = [out_tree],
        env = thrift.env,
        mnemonic = "ThriftCcGen",
        progress_message = "Generating C++ from %{label} " + src.short_path,
    )
    bare_stem = paths.replace_extension(src.basename, "")
    return struct(
        tree = out_tree,
        include_dir = include_dir,
        header_stem = paths.join(include_relative, bare_stem),
        bare_stem = bare_stem,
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
        if CcThriftInfo in dep:
            thrift_deps.append(dep)
        elif ThriftInfo in dep:
            fail("%s provides ThriftInfo but the C++ aspect did not visit it: its rule must declare provides = [ThriftInfo]" % dep.label)
    return thrift_deps

def _hints(ctx):
    return [hint[CcThriftHintInfo] for hint in ctx.rule.attr.aspect_hints if CcThriftHintInfo in hint]

def _include_prefix(target, hints):
    prefixes = [hint.include_prefix for hint in hints if hint.include_prefix]
    if len(prefixes) > 1:
        fail("%s: its aspect_hints set include_prefix to %s; at most one hint may set it" % (target.label, prefixes))
    return prefixes[0] if prefixes else ""

def _validate_include_paths(ctx, cc_thrift, info, sources, headers):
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
    args.add_all(headers, map_each = _pair_args)
    ctx.actions.run(
        executable = cc_thrift.include_path_validator,
        arguments = [output_arg, args],
        outputs = [output],
        mnemonic = "ThriftCcValidateIncludePaths",
        progress_message = "Checking include paths of %{label}",
    )
    return output

def _cc_thrift_aspect_impl(target, ctx):
    info = target[ThriftInfo]
    thrift_deps = _thrift_deps(target, ctx)
    thrift = ctx.toolchains[ctx.attr._thrift_toolchain_type.label].thrift
    cc_thrift = ctx.toolchains[ctx.attr._cc_thrift_toolchain_type.label].cc_thrift

    hints = _hints(ctx)
    include_prefix = _include_prefix(target, hints)
    generated = [_generate(ctx, thrift, cc_thrift, info, src, include_prefix) for src in info.direct_sources]
    deps = (
        [dep[CcThriftInfo].cc_info for dep in thrift_deps] +
        [hint.cc_info for hint in hints] +
        [cc_thrift.runtime]
    )

    cc_toolchain = find_cc_toolchain(ctx)
    feature_configuration = cc_common.configure_features(
        ctx = ctx,
        cc_toolchain = cc_toolchain,
        requested_features = ctx.features,
        unsupported_features = ctx.disabled_features,
    )
    system_includes = [output.include_dir for output in generated]
    if not cc_thrift.include_prefix_option:
        for output in generated:
            if output.tree.path != output.include_dir:
                system_includes.append(output.tree.path)
    compilation_context, compilation_outputs = cc_common.compile(
        name = "%s/%s" % (_output_dir(ctx), ctx.label.name),
        actions = ctx.actions,
        feature_configuration = feature_configuration,
        cc_toolchain = cc_toolchain,
        srcs = [output.tree for output in generated],
        public_hdrs = [output.tree for output in generated],
        system_includes = system_includes,
        user_compile_flags = ctx.fragments.cpp.cxxopts + cc_thrift.copts,
        compilation_contexts = [dep.compilation_context for dep in deps],
    )
    linking_context, linking_outputs = cc_common.create_linking_context_from_compilation_outputs(
        name = "%s/%s" % (_output_dir(ctx), ctx.label.name),
        actions = ctx.actions,
        feature_configuration = feature_configuration,
        cc_toolchain = cc_toolchain,
        compilation_outputs = compilation_outputs,
        linking_contexts = [dep.linking_context for dep in deps],
        disallow_dynamic_library = True,
    )
    library = linking_outputs.library_to_link
    archive = library.static_library or library.pic_static_library
    sources = depset(
        [(src.path, str(target.label)) for src in info.direct_sources],
        transitive = [dep[_ThriftSourcesInfo].sources for dep in thrift_deps],
    )
    direct_headers = [(output.header_stem, str(ctx.label)) for output in generated]
    if not cc_thrift.include_prefix_option:
        direct_headers = direct_headers + [
            (output.bare_stem, str(ctx.label))
            for output in generated
            if output.bare_stem != output.header_stem
        ]
    headers = _GeneratedHeadersInfo(
        headers = depset(
            direct_headers,
            transitive = [dep[_GeneratedHeadersInfo].headers for dep in thrift_deps],
        ),
        cc_thrift_toolchain_type = ctx.attr._cc_thrift_toolchain_type.label,
    )
    validation = _validate_include_paths(ctx, cc_thrift, info, sources, headers.headers)
    return [headers, _ThriftSourcesInfo(sources = sources), OutputGroupInfo(_validation = depset([validation])), CcThriftInfo(
        cc_info = CcInfo(
            compilation_context = compilation_context,
            linking_context = linking_context,
        ),
        archives = depset([archive] if archive else []),
        generated_sources = depset(
            [output.tree for output in generated],
            transitive = [dep[CcThriftInfo].generated_sources for dep in thrift_deps],
        ),
    )]

def _cc_thrift_aspect(name, thrift_toolchain_type, cc_thrift_toolchain_type):
    return aspect(
        implementation = _cc_thrift_aspect_impl,
        doc = "Generates and compiles C++ for each thrift_library reachable through deps, and returns CcThriftInfo for it. A rule that attaches it to an attribute gets the same actions and outputs as cc_thrift_library on the same libraries.",
        attr_aspects = ["deps"],
        attrs = {
            "_aspect_name": attr.string(default = name),
            "_cc_thrift_toolchain_type": attr.label(default = cc_thrift_toolchain_type),
            "_thrift_toolchain_type": attr.label(default = thrift_toolchain_type),
        },
        required_providers = [ThriftInfo],
        provides = [CcThriftInfo],
        toolchains = [str(thrift_toolchain_type), str(cc_thrift_toolchain_type)] + use_cc_toolchain(),
        fragments = ["cpp"],
    )

def cc_thrift_aspect(name, thrift_toolchain_type = _THRIFT_TOOLCHAIN, cc_thrift_toolchain_type = _CC_THRIFT_TOOLCHAIN):
    """Returns an aspect that generates C++ with the toolchains of the given types.

    Assign the result to a global in a .bzl file and pass it to cc_thrift_library_rule.
    Each aspect is a variant: it generates into _cc_thrift_<name> in each package, so one build
    can use several thrift compilers. Two aspects with the same name declare the same outputs,
    and Bazel reports conflicting actions.

    Args:
        name: the name of the variant, matching [a-z0-9_]+. "cc" is reserved for
            default_cc_thrift_aspect.
        thrift_toolchain_type: the toolchain type of the thrift compiler.
        cc_thrift_toolchain_type: the toolchain type of the C++ generator and runtime.

    Returns:
        An aspect.
    """
    error = aspect_name_error(name)
    if error:
        fail(error)
    return _cc_thrift_aspect(name, thrift_toolchain_type, cc_thrift_toolchain_type)

def _check_toolchain_type(ctx):
    expected = ctx.attr._cc_thrift_toolchain_type.label
    for dep in ctx.attr.deps:
        actual = dep[_GeneratedHeadersInfo].cc_thrift_toolchain_type
        if actual != expected:
            fail("%s was generated by an aspect for the cc_thrift toolchain type %s, but this rule resolves %s: pass the same cc_thrift_toolchain_type to cc_thrift_aspect and cc_thrift_library_rule." % (dep.label, actual, expected))

def _validate_header_paths(ctx):
    output = ctx.actions.declare_file("_cc_thrift_library/%s.header_paths" % ctx.label.name)
    output_arg = ctx.actions.args()
    output_arg.add(output)
    args = ctx.actions.args()
    args.use_param_file("%s", use_always = True)
    args.set_param_file_format("multiline")
    args.add("--sources")
    args.add("--headers")
    args.add_all(depset(transitive = [dep[_GeneratedHeadersInfo].headers for dep in ctx.attr.deps]), map_each = _pair_args)
    toolchain = ctx.toolchains[ctx.attr._cc_thrift_toolchain_type.label]
    if not toolchain:
        fail("no toolchain of type %s matches the execution platforms of %s, so its generated header paths cannot be checked" % (ctx.attr._cc_thrift_toolchain_type.label, ctx.label))
    ctx.actions.run(
        executable = toolchain.cc_thrift.include_path_validator,
        arguments = [output_arg, args],
        outputs = [output],
        mnemonic = "ThriftCcValidateIncludePaths",
        progress_message = "Checking generated header paths of %{label}",
    )
    return output

def _cc_thrift_library_impl(ctx):
    _check_toolchain_type(ctx)
    validations = [_validate_header_paths(ctx)] if len(ctx.attr.deps) > 1 else []
    cc_info = cc_common.merge_cc_infos(direct_cc_infos = [dep[CcThriftInfo].cc_info for dep in ctx.attr.deps])
    return [
        DefaultInfo(files = depset(transitive = [dep[CcThriftInfo].archives for dep in ctx.attr.deps])),
        OutputGroupInfo(
            thrift_generated_sources = depset(transitive = [dep[CcThriftInfo].generated_sources for dep in ctx.attr.deps]),
            _validation = depset(validations),
        ),
        cc_info,
    ]

def cc_thrift_library_rule(aspect, cc_thrift_toolchain_type):
    """Returns a cc_thrift_library rule that generates C++ through the given aspect.

    Args:
        aspect: an aspect from cc_thrift_aspect.
        cc_thrift_toolchain_type: the cc_thrift_toolchain_type passed to cc_thrift_aspect, as a
            Label. The rule checks the generated header paths of its deps together with the
            validator of that toolchain, and fails in analysis when a dep was generated with
            another type.

    Returns:
        A rule.
    """
    return rule(
        implementation = _cc_thrift_library_impl,
        doc = """The C++ code for thrift_library targets.

Code is generated and compiled once per thrift_library in the graph, so two targets of the same
rule that reach the same thrift_library share its objects. Headers are included as
<prefix>/<output_dir of the toolchain>/<file>. The prefix is the directory of the .thrift file
relative to its include root, so it matches the paths that `include` statements use; a file at
its include root has no prefix. With the default include root, the repository root, the prefix
is the package, for example #include "schemas/gen-cpp2/ads_types.h". A cc_thrift_hint with
include_prefix in aspect_hints of the thrift_library puts that directory in front of the prefix.
Two libraries in the deps of one cc_thrift_library must not generate the same header paths: a
validation action checks it, and --norun_validations skips it.
""",
        attrs = {
            "_cc_thrift_toolchain_type": attr.label(default = cc_thrift_toolchain_type),
            "deps": attr.label_list(
                providers = [ThriftInfo],
                aspects = [aspect],
                mandatory = True,
                allow_empty = False,
                doc = "The thrift_library targets to generate C++ for.",
            ),
        },
        provides = [CcInfo],
        toolchains = [config_common.toolchain_type(str(cc_thrift_toolchain_type), mandatory = False)],
    )

default_cc_thrift_aspect = _cc_thrift_aspect(_DEFAULT_ASPECT_NAME, _THRIFT_TOOLCHAIN, _CC_THRIFT_TOOLCHAIN)

cc_thrift_library = cc_thrift_library_rule(default_cc_thrift_aspect, _CC_THRIFT_TOOLCHAIN)

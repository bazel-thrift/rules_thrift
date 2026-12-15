"""cc_thrift_library: C++ code for a graph of thrift_library targets."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@bazel_tools//tools/cpp:toolchain_utils.bzl", "find_cpp_toolchain", "use_cpp_toolchain")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("//thrift:providers.bzl", "ThriftInfo")

_THRIFT_TOOLCHAIN = Label("//thrift:toolchain_type")
_CC_THRIFT_TOOLCHAIN = Label("//cc:toolchain_type")
_DEFAULT_OUTPUT_DIR = "_cc_thrift"

CcThriftInfo = provider(
    doc = "The C++ library generated for one thrift_library, linked with the ones for its deps.",
    fields = {
        "cc_info": "CcInfo",
        "archives": "depset[File]: the static library built for this thrift_library.",
        "generated_sources": "depset[File]: the generated directory of each .thrift file of this thrift_library and of all its deps.",
    },
)

_GeneratedHeadersInfo = provider(
    doc = "The C++ header paths generated in the closure of a thrift_library, to find two libraries that generate the same ones.",
    fields = {
        "headers": "depset[tuple[str, str]]: (header path without the _types.h-style suffix, label of the thrift_library).",
    },
)

def _output_dir(ctx):
    cc_thrift_type = ctx.attr._cc_thrift_toolchain_type.label
    return _DEFAULT_OUTPUT_DIR if cc_thrift_type == _CC_THRIFT_TOOLCHAIN else "%s_%s" % (_DEFAULT_OUTPUT_DIR, cc_thrift_type.name)

def _header_prefix(info, src):
    src_dir = paths.dirname(src.path)
    if info.include_root == ".":
        return src_dir
    if src_dir == info.include_root:
        return ""
    return paths.relativize(src_dir, info.include_root)

def _generate(ctx, thrift, cc_thrift, info, src):
    header_prefix = _header_prefix(info, src)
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
    return struct(
        tree = out_tree,
        include_dir = include_dir,
        header_stem = paths.join(include_relative, paths.replace_extension(src.basename, "")),
    )

def _cc_thrift_aspect_impl(target, ctx):
    info = target[ThriftInfo]
    thrift = ctx.toolchains[ctx.attr._thrift_toolchain_type.label].thrift
    cc_thrift = ctx.toolchains[ctx.attr._cc_thrift_toolchain_type.label].cc_thrift

    generated = [_generate(ctx, thrift, cc_thrift, info, src) for src in info.direct_sources]
    deps = [dep[CcThriftInfo].cc_info for dep in ctx.rule.attr.deps] + [dep[CcInfo] for dep in ctx.rule.attr.cc_deps] + [cc_thrift.runtime]

    cc_toolchain = find_cpp_toolchain(ctx)
    feature_configuration = cc_common.configure_features(
        ctx = ctx,
        cc_toolchain = cc_toolchain,
        requested_features = ctx.features,
        unsupported_features = ctx.disabled_features,
    )
    compilation_context, compilation_outputs = cc_common.compile(
        name = "%s_%s" % (ctx.label.name, _output_dir(ctx)),
        actions = ctx.actions,
        feature_configuration = feature_configuration,
        cc_toolchain = cc_toolchain,
        srcs = [output.tree for output in generated],
        public_hdrs = [output.tree for output in generated],
        system_includes = [output.include_dir for output in generated],
        user_compile_flags = ctx.fragments.cpp.cxxopts + cc_thrift.copts,
        compilation_contexts = [dep.compilation_context for dep in deps],
    )
    linking_context, linking_outputs = cc_common.create_linking_context_from_compilation_outputs(
        name = "%s_%s" % (ctx.label.name, _output_dir(ctx)),
        actions = ctx.actions,
        feature_configuration = feature_configuration,
        cc_toolchain = cc_toolchain,
        compilation_outputs = compilation_outputs,
        linking_contexts = [dep.linking_context for dep in deps],
        disallow_dynamic_library = True,
    )
    library = linking_outputs.library_to_link
    headers = _GeneratedHeadersInfo(headers = depset(
        [(output.header_stem, str(ctx.label)) for output in generated],
        transitive = [dep[_GeneratedHeadersInfo].headers for dep in ctx.rule.attr.deps],
    ))
    return [headers, CcThriftInfo(
        cc_info = CcInfo(
            compilation_context = compilation_context,
            linking_context = linking_context,
        ),
        archives = depset([archive for archive in [library.static_library, library.pic_static_library] if archive]),
        generated_sources = depset(
            [output.tree for output in generated],
            transitive = [dep[CcThriftInfo].generated_sources for dep in ctx.rule.attr.deps],
        ),
    )]

def cc_thrift_aspect(thrift_toolchain_type = _THRIFT_TOOLCHAIN, cc_thrift_toolchain_type = _CC_THRIFT_TOOLCHAIN):
    """Returns an aspect that generates C++ with the toolchains of the given types.

    Assign the result to a global in a .bzl file and pass it to cc_thrift_library_rule.
    Each pair of toolchain types is a variant: it generates into its own directory, so one
    build can use several thrift compilers. The output directory is _cc_thrift for the default
    types, and _cc_thrift_<name of cc_thrift_toolchain_type> otherwise.

    Args:
        thrift_toolchain_type: the toolchain type of the thrift compiler.
        cc_thrift_toolchain_type: the toolchain type of the C++ generator and runtime.

    Returns:
        An aspect.
    """
    return aspect(
        implementation = _cc_thrift_aspect_impl,
        attr_aspects = ["deps"],
        attrs = {
            "_cc_thrift_toolchain_type": attr.label(default = cc_thrift_toolchain_type),
            "_thrift_toolchain_type": attr.label(default = thrift_toolchain_type),
        },
        required_providers = [ThriftInfo],
        provides = [CcThriftInfo],
        toolchains = [str(thrift_toolchain_type), str(cc_thrift_toolchain_type)] + use_cpp_toolchain(),
        fragments = ["cpp"],
    )

def _fail_on_shared_header_paths(deps):
    owners = {}
    for stem, owner in depset(transitive = [dep[_GeneratedHeadersInfo].headers for dep in deps]).to_list():
        first = owners.setdefault(stem, owner)
        if first != owner:
            fail("%s and %s both generate the C++ headers %s_*.h, so an include of one can resolve to the other. Give their .thrift files different paths under their include roots." % (
                min(first, owner),
                max(first, owner),
                stem,
            ))

def _cc_thrift_library_impl(ctx):
    _fail_on_shared_header_paths(ctx.attr.deps)
    cc_info = cc_common.merge_cc_infos(direct_cc_infos = [dep[CcThriftInfo].cc_info for dep in ctx.attr.deps])
    return [
        DefaultInfo(files = depset(transitive = [dep[CcThriftInfo].archives for dep in ctx.attr.deps])),
        OutputGroupInfo(thrift_generated_sources = depset(transitive = [dep[CcThriftInfo].generated_sources for dep in ctx.attr.deps])),
        cc_info,
    ]

def cc_thrift_library_rule(aspect):
    """Returns a cc_thrift_library rule that generates C++ through the given aspect.

    Args:
        aspect: an aspect from cc_thrift_aspect.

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
is the package, for example #include "schemas/gen-cpp2/ads_types.h". Two libraries in the deps
of one cc_thrift_library must not generate the same header paths.
""",
        attrs = {
            "deps": attr.label_list(
                providers = [ThriftInfo],
                aspects = [aspect],
                mandatory = True,
                allow_empty = False,
                doc = "The thrift_library targets to generate C++ for.",
            ),
        },
        provides = [CcInfo],
    )

default_cc_thrift_aspect = cc_thrift_aspect()

cc_thrift_library = cc_thrift_library_rule(default_cc_thrift_aspect)

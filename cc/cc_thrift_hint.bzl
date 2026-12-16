"""cc_thrift_hint: C++ libraries and the header prefix for the code generated from a thrift target."""

load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load(":providers.bzl", "CcThriftHintInfo", "include_prefix_error")

def _cc_thrift_hint_impl(ctx):
    error = include_prefix_error(ctx.attr.include_prefix)
    if error:
        fail("%s: %s" % (ctx.label, error))
    if not ctx.attr.deps and not ctx.attr.include_prefix:
        fail("%s: set deps, include_prefix or both" % ctx.label)
    return [CcThriftHintInfo(
        cc_info = cc_common.merge_cc_infos(cc_infos = [dep[CcInfo] for dep in ctx.attr.deps]),
        include_prefix = ctx.attr.include_prefix,
    )]

cc_thrift_hint = rule(
    implementation = _cc_thrift_hint_impl,
    doc = """The C++ libraries that the code generated from a thrift target needs, such as the ones
that its cpp_include statements name, and the directory its headers go under. Put it in
aspect_hints of the thrift target. It returns CcThriftHintInfo, not CcInfo, so a C++ library put
in aspect_hints for another reason is ignored.""",
    attrs = {
        "deps": attr.label_list(
            providers = [CcInfo],
            doc = "The C++ libraries the generated code compiles and links against.",
        ),
        "include_prefix": attr.string(
            doc = "A directory that the generated header paths start with: headers are included as <include_prefix>/<path under the include root>/<output_dir>/<file>. It keeps the header paths of an existing C++ code base when include paths are shorter, for example include_prefix = \"schemas\" for #include \"schemas/gen-cpp2/ads_types.h\" from a file included by its bare name. At most one hint of a thrift target may set it. Only include statements without a directory reach these headers: for an include with a directory, thrift1 writes the C++ include from that directory alone, without include_prefix. Files of such a target include each other by bare name, and the files they include need the same hint and the same path under their include root.",
        ),
    },
    provides = [CcThriftHintInfo],
)

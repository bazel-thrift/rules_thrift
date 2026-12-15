"""cc_thrift_hint: C++ libraries for the code generated from a thrift target."""

load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load(":providers.bzl", "CcThriftHintInfo")

def _cc_thrift_hint_impl(ctx):
    return [CcThriftHintInfo(cc_info = cc_common.merge_cc_infos(cc_infos = [dep[CcInfo] for dep in ctx.attr.deps]))]

cc_thrift_hint = rule(
    implementation = _cc_thrift_hint_impl,
    doc = """The C++ libraries that the code generated from a thrift target needs, such as the ones
that its cpp_include statements name. Put it in aspect_hints of the thrift target. It returns
CcThriftHintInfo, not CcInfo, so a C++ library put in aspect_hints for another reason is ignored.""",
    attrs = {
        "deps": attr.label_list(
            providers = [CcInfo],
            mandatory = True,
            allow_empty = False,
            doc = "The C++ libraries the generated code compiles and links against.",
        ),
    },
    provides = [CcThriftHintInfo],
)

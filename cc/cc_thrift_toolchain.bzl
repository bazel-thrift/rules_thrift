"""cc_thrift_toolchain: how C++ is generated from thrift and what it links against."""

load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")

CcThriftToolchainInfo = provider(
    doc = "How to generate and compile C++ from thrift.",
    fields = {
        "generator": "str: the compiler's --gen name, for example mstch_cpp2.",
        "generator_options": "list[str]: options for every library, before its own generator_options.",
        "include_prefix_option": "str: the generator option that makes generated code include headers as <prefix>/<output_dir>/<file>, with {prefix} replaced. Empty when the generator needs none.",
        "output_dir": "str: the directory, under the package, that headers are included from.",
        "runtime": "CcInfo: what the generated code links against.",
        "copts": "list[str]: compile flags for the generated sources.",
    },
)

def _cc_thrift_toolchain_impl(ctx):
    return [platform_common.ToolchainInfo(
        cc_thrift = CcThriftToolchainInfo(
            generator = ctx.attr.generator,
            generator_options = ctx.attr.generator_options,
            include_prefix_option = ctx.attr.include_prefix_option,
            output_dir = ctx.attr.output_dir,
            runtime = cc_common.merge_cc_infos(cc_infos = [dep[CcInfo] for dep in ctx.attr.runtime]),
            copts = ctx.attr.copts,
        ),
    )]

cc_thrift_toolchain = rule(
    implementation = _cc_thrift_toolchain_impl,
    doc = "Declares C++ code generation. Register it with a toolchain() of type @rules_thrift//cc:toolchain_type.",
    attrs = {
        "generator": attr.string(
            default = "mstch_cpp2",
            doc = "The compiler's --gen name.",
        ),
        "generator_options": attr.string_list(
            doc = "Generator options for every library, for example process_in_event_base.",
        ),
        "include_prefix_option": attr.string(
            default = "include_prefix={prefix}",
            doc = "The generator option for header include paths; {prefix} is the header prefix of the .thrift file, see cc_thrift_library.",
        ),
        "output_dir": attr.string(
            default = "gen-cpp2",
            doc = "Generated headers are included as <prefix>/<output_dir>/<file>.",
        ),
        "runtime": attr.label_list(
            providers = [CcInfo],
            mandatory = True,
            doc = "The libraries the generated code uses, such as @fbthrift//:protocol.",
        ),
        "copts": attr.string_list(
            doc = "Compile flags for the generated sources.",
        ),
    },
)

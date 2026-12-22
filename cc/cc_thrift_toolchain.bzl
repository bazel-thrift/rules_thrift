"""cc_thrift_toolchain: how C++ is generated from thrift and what it links against."""

load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load(":providers.bzl", "CcThriftToolchainInfo")

def _cc_thrift_toolchain_impl(ctx):
    return [platform_common.ToolchainInfo(
        cc_thrift = CcThriftToolchainInfo(
            generator = ctx.attr.generator,
            generator_options = ctx.attr.generator_options,
            include_prefix_option = ctx.attr.include_prefix_option,
            output_dir = ctx.attr.output_dir,
            runtime = cc_common.merge_cc_infos(cc_infos = [dep[CcInfo] for dep in ctx.attr.runtime]),
            copts = ctx.attr.copts,
            include_path_validator = ctx.attr.include_path_validator[DefaultInfo].files_to_run,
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
            doc = "The generator option for header include paths; {prefix} is the header prefix of the .thrift file, see cc_thrift_library. When empty (for example Apache Thrift cpp without include_prefix), each generated output directory is also added to system_includes so bare generated #include directives resolve, and bare header basenames are checked for collisions.",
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
        "include_path_validator": attr.label(
            default = "//cc/private:validate_include_paths",
            executable = True,
            cfg = "exec",
            doc = "Checks that no include path names two .thrift files and that no two libraries generate the same header paths. The default builds from source with the C++ toolchain of the execution platform; set a prebuilt one where there is none. It runs as <tool> <output> <param file>, see the README.",
        ),
    },
)

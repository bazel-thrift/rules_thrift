"""Analysis tests for the contract of the C++ aspect with producers of ThriftInfo and with hints."""

load("@rules_cc//cc:cc_library.bzl", "cc_library")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("@rules_testing//lib:analysis_test.bzl", "analysis_test", "test_suite")
load("@rules_testing//lib:truth.bzl", "matching")
load("@rules_testing//lib:util.bzl", "util")
load("//cc:defs.bzl", "CcThriftInfo", "cc_thrift_hint", "cc_thrift_library", "default_cc_thrift_aspect")
load("//thrift:defs.bzl", "ThriftInfo", "thrift_library")

_FAKE_TOOLCHAINS = [
    str(Label("//tests/toolchains:fake_thrift_toolchain")),
    str(Label("//tests/toolchains:fake_cc_thrift_toolchain")),
]

_ASPECT_ACTIONS = util.make_testing_aspect(aspects = [default_cc_thrift_aspect])

def _aspect_test(name, impl, target, expect_failure = False):
    analysis_test(
        name = name,
        impl = impl,
        target = target,
        testing_aspect = _ASPECT_ACTIONS,
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
        expect_failure = expect_failure,
    )

def _flag_values(action, flag):
    argv = action.actual.argv
    return [argv[index + 1] for index, arg in enumerate(argv[:-1]) if arg == flag]

def _preorder_thrift_info(ctx, thrift_deps):
    return ThriftInfo(
        direct_sources = ctx.files.srcs,
        transitive_sources = depset(ctx.files.srcs, transitive = [dep[ThriftInfo].transitive_sources for dep in thrift_deps], order = "preorder"),
        include_root = ".",
        transitive_include_roots = depset(["."], transitive = [dep[ThriftInfo].transitive_include_roots for dep in thrift_deps], order = "preorder"),
        generator_options = {},
    )

def _list_producer_impl(ctx):
    return [_preorder_thrift_info(ctx, [dep for dep in ctx.attr.deps if ThriftInfo in dep])]

_list_producer = rule(
    implementation = _list_producer_impl,
    doc = "A producer of ThriftInfo that is not thrift_library, with thrift and other targets mixed in deps.",
    attrs = {
        "deps": attr.label_list(allow_files = True),
        "srcs": attr.label_list(allow_files = [".thrift"]),
    },
    provides = [ThriftInfo],
)

def _single_producer_impl(ctx):
    return [_preorder_thrift_info(ctx, [ctx.attr.deps])]

_single_producer = rule(
    implementation = _single_producer_impl,
    doc = "A producer of ThriftInfo whose deps is a single label, against the aspect contract.",
    attrs = {
        "deps": attr.label(providers = [ThriftInfo]),
        "srcs": attr.label_list(allow_files = [".thrift"]),
    },
    provides = [ThriftInfo],
)

def _unadvertised_producer_impl(ctx):
    return [_preorder_thrift_info(ctx, [])]

_unadvertised_producer = rule(
    implementation = _unadvertised_producer_impl,
    doc = "A producer of ThriftInfo that does not declare provides, so aspects that require ThriftInfo skip it.",
    attrs = {
        "srcs": attr.label_list(allow_files = [".thrift"]),
    },
)

def _test_foreign_producer(name):
    util.helper_target(thrift_library, name = name + "_base", srcs = ["producer/base.thrift"])
    util.helper_target(native.filegroup, name = name + "_files", srcs = ["producer/base.thrift"])
    util.helper_target(
        _list_producer,
        name = name + "_producer",
        srcs = ["producer/derived.thrift"],
        deps = [name + "_base", name + "_files"],
    )
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["producer/top.thrift"], deps = [name + "_producer"])
    _aspect_test(name, _test_foreign_producer_impl, name + "_subject")

def _test_foreign_producer_impl(env, target):
    info = target[CcThriftInfo]
    env.expect.that_collection([f.short_path for f in info.generated_sources.to_list()]).contains_exactly([
        "tests/cc/_cc_thrift_cc/test_foreign_producer_subject/top/gen/tests/cc/producer/gen-cpp2",
        "tests/cc/_cc_thrift_cc/test_foreign_producer_producer/derived/gen/tests/cc/producer/gen-cpp2",
        "tests/cc/_cc_thrift_cc/test_foreign_producer_base/base/gen/tests/cc/producer/gen-cpp2",
    ])
    action = env.expect.that_target(target).action_named("ThriftCcGen")
    action.inputs().contains_at_least([
        "tests/cc/producer/top.thrift",
        "tests/cc/producer/derived.thrift",
        "tests/cc/producer/base.thrift",
    ])
    env.expect.that_collection(_flag_values(action, "-I")).contains_exactly(["."])

def _test_single_label_deps(name):
    util.helper_target(thrift_library, name = name + "_base", srcs = ["producer/base.thrift"])
    util.helper_target(_single_producer, name = name + "_subject", srcs = ["producer/derived.thrift"], deps = name + "_base")
    _aspect_test(name, _test_single_label_deps_impl, name + "_subject", expect_failure = True)

def _test_single_label_deps_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*test_single_label_deps_subject (_single_producer): a target that provides ThriftInfo must name its thrift deps in a list attribute called deps, got Target*"),
    )

def _test_unadvertised_dep(name):
    util.helper_target(_unadvertised_producer, name = name + "_producer", srcs = ["producer/base.thrift"])
    util.helper_target(_list_producer, name = name + "_subject", srcs = ["producer/derived.thrift"], deps = [name + "_producer"])
    _aspect_test(name, _test_unadvertised_dep_impl, name + "_subject", expect_failure = True)

def _test_unadvertised_dep_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*test_unadvertised_dep_producer provides ThriftInfo but the C++ aspect did not visit it: its rule must declare provides = [ThriftInfo]*"),
    )

def _test_hints(name):
    util.helper_target(cc_library, name = name + "_from_first", defines = ["FROM_FIRST_HINT"])
    util.helper_target(cc_library, name = name + "_from_second", defines = ["FROM_SECOND_HINT"])
    util.helper_target(cc_library, name = name + "_unrelated", defines = ["UNRELATED_HINT"])
    util.helper_target(cc_thrift_hint, name = name + "_first", deps = [name + "_from_first"])
    util.helper_target(cc_thrift_hint, name = name + "_second", deps = [name + "_from_second"])
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        aspect_hints = [name + "_first", name + "_unrelated", name + "_second"],
    )
    _aspect_test(name, _test_hints_impl, name + "_subject")

def _test_hints_impl(env, target):
    defines = target[CcThriftInfo].cc_info.compilation_context.defines.to_list()
    env.expect.that_collection(defines).contains_at_least(["FROM_FIRST_HINT", "FROM_SECOND_HINT"])
    env.expect.that_collection(defines).not_contains("UNRELATED_HINT")

def _test_hint_through_library(name):
    util.helper_target(cc_library, name = name + "_from_hint", defines = ["FROM_HINT"])
    util.helper_target(cc_thrift_hint, name = name + "_hint", deps = [name + "_from_hint"])
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"], aspect_hints = [name + "_hint"])
    util.helper_target(cc_thrift_library, name = name + "_subject", deps = [name + "_thrift"])
    analysis_test(
        name = name,
        impl = _test_hint_through_library_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_hint_through_library_impl(env, target):
    env.expect.that_collection(target[CcInfo].compilation_context.defines.to_list()).contains("FROM_HINT")

def producer_test_suite(name):
    """Declares the tests of the aspect contract with producers and hints.

    Args:
        name: name of the test suite.
    """
    test_suite(
        name = name,
        tests = [
            _test_foreign_producer,
            _test_single_label_deps,
            _test_unadvertised_dep,
            _test_hints,
            _test_hint_through_library,
        ],
    )

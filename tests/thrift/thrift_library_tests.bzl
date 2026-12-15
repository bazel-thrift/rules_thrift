"""Analysis tests for thrift_library."""

load("@rules_testing//lib:analysis_test.bzl", "analysis_test", "test_suite")
load("@rules_testing//lib:truth.bzl", "matching")
load("@rules_testing//lib:util.bzl", "util")
load("//thrift:defs.bzl", "ThriftInfo", "thrift_library")

def _paths(files):
    return [file.short_path for file in files]

def _test_default_include_root(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
    )
    analysis_test(name = name, impl = _test_default_include_root_impl, target = name + "_subject")

def _test_default_include_root_impl(env, target):
    info = target[ThriftInfo]
    env.expect.that_str(info.include_root).equals(".")
    env.expect.that_collection(_paths(info.direct_sources)).contains_exactly(["tests/thrift/default.thrift"])
    env.expect.that_collection(info.transitive_include_roots.to_list()).contains_exactly(["."])

def _test_package_include_root(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        strip_include_prefix = ".",
    )
    analysis_test(name = name, impl = _test_package_include_root_impl, target = name + "_subject")

def _test_package_include_root_impl(env, target):
    env.expect.that_str(target[ThriftInfo].include_root).equals("tests/thrift")

def _test_root_package_include_root(name):
    analysis_test(name = name, impl = _test_root_package_include_root_impl, target = "//:root_package_fixture")

def _test_root_package_include_root_impl(env, target):
    env.expect.that_str(target[ThriftInfo].include_root).equals(".")

def _test_relative_prefix(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["rel/sub/nested.thrift"],
        strip_include_prefix = "rel",
    )
    analysis_test(name = name, impl = _test_relative_prefix_impl, target = name + "_subject")

def _test_relative_prefix_impl(env, target):
    env.expect.that_str(target[ThriftInfo].include_root).equals("tests/thrift/rel")

def _test_repository_root_prefix(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["abs/absolute.thrift"],
        strip_include_prefix = "/",
    )
    analysis_test(name = name, impl = _test_repository_root_prefix_impl, target = name + "_subject")

def _test_repository_root_prefix_impl(env, target):
    env.expect.that_str(target[ThriftInfo].include_root).equals(".")

def _test_mixed_source_and_generated(name):
    util.helper_target(
        native.genrule,
        name = name + "_generated",
        outs = [name + "_generated.thrift"],
        cmd = "touch $@",
    )
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift", name + "_generated"],
    )
    analysis_test(
        name = name,
        impl = _test_mixed_source_and_generated_impl,
        target = name + "_subject",
        expect_failure = True,
    )

def _test_mixed_source_and_generated_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*mix source and generated files*"),
    )

def _test_source_outside_prefix(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["rel/sub/nested.thrift"],
        strip_include_prefix = "abs",
    )
    analysis_test(
        name = name,
        impl = _test_source_outside_prefix_impl,
        target = name + "_subject",
        expect_failure = True,
    )

def _test_source_outside_prefix_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*tests/thrift/rel/sub/nested.thrift is not under strip_include_prefix \"abs\"*"),
    )

def _test_transitive_info(name):
    util.helper_target(
        thrift_library,
        name = name + "_leaf",
        srcs = ["leaf.thrift"],
    )
    util.helper_target(
        thrift_library,
        name = name + "_mid",
        srcs = ["rel/sub/nested.thrift"],
        strip_include_prefix = "rel",
        deps = [name + "_leaf"],
    )
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["top.thrift"],
        deps = [name + "_mid"],
    )
    analysis_test(name = name, impl = _test_transitive_info_impl, target = name + "_subject")

def _test_transitive_info_impl(env, target):
    info = target[ThriftInfo]
    env.expect.that_collection(_paths(info.direct_sources)).contains_exactly(["tests/thrift/top.thrift"])
    env.expect.that_collection(_paths(info.transitive_sources.to_list())).contains_exactly([
        "tests/thrift/top.thrift",
        "tests/thrift/rel/sub/nested.thrift",
        "tests/thrift/leaf.thrift",
    ])
    env.expect.that_collection(info.transitive_include_roots.to_list()).contains_exactly([
        ".",
        "tests/thrift/rel",
    ])

def _test_without_toolchains(name):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"])
    analysis_test(
        name = name,
        impl = _test_without_toolchains_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": []},
    )

def _test_without_toolchains_impl(env, target):
    env.expect.that_target(target).has_provider(ThriftInfo)

def thrift_library_test_suite(name):
    """Declares the analysis tests for thrift_library.

    Args:
        name: name of the test suite.
    """
    test_suite(
        name = name,
        tests = [
            _test_default_include_root,
            _test_package_include_root,
            _test_root_package_include_root,
            _test_relative_prefix,
            _test_repository_root_prefix,
            _test_mixed_source_and_generated,
            _test_source_outside_prefix,
            _test_transitive_info,
            _test_without_toolchains,
        ],
    )

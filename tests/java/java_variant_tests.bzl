"""Tests for Java aspect variants: their names and output directories."""

load("@rules_testing//lib:analysis_test.bzl", "analysis_test")
load("@rules_testing//lib:test_suite.bzl", "test_suite")
load("@rules_testing//lib:util.bzl", "util")
load("//java:defs.bzl", "java_thrift_aspect", "java_thrift_library_rule")
load("//java:java_thrift_library.bzl", "aspect_name_error")
load("//thrift:defs.bzl", "thrift_library")

_VARIANT_A_TYPE = Label("//tests/toolchains/java_variant_a:toolchain_type")

_VARIANT_B_TYPE = Label("//tests/toolchains/java_variant_b:toolchain_type")

_VARIANT_A = java_thrift_aspect(name = "variant_a", java_thrift_toolchain_type = _VARIANT_A_TYPE)

_VARIANT_B = java_thrift_aspect(name = "variant_b", java_thrift_toolchain_type = _VARIANT_B_TYPE)

_VARIANT_A_LIBRARY = java_thrift_library_rule(_VARIANT_A)

_VARIANT_A_ACTIONS = util.make_testing_aspect(aspects = [_VARIANT_A])

_VARIANT_B_ACTIONS = util.make_testing_aspect(aspects = [_VARIANT_B])

_VARIANT_TOOLCHAINS = [
    str(Label("//tests/toolchains:fake_thrift_toolchain")),
    str(Label("//tests/toolchains/java_variant_a:toolchain")),
    str(Label("//tests/toolchains/java_variant_b:toolchain")),
]

def _variant_test(name, variant, testing_aspect):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"])
    analysis_test(
        name = name,
        impl = lambda env, target: _variant_tree_impl(env, target, variant),
        target = name + "_subject",
        testing_aspect = testing_aspect,
        config_settings = {"//command_line_option:extra_toolchains": _VARIANT_TOOLCHAINS},
    )

def _variant_tree_impl(env, target, variant):
    subject = env.expect.that_target(target)
    subject.action_generating("{package}/_java_thrift_%s/{name}/default/gen" % variant).mnemonic().equals("ThriftJavaGen")
    subject.action_generating("{package}/_java_thrift_%s/lib{name}.jar" % variant).mnemonic().equals("Javac")

def _test_variant_a_output_directory(name):
    _variant_test(name, "variant_a", _VARIANT_A_ACTIONS)

def _test_variant_b_output_directory(name):
    _variant_test(name, "variant_b", _VARIANT_B_ACTIONS)

def _library_test(name, rule, impl):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    util.helper_target(rule, name = name + "_subject", deps = [name + "_thrift"])
    analysis_test(
        name = name,
        impl = impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _VARIANT_TOOLCHAINS},
    )

def _test_variant_library(name):
    _library_test(name, _VARIANT_A_LIBRARY, _test_variant_library_impl)

def _test_variant_library_impl(env, target):
    env.expect.that_target(target).default_outputs().contains_exactly([
        "tests/java/_java_thrift_variant_a/libtest_variant_library_thrift.jar",
    ])

def _test_aspect_name_error(env):
    env.expect.that_str(aspect_name_error("variant_a")).equals("")
    env.expect.that_str(aspect_name_error("v2")).equals("")
    env.expect.that_str(aspect_name_error("java")).equals("java_thrift_aspect name \"java\" is reserved for default_java_thrift_aspect")
    for invalid in ["", "Variant", "variant-a", "a/b", "a b"]:
        env.expect.that_str(aspect_name_error(invalid)).equals("java_thrift_aspect name %r must match [a-z0-9_]+" % invalid)

def java_variant_test_suite(name):
    """Declares the tests for Java aspect variants.

    Args:
        name: name of the test suite.
    """
    test_suite(
        name = name,
        tests = [
            _test_variant_a_output_directory,
            _test_variant_b_output_directory,
            _test_variant_library,
        ],
        basic_tests = [_test_aspect_name_error],
    )

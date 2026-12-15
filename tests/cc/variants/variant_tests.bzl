"""Tests for aspect variants: their names and their output directories."""

load("@rules_testing//lib:analysis_test.bzl", "analysis_test")
load("@rules_testing//lib:test_suite.bzl", "test_suite")
load("@rules_testing//lib:util.bzl", "util")
load("//cc:cc_thrift_library.bzl", "aspect_name_error")
load("//cc:defs.bzl", "cc_thrift_aspect")
load("//thrift:defs.bzl", "thrift_library")

_VARIANT_A = cc_thrift_aspect(
    name = "variant_a",
    cc_thrift_toolchain_type = Label("//tests/toolchains/variant_a:toolchain_type"),
)

_VARIANT_B = cc_thrift_aspect(
    name = "variant_b",
    cc_thrift_toolchain_type = Label("//tests/toolchains/variant_b:toolchain_type"),
)

_VARIANT_A_ACTIONS = util.make_testing_aspect(aspects = [_VARIANT_A])

_VARIANT_B_ACTIONS = util.make_testing_aspect(aspects = [_VARIANT_B])

_VARIANT_TOOLCHAINS = [
    str(Label("//tests/toolchains:fake_thrift_toolchain")),
    str(Label("//tests/toolchains/variant_a:toolchain")),
    str(Label("//tests/toolchains/variant_b:toolchain")),
]

def _variant_test(name, variant, testing_aspect):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["variant.thrift"])
    analysis_test(
        name = name,
        impl = lambda env, target: _variant_tree_impl(env, target, variant),
        target = name + "_subject",
        testing_aspect = testing_aspect,
        config_settings = {"//command_line_option:extra_toolchains": _VARIANT_TOOLCHAINS},
    )

def _variant_tree_impl(env, target, variant):
    tree = "{package}/_cc_thrift_%s/{name}/tests/cc/variants/variant/gen/tests/cc/variants/gen-cpp2" % variant
    env.expect.that_target(target).action_generating(tree).mnemonic().equals("ThriftCcGen")

def _test_variant_a_output_directory(name):
    _variant_test(name, "variant_a", _VARIANT_A_ACTIONS)

def _test_variant_b_output_directory(name):
    _variant_test(name, "variant_b", _VARIANT_B_ACTIONS)

def _test_aspect_name_error(env):
    env.expect.that_str(aspect_name_error("variant_a")).equals("")
    env.expect.that_str(aspect_name_error("v2")).equals("")
    env.expect.that_str(aspect_name_error("cc")).equals("cc_thrift_aspect name \"cc\" is reserved for default_cc_thrift_aspect")
    for invalid in ["", "Variant", "variant-a", "a/b", "a b"]:
        env.expect.that_str(aspect_name_error(invalid)).equals("cc_thrift_aspect name %r must match [a-z0-9_]+" % invalid)

def variant_test_suite(name):
    """Declares the tests for aspect variants.

    Args:
        name: name of the test suite.
    """
    test_suite(
        name = name,
        tests = [_test_variant_a_output_directory, _test_variant_b_output_directory],
        basic_tests = [_test_aspect_name_error],
    )

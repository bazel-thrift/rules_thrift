"""Analysis tests for the checks in the init of ThriftInfo, CcThriftInfo and CcThriftHintInfo."""

load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("@rules_testing//lib:analysis_test.bzl", "analysis_test")
load("@rules_testing//lib:test_suite.bzl", "test_suite")
load("@rules_testing//lib:truth.bzl", "matching")
load("@rules_testing//lib:util.bzl", "util")
load("//cc:defs.bzl", "CcThriftHintInfo", "CcThriftInfo")
load("//thrift:defs.bzl", "ThriftInfo")

def _thrift_info_fields(ctx):
    return {
        "direct_sources": [ctx.file.src],
        "transitive_sources": depset([ctx.file.src]),
        "include_root": ".",
        "transitive_include_roots": depset(["."]),
        "generator_options": {"mstch_cpp2": ["json"]},
    }

def _cc_thrift_info_fields(ctx):
    return {
        "cc_info": CcInfo(),
        "archives": depset(),
        "generated_sources": depset([ctx.file.src]),
    }

_BAD_THRIFT_INFO = {
    "direct_sources": ("direct_sources_not_list", depset()),
    "direct_sources element": ("direct_sources_element_not_file", ["valid.thrift"]),
    "transitive_sources": ("transitive_sources_not_depset", []),
    "include_root": ("include_root_not_string", None),
    "transitive_include_roots": ("transitive_include_roots_not_depset", ["."]),
    "generator_options": ("generator_options_not_dict", []),
    "generator_options key": ("generator_options_key_not_string", {1: ["json"]}),
    'generator_options["mstch_cpp2"]': ("generator_options_value_not_list", {"mstch_cpp2": "json"}),
    'generator_options["mstch_cpp2"] element': ("generator_options_option_not_string", {"mstch_cpp2": [1]}),
}

_BAD_CC_THRIFT_INFO = {
    "cc_info": ("cc_info_not_cc_info", struct()),
    "archives": ("archives_not_depset", []),
    "generated_sources": ("generated_sources_not_depset", []),
}

_BAD_CC_THRIFT_HINT_INFO = {
    "cc_info": ("cc_info_not_cc_info", struct()),
}

_PROVIDERS = {
    "CcThriftHintInfo": (CcThriftHintInfo, _BAD_CC_THRIFT_HINT_INFO),
    "CcThriftInfo": (CcThriftInfo, _BAD_CC_THRIFT_INFO),
    "ThriftInfo": (ThriftInfo, _BAD_THRIFT_INFO),
}

def _field_of(message_field):
    return message_field.split("[")[0].split(" ")[0]

def _bad_provider_impl(ctx):
    constructor, cases = _PROVIDERS[ctx.attr.provider]
    if ctx.attr.provider == "ThriftInfo":
        fields = _thrift_info_fields(ctx)
    elif ctx.attr.provider == "CcThriftInfo":
        fields = _cc_thrift_info_fields(ctx)
    else:
        fields = {"cc_info": CcInfo()}
    for message_field, (case, value) in cases.items():
        if case == ctx.attr.case:
            fields[_field_of(message_field)] = value
    return [constructor(**fields)]

_bad_provider = rule(
    implementation = _bad_provider_impl,
    attrs = {
        "case": attr.string(),
        "provider": attr.string(values = ["ThriftInfo", "CcThriftInfo", "CcThriftHintInfo"]),
        "src": attr.label(allow_single_file = True, default = "valid.thrift"),
    },
)

def _failure_test(name, provider, case, message):
    util.helper_target(_bad_provider, name = name + "_subject", provider = provider, case = case)
    analysis_test(
        name = name,
        impl = lambda env, target: env.expect.that_target(target).failures().contains_predicate(
            matching.str_matches("*%s.%s must be a *" % (provider, message)),
        ),
        target = name + "_subject",
        expect_failure = True,
    )

def _valid_test(name, provider):
    util.helper_target(_bad_provider, name = name + "_subject", provider = provider, case = "")
    analysis_test(
        name = name,
        impl = lambda env, target: env.expect.that_target(target).has_provider(
            _PROVIDERS[provider][0],
        ),
        target = name + "_subject",
    )

def provider_test_suite(name):
    """Declares one analysis test for each check in the provider constructors.

    Args:
        name: name of the test suite.
    """
    tests = []
    for provider, (_, cases) in _PROVIDERS.items():
        valid = "test_valid_%s" % provider.lower()
        _valid_test(valid, provider)
        tests.append(valid)
        for message_field, (case, _) in cases.items():
            test_name = "test_%s_%s" % (provider.lower(), case)
            _failure_test(test_name, provider, case, message_field)
            tests.append(test_name)
    native.test_suite(name = name, tests = tests)

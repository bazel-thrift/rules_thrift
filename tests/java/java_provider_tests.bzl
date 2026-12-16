"""Analysis tests for the checks in the init of JavaThriftInfo and JavaThriftToolchainInfo."""

load("@rules_java//java/common:java_info.bzl", "JavaInfo")
load("@rules_testing//lib:analysis_test.bzl", "analysis_test")
load("@rules_testing//lib:truth.bzl", "matching")
load("@rules_testing//lib:util.bzl", "util")
load("//java:defs.bzl", "JavaThriftInfo", "JavaThriftToolchainInfo")

_BAD_JAVA_THRIFT_INFO = {
    "java_info": ("java_info_not_java_info", struct()),
    "srcjars": ("srcjars_not_depset", []),
}

_BAD_JAVA_THRIFT_TOOLCHAIN_INFO = {
    "generator": ("generator_not_string", None),
    "generator_options": ("generator_options_not_list", "a=b"),
    "runtime": ("runtime_not_java_info", struct()),
    "javacopts": ("javacopts_not_list", "-g"),
    "include_path_validator": ("include_path_validator_not_files_to_run", "validator"),
}

_PROVIDERS = {
    "JavaThriftInfo": (JavaThriftInfo, _BAD_JAVA_THRIFT_INFO),
    "JavaThriftToolchainInfo": (JavaThriftToolchainInfo, _BAD_JAVA_THRIFT_TOOLCHAIN_INFO),
}

def _valid_fields(ctx):
    java_info = ctx.attr.runtime[JavaInfo]
    if ctx.attr.provider == "JavaThriftInfo":
        return {"java_info": java_info, "srcjars": depset()}
    return {
        "generator": "java",
        "generator_options": [],
        "runtime": java_info,
        "javacopts": [],
        "include_path_validator": ctx.attr.validator[DefaultInfo].files_to_run,
    }

def _bad_provider_impl(ctx):
    constructor, cases = _PROVIDERS[ctx.attr.provider]
    fields = _valid_fields(ctx)
    for field, (case, value) in cases.items():
        if case == ctx.attr.case:
            fields[field] = value
    return [constructor(**fields)]

_bad_provider = rule(
    implementation = _bad_provider_impl,
    attrs = {
        "case": attr.string(),
        "provider": attr.string(values = _PROVIDERS.keys()),
        "runtime": attr.label(default = "//tests/toolchains:fake_java_runtime", providers = [JavaInfo]),
        "validator": attr.label(default = "//tests/toolchains:fake_validator", executable = True, cfg = "exec"),
    },
)

def _failure_test(name, provider, case, field):
    util.helper_target(_bad_provider, name = name + "_subject", provider = provider, case = case)
    analysis_test(
        name = name,
        impl = lambda env, target: env.expect.that_target(target).failures().contains_predicate(
            matching.str_matches("*%s.%s must be a *" % (provider, field)),
        ),
        target = name + "_subject",
        expect_failure = True,
    )

def _valid_test(name, provider):
    util.helper_target(_bad_provider, name = name + "_subject", provider = provider, case = "")
    analysis_test(
        name = name,
        impl = lambda env, target: env.expect.that_target(target).has_provider(_PROVIDERS[provider][0]),
        target = name + "_subject",
    )

def java_provider_test_suite(name):
    """Declares one analysis test for each check in the Java provider constructors.

    Args:
        name: name of the test suite.
    """
    tests = []
    for provider, (_, cases) in _PROVIDERS.items():
        valid = "test_valid_%s" % provider.lower()
        _valid_test(valid, provider)
        tests.append(valid)
        for field, (case, _) in cases.items():
            test_name = "test_%s_%s" % (provider.lower(), case)
            _failure_test(test_name, provider, case, field)
            tests.append(test_name)
    native.test_suite(name = name, tests = tests)

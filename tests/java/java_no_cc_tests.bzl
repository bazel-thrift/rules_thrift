"""Analysis tests for java_thrift_library on a platform with no C++ toolchain."""

load("@rules_java//java/common:java_info.bzl", "JavaInfo")
load("@rules_testing//lib:analysis_test.bzl", "analysis_test", "test_suite")
load("@rules_testing//lib:util.bzl", "util")
load("//java:defs.bzl", "java_thrift_library")
load("//thrift:defs.bzl", "thrift_library")

_TOOLCHAINS = [
    str(Label("//tests/toolchains:fake_thrift_toolchain")),
    str(Label("//tests/java/no_cc:default_validator_java_thrift_toolchain")),
    str(Label("//tests/java/no_cc:java_toolchain_default_definition")),
]

def _no_cc_test(name, impl, target, platform, host_os):
    analysis_test(
        name = name,
        impl = impl,
        target = target,
        config_settings = {
            "//command_line_option:extra_execution_platforms": [str(platform)],
            "//command_line_option:extra_toolchains": _TOOLCHAINS,
            "//command_line_option:platforms": [str(platform)],
        },
        attr_values = {"target_compatible_with": [host_os]},
    )

def _subject(name):
    util.helper_target(thrift_library, name = name + "_base", srcs = ["other.thrift"])
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"], deps = [name + "_base"])
    util.helper_target(java_thrift_library, name = name + "_subject", deps = [name + "_thrift", name + "_base"])
    return name + "_subject"

def _test_no_cc_on_macos_host(name):
    _no_cc_test(name, _test_no_cc_impl, _subject(name), Label("//tests/java/no_cc:linux_x86_64"), "@platforms//os:macos")

def _test_no_cc_on_other_hosts(name):
    _no_cc_test(name, _test_no_cc_impl, _subject(name), Label("//tests/java/no_cc:macos_arm64"), "@platforms//os:linux")

def _test_no_cc_impl(env, target):
    env.expect.that_target(target).has_provider(JavaInfo)

def java_no_cc_test_suite(name):
    """Declares tests that java_thrift_library needs no C++ toolchain.

    The execution and target platform is one that the C++ toolchains of the host do not cover, so
    any C++ tool in the graph of java_thrift_library fails analysis. The Java toolchain is the
    prebuilt default one but for its proguard_allowlister, a py_binary that needs a C++ toolchain
    itself: java_library needs none with it, and java_thrift_library must not either.

    Args:
        name: name of the test suite.
    """
    test_suite(
        name = name,
        tests = [
            _test_no_cc_on_macos_host,
            _test_no_cc_on_other_hosts,
        ],
    )

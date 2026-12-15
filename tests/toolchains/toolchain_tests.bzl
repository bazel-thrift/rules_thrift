"""Analysis tests for the test toolchains that the other tests activate."""

load("@rules_testing//lib:analysis_test.bzl", "analysis_test", "test_suite")

def _test_fake_thrift(name):
    analysis_test(name = name, impl = _test_fake_thrift_impl, target = ":fake_thrift")

def _test_fake_thrift_impl(env, target):
    thrift = target[platform_common.ToolchainInfo].thrift
    env.expect.that_str(thrift.compiler.executable.basename).equals("fake_compiler.sh")
    env.expect.that_collection(thrift.compiler_flags).contains_exactly(["--strict"])

def _test_fake_cc_thrift(name):
    analysis_test(name = name, impl = _test_fake_cc_thrift_impl, target = ":fake_cc_thrift")

def _test_fake_cc_thrift_impl(env, target):
    cc_thrift = target[platform_common.ToolchainInfo].cc_thrift
    env.expect.that_str(cc_thrift.generator).equals("mstch_cpp2")
    env.expect.that_str(cc_thrift.output_dir).equals("gen-cpp2")

def toolchain_test_suite(name):
    """Declares the analysis tests for the test toolchains.

    Args:
        name: name of the test suite.
    """
    test_suite(
        name = name,
        tests = [
            _test_fake_thrift,
            _test_fake_cc_thrift,
        ],
    )

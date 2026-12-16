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

def _test_fake_py_thrift(name):
    analysis_test(name = name, impl = _test_fake_py_thrift_impl, target = ":fake_py_thrift")

def _test_fake_py_thrift_impl(env, target):
    py_thrift = target[platform_common.ToolchainInfo].py_thrift
    env.expect.that_str(py_thrift.generator).equals("py")
    env.expect.that_collection(py_thrift.generator_options).contains_exactly(["enum", "type_hints"])
    env.expect.that_str(py_thrift.pyi_generator).equals("")
    env.expect.that_bool(py_thrift.strip_empty_init_files).equals(True)

def _test_fake_py_thrift_dual(name):
    analysis_test(name = name, impl = _test_fake_py_thrift_dual_impl, target = ":fake_py_thrift_dual")

def _test_fake_py_thrift_dual_impl(env, target):
    py_thrift = target[platform_common.ToolchainInfo].py_thrift
    env.expect.that_str(py_thrift.generator).equals("py")
    env.expect.that_str(py_thrift.pyi_generator).equals("mstch_pyi")
    env.expect.that_collection(py_thrift.pyi_generator_options).contains_exactly(["strict"])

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
            _test_fake_py_thrift,
            _test_fake_py_thrift_dual,
        ],
    )

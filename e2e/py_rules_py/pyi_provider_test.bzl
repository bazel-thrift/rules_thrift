"""Verifies rules_py PyInfo stub propagation without OutputGroupInfo or runtime leakage."""

load("@rules_py//py:defs.bzl", "PyInfo")
load("@rules_testing//lib:analysis_test.bzl", "analysis_test", "test_suite")

def _test_stub_py_info(name):
    analysis_test(
        name = name,
        impl = _test_stub_py_info_impl,
        target = "//:stub_demo_py",
    )

def _test_stub_py_info_impl(env, target):
    py_info = target[PyInfo]
    pyi_files = [f.short_path for f in py_info.transitive_pyi_files.to_list()]
    env.expect.that_collection(pyi_files).contains("schemas/_py_thrift_synth/greeting/pyi")
    runtime_sources = [f.short_path for f in py_info.transitive_sources.to_list()]
    env.expect.that_collection([p for p in runtime_sources if p.endswith("/pyi")]).contains_exactly([])
    env.expect.that_collection(runtime_sources).contains("schemas/_py_thrift_synth/greeting/py")
    runtime_imports = py_info.imports.to_list()
    env.expect.that_collection([p for p in runtime_imports if p.endswith("/pyi")]).contains_exactly([])
    env.expect.that_collection([p for p in runtime_imports if p.endswith("schemas/_py_thrift_synth/greeting/py")]).has_size(1)
    pyi_imports = py_info.pyi_imports.to_list()
    env.expect.that_collection([p for p in pyi_imports if p.endswith("schemas/_py_thrift_synth/greeting/pyi")]).has_size(1)
    runfiles = [f.short_path for f in target[DefaultInfo].default_runfiles.files.to_list()]
    env.expect.that_collection([p for p in runfiles if p.endswith("/pyi")]).contains_exactly([])

def pyi_provider_test_suite(name):
    test_suite(
        name = name,
        tests = [_test_stub_py_info],
    )

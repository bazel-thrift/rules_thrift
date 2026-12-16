"""Public API for provider-agnostic Python code generated from thrift."""

load(
    ":providers.bzl",
    _PyThriftInfo = "PyThriftInfo",
    _PyThriftToolchainInfo = "PyThriftToolchainInfo",
)
load(
    ":py_thrift_library.bzl",
    _default_py_thrift_aspect = "default_py_thrift_aspect",
    _default_py_thrift_stage = "default_py_thrift_stage",
    _make_py_thrift_library = "make_py_thrift_library",
    _py_thrift_aspect = "py_thrift_aspect",
    _py_thrift_stage_rule = "py_thrift_stage_rule",
)
load(":py_thrift_toolchain.bzl", _py_thrift_toolchain = "py_thrift_toolchain")

PyThriftInfo = _PyThriftInfo
PyThriftToolchainInfo = _PyThriftToolchainInfo
default_py_thrift_aspect = _default_py_thrift_aspect
default_py_thrift_stage = _default_py_thrift_stage
make_py_thrift_library = _make_py_thrift_library
py_thrift_aspect = _py_thrift_aspect
py_thrift_stage_rule = _py_thrift_stage_rule
py_thrift_toolchain = _py_thrift_toolchain

"""Public API for C++ code generated from thrift."""

load(
    ":cc_thrift_library.bzl",
    _cc_thrift_aspect = "cc_thrift_aspect",
    _cc_thrift_library = "cc_thrift_library",
    _cc_thrift_library_rule = "cc_thrift_library_rule",
    _default_cc_thrift_aspect = "default_cc_thrift_aspect",
)
load(":cc_thrift_toolchain.bzl", _cc_thrift_toolchain = "cc_thrift_toolchain")
load(":providers.bzl", _CcThriftInfo = "CcThriftInfo", _CcThriftToolchainInfo = "CcThriftToolchainInfo")

CcThriftInfo = _CcThriftInfo
CcThriftToolchainInfo = _CcThriftToolchainInfo
cc_thrift_aspect = _cc_thrift_aspect
cc_thrift_library = _cc_thrift_library
cc_thrift_library_rule = _cc_thrift_library_rule
cc_thrift_toolchain = _cc_thrift_toolchain
default_cc_thrift_aspect = _default_cc_thrift_aspect

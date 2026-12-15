"""Public API for C++ code generated from thrift."""

load(
    ":cc_thrift_library.bzl",
    _CcThriftInfo = "CcThriftInfo",
    _cc_thrift_aspect = "cc_thrift_aspect",
    _cc_thrift_library = "cc_thrift_library",
    _cc_thrift_library_rule = "cc_thrift_library_rule",
)
load(":cc_thrift_toolchain.bzl", _CcThriftToolchainInfo = "CcThriftToolchainInfo", _cc_thrift_toolchain = "cc_thrift_toolchain")

CcThriftInfo = _CcThriftInfo
CcThriftToolchainInfo = _CcThriftToolchainInfo
cc_thrift_aspect = _cc_thrift_aspect
cc_thrift_library = _cc_thrift_library
cc_thrift_library_rule = _cc_thrift_library_rule
cc_thrift_toolchain = _cc_thrift_toolchain

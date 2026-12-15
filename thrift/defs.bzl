"""Public API for describing thrift sources and compilers."""

load(":providers.bzl", _ThriftInfo = "ThriftInfo", _ThriftToolchainInfo = "ThriftToolchainInfo")
load(":thrift_library.bzl", _thrift_library = "thrift_library")
load(":thrift_toolchain.bzl", _thrift_toolchain = "thrift_toolchain")

ThriftInfo = _ThriftInfo
ThriftToolchainInfo = _ThriftToolchainInfo
thrift_library = _thrift_library
thrift_toolchain = _thrift_toolchain

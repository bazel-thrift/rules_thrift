"""Public API for Java code generated from thrift."""

load(":java_thrift_library.bzl", _java_thrift_library = "java_thrift_library")
load(":java_thrift_toolchain.bzl", _java_thrift_toolchain = "java_thrift_toolchain")
load(":providers.bzl", _JavaThriftInfo = "JavaThriftInfo", _JavaThriftToolchainInfo = "JavaThriftToolchainInfo")

JavaThriftInfo = _JavaThriftInfo
JavaThriftToolchainInfo = _JavaThriftToolchainInfo
java_thrift_library = _java_thrift_library
java_thrift_toolchain = _java_thrift_toolchain

"""Public API for Java code generated from thrift."""

load(
    ":java_thrift_library.bzl",
    _default_java_thrift_aspect = "default_java_thrift_aspect",
    _java_thrift_aspect = "java_thrift_aspect",
    _java_thrift_library = "java_thrift_library",
    _java_thrift_library_rule = "java_thrift_library_rule",
)
load(":java_thrift_toolchain.bzl", _java_thrift_toolchain = "java_thrift_toolchain")
load(":providers.bzl", _JavaThriftInfo = "JavaThriftInfo", _JavaThriftToolchainInfo = "JavaThriftToolchainInfo")

JavaThriftInfo = _JavaThriftInfo
JavaThriftToolchainInfo = _JavaThriftToolchainInfo
default_java_thrift_aspect = _default_java_thrift_aspect
java_thrift_aspect = _java_thrift_aspect
java_thrift_library = _java_thrift_library
java_thrift_library_rule = _java_thrift_library_rule
java_thrift_toolchain = _java_thrift_toolchain

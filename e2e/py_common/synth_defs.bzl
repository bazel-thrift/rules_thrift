"""Variant aspects and bridge rules for e2e tests."""

load("@rules_thrift//python:defs.bzl", "py_thrift_aspect", "py_thrift_sources_rule")

synth_py_thrift_aspect = py_thrift_aspect(
    name = "synth",
    thrift_toolchain_type = Label("//:synth_thrift_toolchain_type"),
    py_thrift_toolchain_type = Label("//:synth_py_thrift_toolchain_type"),
)

synth_py_thrift_sources = py_thrift_sources_rule(
    synth_py_thrift_aspect,
    Label("//:synth_py_thrift_toolchain_type"),
)

synth_empty_init_py_thrift_aspect = py_thrift_aspect(
    name = "synth_empty_init",
    thrift_toolchain_type = Label("//:synth_thrift_toolchain_type"),
    py_thrift_toolchain_type = Label("//:synth_empty_init_py_thrift_toolchain_type"),
)

synth_empty_init_py_thrift_sources = py_thrift_sources_rule(
    synth_empty_init_py_thrift_aspect,
    Label("//:synth_empty_init_py_thrift_toolchain_type"),
)

empty_init_py_thrift_aspect = py_thrift_aspect(
    name = "empty_init",
    py_thrift_toolchain_type = Label("//:empty_init_py_thrift_toolchain_type"),
)

empty_init_py_thrift_sources = py_thrift_sources_rule(
    empty_init_py_thrift_aspect,
    Label("//:empty_init_py_thrift_toolchain_type"),
)

"""Variant aspects and staging rules for e2e tests."""

load("@rules_thrift//python:defs.bzl", "py_thrift_aspect", "py_thrift_stage_rule")

synth_py_thrift_aspect = py_thrift_aspect(
    name = "synth",
    thrift_toolchain_type = Label("//:synth_thrift_toolchain_type"),
    py_thrift_toolchain_type = Label("//:synth_py_thrift_toolchain_type"),
)

synth_py_thrift_stage = py_thrift_stage_rule(
    synth_py_thrift_aspect,
    Label("//:synth_py_thrift_toolchain_type"),
)

synth_all_init_py_thrift_aspect = py_thrift_aspect(
    name = "synth_all_init",
    thrift_toolchain_type = Label("//:synth_thrift_toolchain_type"),
    py_thrift_toolchain_type = Label("//:synth_all_init_py_thrift_toolchain_type"),
)

synth_all_init_py_thrift_stage = py_thrift_stage_rule(
    synth_all_init_py_thrift_aspect,
    Label("//:synth_all_init_py_thrift_toolchain_type"),
)

all_init_py_thrift_aspect = py_thrift_aspect(
    name = "all_init",
    py_thrift_toolchain_type = Label("//:all_init_py_thrift_toolchain_type"),
)

all_init_py_thrift_stage = py_thrift_stage_rule(
    all_init_py_thrift_aspect,
    Label("//:all_init_py_thrift_toolchain_type"),
)

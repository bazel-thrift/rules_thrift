"""Synthetic dual-generator aspect and staging rule for testing .pyi plumbing."""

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

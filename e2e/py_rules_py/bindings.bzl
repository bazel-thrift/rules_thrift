"""Layer 1 pure-Starlark bindings for e2e/py_rules_py."""

load("@py_common//:synth_defs.bzl", "all_init_py_thrift_stage", "synth_all_init_py_thrift_stage", "synth_py_thrift_stage")
load("@rules_py//py:defs.bzl", "py_library")
load("@rules_thrift//python:defs.bzl", "make_py_thrift_library")

layer1_py_thrift_library = make_py_thrift_library(
    py_library = py_library,
    pyi_srcs_attr = "srcs",
    runtime = [Label("//:apache_thrift_runtime")],
)

all_init_py_thrift_library = make_py_thrift_library(
    py_library = py_library,
    pyi_srcs_attr = "srcs",
    runtime = [Label("//:apache_thrift_runtime")],
    stage_rule = all_init_py_thrift_stage,
)

synth_py_thrift_library = make_py_thrift_library(
    py_library = py_library,
    pyi_srcs_attr = "srcs",
    stage_rule = synth_py_thrift_stage,
)

synth_all_init_py_thrift_library = make_py_thrift_library(
    py_library = py_library,
    pyi_srcs_attr = "srcs",
    stage_rule = synth_all_init_py_thrift_stage,
)

inline_synth_py_thrift_library = make_py_thrift_library(
    py_library = py_library,
    stage_rule = synth_py_thrift_stage,
    type_deps_attr = None,
)

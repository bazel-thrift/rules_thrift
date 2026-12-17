"""Layer 1 pure-Starlark bindings for e2e/py_rules_py."""

load(
    "@py_common//:synth_defs.bzl",
    "empty_init_py_thrift_sources",
    "synth_empty_init_py_thrift_sources",
    "synth_py_thrift_sources",
)
load("@rules_py//py:defs.bzl", "py_library")
load("@rules_thrift//python:defs.bzl", "make_py_thrift_library")

layer1_py_thrift_library = make_py_thrift_library(
    py_library = py_library,
    pyi_srcs_attr = "srcs",
    runtime = [Label("//:apache_thrift_runtime")],
)

empty_init_py_thrift_library = make_py_thrift_library(
    aspect_name = "empty_init",
    py_library = py_library,
    pyi_srcs_attr = "srcs",
    runtime = [Label("//:apache_thrift_runtime")],
    sources_rule = empty_init_py_thrift_sources,
)

synth_py_thrift_library = make_py_thrift_library(
    aspect_name = "synth",
    py_library = py_library,
    pyi_srcs_attr = "srcs",
    sources_rule = synth_py_thrift_sources,
)

synth_empty_init_py_thrift_library = make_py_thrift_library(
    aspect_name = "synth_empty_init",
    py_library = py_library,
    pyi_srcs_attr = "srcs",
    sources_rule = synth_empty_init_py_thrift_sources,
)

inline_synth_py_thrift_library = make_py_thrift_library(
    aspect_name = "synth",
    py_library = py_library,
    sources_rule = synth_py_thrift_sources,
    type_deps_attr = None,
)

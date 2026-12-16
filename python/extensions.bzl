"""Bzlmod module extension that binds py_thrift_library to the consumer's py_library rule."""

_PYTHON_DEFS_LABEL = Label("//python:defs.bzl")

def _canonical_label(label):
    return "@@%s//%s:%s" % (label.repo_name, label.package, label.name)

def _py_binding_repo_impl(rctx):
    rctx.file(
        "BUILD.bazel",
        """load("@bazel_skylib//:bzl_library.bzl", "bzl_library")

bzl_library(
    name = "defs",
    srcs = ["defs.bzl"],
    visibility = ["//visibility:public"],
    deps = ["%s"],
)
""" % _canonical_label(Label("//python:defs")),
    )
    runtime_expr = ", ".join(["Label(%r)" % r for r in rctx.attr.runtime])
    type_deps_expr = repr(rctx.attr.type_deps_attr) if rctx.attr.type_deps_attr else "None"
    rctx.file(
        "defs.bzl",
        """\"\"\"Generated py_thrift_library binding.\"\"\"

load("{python_defs}", "make_py_thrift_library")
load("{py_library_bzl}", _py_library = "{py_library_symbol}")

py_thrift_library = make_py_thrift_library(
    py_library = _py_library,
    runtime = [{runtime}],
    pyi_srcs_attr = {pyi_srcs_attr},
    type_deps_attr = {type_deps_attr},
)
""".format(
            python_defs = _canonical_label(_PYTHON_DEFS_LABEL),
            py_library_bzl = rctx.attr.py_library_bzl,
            py_library_symbol = rctx.attr.py_library_symbol,
            runtime = runtime_expr,
            pyi_srcs_attr = repr(rctx.attr.pyi_srcs_attr),
            type_deps_attr = type_deps_expr,
        ),
    )

_py_binding_repo = repository_rule(
    implementation = _py_binding_repo_impl,
    attrs = {
        "py_library_bzl": attr.string(mandatory = True),
        "py_library_symbol": attr.string(mandatory = True),
        "runtime": attr.string_list(default = []),
        "pyi_srcs_attr": attr.string(default = "pyi_srcs"),
        "type_deps_attr": attr.string(default = "pyi_deps"),
    },
)

def _python_extension_impl(mctx):
    bindings = {}
    for mod in mctx.modules:
        seen_in_mod = {}
        for tag in mod.tags.bind:
            if not tag.name:
                fail("Module %s passed an empty name to python.bind." % mod.name)
            if tag.name in seen_in_mod:
                fail("Module %s calls python.bind(name = %r) more than once." % (mod.name, tag.name))
            seen_in_mod[tag.name] = True
            if tag.name not in bindings:
                if not tag.py_library_symbol:
                    fail("Module %s passed an empty py_library_symbol to python.bind(name = %r)." % (mod.name, tag.name))
                if tag.type_deps_attr and not tag.pyi_srcs_attr:
                    fail("Module %s passed an empty pyi_srcs_attr while type_deps_attr = %r in python.bind(name = %r)." % (mod.name, tag.type_deps_attr, tag.name))
                bindings[tag.name] = struct(
                    py_library_bzl = _canonical_label(tag.py_library),
                    py_library_symbol = tag.py_library_symbol,
                    runtime = [_canonical_label(r) for r in tag.runtime],
                    pyi_srcs_attr = tag.pyi_srcs_attr,
                    type_deps_attr = tag.type_deps_attr,
                )

    for repo_name, cfg in bindings.items():
        _py_binding_repo(
            name = repo_name,
            py_library_bzl = cfg.py_library_bzl,
            py_library_symbol = cfg.py_library_symbol,
            runtime = cfg.runtime,
            pyi_srcs_attr = cfg.pyi_srcs_attr,
            type_deps_attr = cfg.type_deps_attr,
        )

    return mctx.extension_metadata(reproducible = True)

python = module_extension(
    implementation = _python_extension_impl,
    doc = """Binds py_thrift_library to the consumer's Python ruleset without adding a Python
ruleset dependency to rules_thrift.

The root module takes precedence if multiple modules bind the same repository name.""",
    tag_classes = {
        "bind": tag_class(
            doc = """Generates a repository exporting py_thrift_library bound to the given py_library.""",
            attrs = {
                "name": attr.string(
                    default = "rules_thrift_python",
                    doc = "Name of the generated repository (import with use_repo).",
                ),
                "py_library": attr.label(
                    mandatory = True,
                    doc = "Label of the .bzl file exporting the consumer's py_library rule.",
                ),
                "py_library_symbol": attr.string(
                    default = "py_library",
                    doc = "Symbol name to load from py_library.",
                ),
                "runtime": attr.label_list(
                    default = [],
                    doc = "Python runtime library targets passed to py_library(deps = ...).",
                ),
                "pyi_srcs_attr": attr.string(
                    default = "pyi_srcs",
                    doc = "Attribute name on the private stub py_library receiving staged .pyi files (for example pyi_srcs or srcs). Ignored when type_deps_attr is empty.",
                ),
                "type_deps_attr": attr.string(
                    default = "pyi_deps",
                    doc = "Attribute name on py_library for type-checking-only dependencies (for example pyi_deps or type_deps). Pass empty string for PEP 561 inline staging in srcs.",
                ),
            },
        ),
    },
)

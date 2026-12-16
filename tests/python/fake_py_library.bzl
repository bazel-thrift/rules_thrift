"""Fake provider-agnostic Python library rules covering all four attribute shapes."""

FakePyCaptureInfo = provider(
    doc = "Captures attributes passed to a fake Python library rule.",
    fields = {
        "srcs_files": "list[File]: files from srcs.",
        "srcs_runfiles": "list[File]: default_runfiles from srcs targets.",
        "pyi_srcs_files": "list[File]: files from pyi_srcs when supported.",
        "type_dep_imports": "list[str]: imports declared on type-only dep targets.",
        "type_dep_files": "list[File]: files carried by type-only dep targets.",
        "type_dep_runfiles": "list[File]: default_runfiles carried by type-only dep targets.",
        "imports": "list[str]: runtime imports attribute.",
        "deps_labels": "list[str]: labels passed in deps.",
        "data_files": "list[File]: files passed in data.",
    },
)

def _fake_py_impl(ctx):
    srcs_files = list(ctx.files.srcs)
    srcs_runfiles = [
        f
        for target in ctx.attr.srcs
        for f in target[DefaultInfo].default_runfiles.files.to_list()
    ]
    pyi_srcs_files = list(getattr(ctx.files, "pyi_srcs", []))
    type_targets = list(getattr(ctx.attr, "pyi_deps", [])) + list(getattr(ctx.attr, "type_deps", []))
    type_dep_imports = []
    type_dep_files = []
    type_dep_runfiles = []
    for target in type_targets:
        info = target[FakePyCaptureInfo]
        type_dep_imports.extend(info.imports)
        type_dep_files.extend(info.pyi_srcs_files + info.srcs_files)
        type_dep_runfiles.extend(info.srcs_runfiles)
    return [
        DefaultInfo(files = depset(srcs_files + pyi_srcs_files)),
        FakePyCaptureInfo(
            srcs_files = srcs_files,
            srcs_runfiles = srcs_runfiles,
            pyi_srcs_files = pyi_srcs_files,
            type_dep_imports = type_dep_imports,
            type_dep_files = type_dep_files,
            type_dep_runfiles = type_dep_runfiles,
            imports = list(ctx.attr.imports),
            deps_labels = [str(dep.label) for dep in ctx.attr.deps],
            data_files = list(ctx.files.data),
        ),
    ]

_BASE_ATTRS = {
    "srcs": attr.label_list(allow_files = True),
    "imports": attr.string_list(),
    "deps": attr.label_list(allow_files = True),
    "data": attr.label_list(allow_files = True),
}

fake_py_library_pyi_srcs_pyi_deps = rule(
    implementation = _fake_py_impl,
    attrs = dict(_BASE_ATTRS, pyi_srcs = attr.label_list(allow_files = True), pyi_deps = attr.label_list(providers = [FakePyCaptureInfo])),
    provides = [FakePyCaptureInfo],
)

fake_py_library_srcs_pyi_deps = rule(
    implementation = _fake_py_impl,
    attrs = dict(_BASE_ATTRS, pyi_deps = attr.label_list(providers = [FakePyCaptureInfo])),
    provides = [FakePyCaptureInfo],
)

fake_py_library_pyi_srcs_type_deps = rule(
    implementation = _fake_py_impl,
    attrs = dict(_BASE_ATTRS, pyi_srcs = attr.label_list(allow_files = True), type_deps = attr.label_list(providers = [FakePyCaptureInfo])),
    provides = [FakePyCaptureInfo],
)

fake_py_library_minimal = rule(
    implementation = _fake_py_impl,
    attrs = _BASE_ATTRS,
    provides = [FakePyCaptureInfo],
)

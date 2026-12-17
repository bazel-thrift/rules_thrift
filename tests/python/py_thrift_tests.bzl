"""Analysis and unit tests for the Python thrift aspect, fused compile-stage, closure validation, and macro factory."""

load("@rules_testing//lib:analysis_test.bzl", "analysis_test", "test_suite")
load("@rules_testing//lib:truth.bzl", "matching", "subjects")
load("@rules_testing//lib:util.bzl", "util")
load(
    "//python:defs.bzl",
    "PyThriftInfo",
    "default_py_thrift_aspect",
    "make_py_thrift_library",
    "py_thrift_aspect",
    "py_thrift_closure_aspect",
    "py_thrift_closure_test",
    "py_thrift_sources_rule",
)
load("//python:py_thrift_library.bzl", "aspect_name_error", "format_label")
load("//thrift:defs.bzl", "ThriftInfo", "thrift_library")
load(
    ":fake_py_library.bzl",
    "FakePyCaptureInfo",
    "fake_py_library_minimal",
    "fake_py_library_pyi_srcs_pyi_deps",
    "fake_py_library_pyi_srcs_type_deps",
    "fake_py_library_srcs_pyi_deps",
)

_FAKE_TOOLCHAINS = [
    str(Label("//tests/toolchains:fake_thrift_toolchain")),
    str(Label("//tests/toolchains:fake_py_thrift_toolchain")),
]

_DUAL_TOOLCHAINS = [
    str(Label("//tests/toolchains:fake_thrift_toolchain")),
    str(Label("//tests/toolchains:fake_py_thrift_dual_toolchain")),
]

_ASPECT_ACTIONS = util.make_testing_aspect(aspects = [default_py_thrift_aspect])
_CLOSURE_ASPECT_ACTIONS = util.make_testing_aspect(aspects = [py_thrift_closure_aspect])

_ALT_TOOLCHAIN_TYPE = Label("//tests/python:alt_toolchain_type")
_ALT_ASPECT = py_thrift_aspect(name = "alt", py_thrift_toolchain_type = _ALT_TOOLCHAIN_TYPE)
_MISMATCHED_SOURCES = py_thrift_sources_rule(_ALT_ASPECT, Label("//python:toolchain_type"))
_ALT_SOURCES = py_thrift_sources_rule(_ALT_ASPECT, _ALT_TOOLCHAIN_TYPE)

_py_lib_pyi_srcs_pyi_deps = make_py_thrift_library(
    py_library = fake_py_library_pyi_srcs_pyi_deps,
    runtime = [Label("//tests/python:fake_runtime")],
    pyi_srcs_attr = "pyi_srcs",
    type_deps_attr = "pyi_deps",
)

_py_lib_srcs_pyi_deps = make_py_thrift_library(
    py_library = fake_py_library_srcs_pyi_deps,
    runtime = [Label("//tests/python:fake_runtime")],
    pyi_srcs_attr = "srcs",
    type_deps_attr = "pyi_deps",
)

_py_lib_pyi_srcs_type_deps = make_py_thrift_library(
    py_library = fake_py_library_pyi_srcs_type_deps,
    runtime = [Label("//tests/python:fake_runtime")],
    pyi_srcs_attr = "pyi_srcs",
    type_deps_attr = "type_deps",
)

_py_lib_minimal_inline = make_py_thrift_library(
    py_library = fake_py_library_minimal,
    runtime = [Label("//tests/python:fake_runtime")],
    type_deps_attr = None,
)

_py_lib_mismatched_toolchain = make_py_thrift_library(
    py_library = fake_py_library_pyi_srcs_pyi_deps,
    sources_rule = _MISMATCHED_SOURCES,
    aspect_name = "alt",
)

_py_lib_mismatched_aspect_name = make_py_thrift_library(
    py_library = fake_py_library_pyi_srcs_pyi_deps,
    sources_rule = _ALT_SOURCES,
    aspect_name = "py",
)

def _aspect_test(name, impl, target, toolchains = _FAKE_TOOLCHAINS, expect_failure = False):
    analysis_test(
        name = name,
        impl = impl,
        target = target,
        testing_aspect = _ASPECT_ACTIONS,
        config_settings = {"//command_line_option:extra_toolchains": toolchains},
        expect_failure = expect_failure,
    )

def _test_aspect_single_pass(name):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"])
    _aspect_test(name, _test_aspect_single_pass_impl, name + "_subject")

def _test_aspect_single_pass_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftPyGen")
    env.expect.that_str(action.actual.argv[0]).contains("tests/toolchains/fake_stager.sh")
    env.expect.that_str(action.actual.argv[1]).equals("compile-stage")
    outputs = [f.short_path for f in action.actual.outputs.to_list()]
    env.expect.that_collection(outputs).contains_exactly([
        "tests/python/_py_thrift_py/test_aspect_single_pass_subject/py",
        "tests/python/_py_thrift_py/test_aspect_single_pass_subject/py.manifest",
        "tests/python/_py_thrift_py/test_aspect_single_pass_subject/pyi",
        "tests/python/_py_thrift_py/test_aspect_single_pass_subject/pyi.manifest",
    ])
    pyi_actions = [a for a in target.actions if a.mnemonic == "ThriftPyiGen"]
    env.expect.that_collection(pyi_actions).has_size(0)
    stage_actions = [a for a in target.actions if a.mnemonic == "ThriftPyStage"]
    env.expect.that_collection(stage_actions).has_size(0)
    info = target[PyThriftInfo]
    env.expect.that_collection([f.short_path for f in info.generated_sources.to_list()]).contains_exactly([
        "tests/python/_py_thrift_py/test_aspect_single_pass_subject/py",
    ])
    env.expect.that_collection([f.short_path for f in info.generated_stubs.to_list()]).contains_exactly([
        "tests/python/_py_thrift_py/test_aspect_single_pass_subject/pyi",
    ])

def _test_aspect_dual_generator(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        generator_options = {
            "mstch_pyi": ["custom_flag"],
            "py": ["slots"],
        },
    )
    _aspect_test(name, _test_aspect_dual_generator_impl, name + "_subject", toolchains = _DUAL_TOOLCHAINS)

def _test_aspect_dual_generator_impl(env, target):
    py_action = env.expect.that_target(target).action_named("ThriftPyGen")
    env.expect.that_collection([f.short_path for f in py_action.actual.outputs.to_list()]).contains_exactly([
        "tests/python/_py_thrift_py/test_aspect_dual_generator_subject/py",
        "tests/python/_py_thrift_py/test_aspect_dual_generator_subject/py.manifest",
    ])
    pyi_action = env.expect.that_target(target).action_named("ThriftPyiGen")
    env.expect.that_collection([f.short_path for f in pyi_action.actual.outputs.to_list()]).contains_exactly([
        "tests/python/_py_thrift_py/test_aspect_dual_generator_subject/pyi",
        "tests/python/_py_thrift_py/test_aspect_dual_generator_subject/pyi.manifest",
    ])
    info = target[PyThriftInfo]
    env.expect.that_collection([f.short_path for f in info.generated_sources.to_list()]).contains_exactly([
        "tests/python/_py_thrift_py/test_aspect_dual_generator_subject/py",
    ])
    env.expect.that_collection([f.short_path for f in info.generated_stubs.to_list()]).contains_exactly([
        "tests/python/_py_thrift_py/test_aspect_dual_generator_subject/pyi",
    ])

def _test_strip_include_prefix_and_root_package(name):
    util.helper_target(
        thrift_library,
        name = name + "_dep",
        srcs = ["dep.thrift"],
        strip_include_prefix = ".",
    )
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        deps = [name + "_dep", "//:root_package_fixture"],
    )
    _aspect_test(name, _test_strip_include_prefix_and_root_package_impl, name + "_subject")

def _test_strip_include_prefix_and_root_package_impl(env, target):
    env.expect.that_target(target).action_named("ThriftPyGen")
    info = target[PyThriftInfo]
    env.expect.that_collection([f.short_path for f in info.generated_sources.to_list()]).contains_exactly([
        "_py_thrift_py/root_package_fixture/py",
        "tests/python/_py_thrift_py/test_strip_include_prefix_and_root_package_dep/py",
        "tests/python/_py_thrift_py/test_strip_include_prefix_and_root_package_subject/py",
    ])

def _test_same_basename_subdirs(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["dup/a/same.thrift", "dup/b/same.thrift"],
    )
    _aspect_test(name, _test_same_basename_subdirs_impl, name + "_subject")

def _test_same_basename_subdirs_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftPyGen")
    inputs = [f.short_path for f in action.actual.inputs.to_list()]
    env.expect.that_collection(inputs).contains("tests/python/dup/a/same.thrift")
    env.expect.that_collection(inputs).contains("tests/python/dup/b/same.thrift")
    info = target[PyThriftInfo]
    env.expect.that_collection([f.short_path for f in info.generated_sources.to_list()]).contains_exactly([
        "tests/python/_py_thrift_py/test_same_basename_subdirs_subject/py",
    ])

def _test_matrix_pyi_srcs_pyi_deps(name):
    util.helper_target(thrift_library, name = name + "_dep_thrift", srcs = ["dep.thrift"])
    util.helper_target(
        thrift_library,
        name = name + "_thrift",
        srcs = ["default.thrift"],
        deps = [name + "_dep_thrift"],
    )
    _py_lib_pyi_srcs_pyi_deps(
        name = name + "_dep_py",
        thrift = name + "_dep_thrift",
        tags = ["manual"],
    )
    _py_lib_pyi_srcs_pyi_deps(
        name = name + "_subject",
        thrift = name + "_thrift",
        deps = [name + "_dep_py"],
        data = ["dep.thrift"],
        tags = ["manual"],
    )
    analysis_test(
        name = name,
        impl = _test_matrix_pyi_srcs_pyi_deps_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _DUAL_TOOLCHAINS},
    )

def _test_matrix_pyi_srcs_pyi_deps_impl(env, target):
    info = target[FakePyCaptureInfo]
    env.expect.that_collection([f.short_path for f in info.srcs_files]).contains_exactly([
        "tests/python/_py_thrift_py/test_matrix_pyi_srcs_pyi_deps_thrift/py",
    ])
    env.expect.that_collection([f.short_path for f in info.srcs_runfiles]).contains_exactly([
        "tests/python/_py_thrift_py/test_matrix_pyi_srcs_pyi_deps_thrift/py",
    ])
    env.expect.that_collection(info.imports).contains_exactly([
        "_py_thrift_py/test_matrix_pyi_srcs_pyi_deps_thrift/py",
    ])
    env.expect.that_collection(info.type_dep_imports).contains_exactly([
        "_py_thrift_py/test_matrix_pyi_srcs_pyi_deps_thrift/pyi",
    ])
    env.expect.that_collection([f.short_path for f in info.type_dep_files]).contains_exactly([
        "tests/python/_py_thrift_py/test_matrix_pyi_srcs_pyi_deps_thrift/pyi",
    ])
    env.expect.that_collection(info.type_dep_runfiles).has_size(0)
    env.expect.that_collection(info.deps_labels).contains_exactly([
        str(Label("//tests/python:test_matrix_pyi_srcs_pyi_deps_dep_py")),
        str(Label("//tests/python:fake_runtime")),
    ])
    env.expect.that_collection([f.short_path for f in info.data_files]).contains_exactly([
        "tests/python/dep.thrift",
    ])

def _test_matrix_srcs_pyi_deps(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    _py_lib_srcs_pyi_deps(
        name = name + "_subject",
        thrift = name + "_thrift",
        tags = ["manual"],
    )
    analysis_test(
        name = name,
        impl = _test_matrix_srcs_pyi_deps_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _DUAL_TOOLCHAINS},
    )

def _test_matrix_srcs_pyi_deps_impl(env, target):
    info = target[FakePyCaptureInfo]
    env.expect.that_collection(info.imports).contains_exactly([
        "_py_thrift_py/test_matrix_srcs_pyi_deps_thrift/py",
    ])
    env.expect.that_collection(info.type_dep_imports).contains_exactly([
        "_py_thrift_py/test_matrix_srcs_pyi_deps_thrift/pyi",
    ])
    env.expect.that_collection([f.short_path for f in info.type_dep_files]).contains_exactly([
        "tests/python/_py_thrift_py/test_matrix_srcs_pyi_deps_thrift/pyi",
    ])
    env.expect.that_collection(info.type_dep_runfiles).has_size(0)

def _test_matrix_pyi_srcs_type_deps(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    _py_lib_pyi_srcs_type_deps(
        name = name + "_subject",
        thrift = name + "_thrift",
        tags = ["manual"],
    )
    analysis_test(
        name = name,
        impl = _test_matrix_pyi_srcs_type_deps_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _DUAL_TOOLCHAINS},
    )

def _test_matrix_pyi_srcs_type_deps_impl(env, target):
    info = target[FakePyCaptureInfo]
    env.expect.that_collection(info.imports).contains_exactly([
        "_py_thrift_py/test_matrix_pyi_srcs_type_deps_thrift/py",
    ])
    env.expect.that_collection(info.type_dep_imports).contains_exactly([
        "_py_thrift_py/test_matrix_pyi_srcs_type_deps_thrift/pyi",
    ])
    env.expect.that_collection([f.short_path for f in info.type_dep_files]).contains_exactly([
        "tests/python/_py_thrift_py/test_matrix_pyi_srcs_type_deps_thrift/pyi",
    ])
    env.expect.that_collection(info.type_dep_runfiles).has_size(0)

def _test_matrix_minimal_inline(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    _py_lib_minimal_inline(
        name = name + "_subject",
        thrift = name + "_thrift",
        tags = ["manual"],
    )
    analysis_test(
        name = name,
        impl = _test_matrix_minimal_inline_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _DUAL_TOOLCHAINS},
    )

def _test_matrix_minimal_inline_impl(env, target):
    info = target[FakePyCaptureInfo]
    env.expect.that_collection([f.short_path for f in info.srcs_files]).contains_exactly([
        "tests/python/_py_thrift_py/test_matrix_minimal_inline_thrift/inline",
    ])
    env.expect.that_collection([f.short_path for f in info.srcs_runfiles]).contains_exactly([
        "tests/python/_py_thrift_py/test_matrix_minimal_inline_thrift/inline",
    ])
    env.expect.that_collection(info.imports).contains_exactly([
        "_py_thrift_py/test_matrix_minimal_inline_thrift/inline",
    ])
    env.expect.that_collection(info.type_dep_imports).has_size(0)
    env.expect.that_collection(info.type_dep_files).has_size(0)

def _test_deps_select_supported(name):
    util.helper_target(thrift_library, name = name + "_dep_thrift", srcs = ["dep.thrift"])
    util.helper_target(
        thrift_library,
        name = name + "_thrift",
        srcs = ["default.thrift"],
        deps = [name + "_dep_thrift"],
    )
    _py_lib_pyi_srcs_pyi_deps(
        name = name + "_dep_py",
        thrift = name + "_dep_thrift",
        tags = ["manual"],
    )
    _py_lib_pyi_srcs_pyi_deps(
        name = name + "_subject",
        thrift = name + "_thrift",
        deps = select({"//conditions:default": [name + "_dep_py"]}),
        tags = ["manual"],
    )
    analysis_test(
        name = name,
        impl = _test_deps_select_supported_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _DUAL_TOOLCHAINS},
    )

def _test_deps_select_supported_impl(env, target):
    info = target[FakePyCaptureInfo]
    env.expect.that_collection(info.deps_labels).contains_exactly([
        str(Label("//tests/python:test_deps_select_supported_dep_py")),
        str(Label("//tests/python:fake_runtime")),
    ])

def _test_cross_package_zero_copy_imports(name):
    _py_lib_pyi_srcs_pyi_deps(
        name = name + "_subject",
        thrift = "//:root_package_fixture",
        tags = ["manual"],
    )
    analysis_test(
        name = name,
        impl = _test_cross_package_zero_copy_imports_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _DUAL_TOOLCHAINS},
    )

def _test_cross_package_zero_copy_imports_impl(env, target):
    info = target[FakePyCaptureInfo]
    env.expect.that_collection(info.imports).contains_exactly([
        "../../_py_thrift_py/root_package_fixture/py",
    ])
    env.expect.that_collection(info.type_dep_imports).contains_exactly([
        "../../_py_thrift_py/root_package_fixture/pyi",
    ])
    env.expect.that_collection([f.short_path for f in info.srcs_files]).contains_exactly([
        "_py_thrift_py/root_package_fixture/py",
    ])

def _test_linear_closure_validation_inputs(name):
    util.helper_target(thrift_library, name = name + "_t1", srcs = ["dep.thrift"])
    util.helper_target(thrift_library, name = name + "_t2", srcs = ["dup/a/same.thrift"], deps = [name + "_t1"])
    util.helper_target(thrift_library, name = name + "_t3", srcs = ["default.thrift"], deps = [name + "_t2"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p1", thrift = name + "_t1", tags = ["manual"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p2", thrift = name + "_t2", deps = [name + "_p1"], tags = ["manual"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p3", thrift = name + "_t3", deps = [name + "_p2"], tags = ["manual"])
    analysis_test(
        name = name,
        impl = _test_linear_closure_validation_inputs_impl,
        target = "_" + name + "_p3_py",
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_linear_closure_validation_inputs_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftPyValidate")
    inputs = [f.short_path for f in action.actual.inputs.to_list() if f.short_path.endswith(".closure") or f.short_path.endswith(".manifest")]
    env.expect.that_collection(inputs).contains_exactly([
        "tests/python/_py_thrift/test_linear_closure_validation_inputs_p2.py.closure",
        "tests/python/_py_thrift_py/test_linear_closure_validation_inputs_t3/py.manifest",
    ])

def _test_closure_test_rule_and_aspect(name):
    util.helper_target(thrift_library, name = name + "_t1", srcs = ["dep.thrift"])
    util.helper_target(thrift_library, name = name + "_t2", srcs = ["default.thrift"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p1", thrift = name + "_t1", tags = ["manual"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p2", thrift = name + "_t2", tags = ["manual"])
    util.helper_target(
        py_thrift_closure_test,
        name = name + "_subject",
        deps = [name + "_p1", name + "_p2"],
    )
    analysis_test(
        name = name,
        impl = _test_closure_test_rule_and_aspect_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_closure_test_rule_and_aspect_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftPyValidate")
    inputs = [f.short_path for f in action.actual.inputs.to_list() if f.short_path.endswith(".closure") or f.short_path.endswith(".manifest")]
    env.expect.that_collection(inputs).contains_exactly([
        "tests/python/_py_thrift/test_closure_test_rule_and_aspect_p1.py.closure",
        "tests/python/_py_thrift/test_closure_test_rule_and_aspect_p2.py.closure",
    ])

def _test_closure_aspect_merges_only_when_needed(name):
    util.helper_target(thrift_library, name = name + "_t1", srcs = ["dep.thrift"])
    util.helper_target(thrift_library, name = name + "_t2", srcs = ["default.thrift"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p1", thrift = name + "_t1", tags = ["manual"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p2", thrift = name + "_t2", tags = ["manual"])
    util.helper_target(
        fake_py_library_minimal,
        name = name + "_joined",
        deps = [name + "_p1", name + "_p2"],
    )
    analysis_test(
        name = name,
        impl = _test_closure_aspect_merges_only_when_needed_impl,
        target = name + "_joined",
        testing_aspect = _CLOSURE_ASPECT_ACTIONS,
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_closure_aspect_merges_only_when_needed_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftPyValidate")
    inputs = [f.short_path for f in action.actual.inputs.to_list() if f.short_path.endswith(".closure") or f.short_path.endswith(".manifest")]
    env.expect.that_collection(inputs).contains_exactly([
        "tests/python/_py_thrift/test_closure_aspect_merges_only_when_needed_p1.py.closure",
        "tests/python/_py_thrift/test_closure_aspect_merges_only_when_needed_p2.py.closure",
    ])

def _gen_py_src_impl(ctx):
    out = ctx.actions.declare_file(ctx.label.name + ".py")
    ctx.actions.write(output = out, content = "X = 1\n")
    return [DefaultInfo(files = depset([out]))]

_gen_py_src = rule(implementation = _gen_py_src_impl)

def _test_generated_src_helper_preserves_dep_closures(name):
    util.helper_target(thrift_library, name = name + "_t1", srcs = ["dep.thrift"])
    util.helper_target(thrift_library, name = name + "_t2", srcs = ["default.thrift"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p1", thrift = name + "_t1", tags = ["manual"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p2", thrift = name + "_t2", tags = ["manual"])
    util.helper_target(_gen_py_src, name = name + "_gen")
    util.helper_target(
        fake_py_library_minimal,
        name = name + "_helper",
        srcs = [name + "_gen"],
        deps = [name + "_p1", name + "_p2"],
    )
    util.helper_target(
        py_thrift_closure_test,
        name = name + "_subject",
        deps = [name + "_helper"],
    )
    analysis_test(
        name = name,
        impl = _test_generated_src_helper_preserves_dep_closures_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_generated_src_helper_preserves_dep_closures_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftPyValidate")
    inputs = [f.short_path for f in action.actual.inputs.to_list() if f.short_path.endswith(".closure") or f.short_path.endswith(".manifest")]
    env.expect.that_collection(inputs).contains_exactly([
        "tests/python/_py_thrift/test_generated_src_helper_preserves_dep_closures_p1.py.closure",
        "tests/python/_py_thrift/test_generated_src_helper_preserves_dep_closures_p2.py.closure",
    ])

def _test_generated_src_helper_closure_aspect(name):
    util.helper_target(thrift_library, name = name + "_t1", srcs = ["dep.thrift"])
    util.helper_target(thrift_library, name = name + "_t2", srcs = ["default.thrift"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p1", thrift = name + "_t1", tags = ["manual"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p2", thrift = name + "_t2", tags = ["manual"])
    util.helper_target(_gen_py_src, name = name + "_gen")
    util.helper_target(
        fake_py_library_minimal,
        name = name + "_helper",
        srcs = [name + "_gen"],
        deps = [name + "_p1", name + "_p2"],
    )
    analysis_test(
        name = name,
        impl = _test_generated_src_helper_closure_aspect_impl,
        target = name + "_helper",
        testing_aspect = _CLOSURE_ASPECT_ACTIONS,
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_generated_src_helper_closure_aspect_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftPyValidate")
    inputs = [f.short_path for f in action.actual.inputs.to_list() if f.short_path.endswith(".closure") or f.short_path.endswith(".manifest")]
    env.expect.that_collection(inputs).contains_exactly([
        "tests/python/_py_thrift/test_generated_src_helper_closure_aspect_p1.py.closure",
        "tests/python/_py_thrift/test_generated_src_helper_closure_aspect_p2.py.closure",
    ])

def _test_generated_src_helper_single_dep_no_aspect_action(name):
    util.helper_target(thrift_library, name = name + "_t1", srcs = ["dep.thrift"])
    _py_lib_pyi_srcs_pyi_deps(name = name + "_p1", thrift = name + "_t1", tags = ["manual"])
    util.helper_target(_gen_py_src, name = name + "_gen")
    util.helper_target(
        fake_py_library_minimal,
        name = name + "_helper",
        srcs = [name + "_gen"],
        deps = [name + "_p1"],
    )
    analysis_test(
        name = name,
        impl = _test_generated_src_helper_single_dep_no_aspect_action_impl,
        target = name + "_helper",
        testing_aspect = _CLOSURE_ASPECT_ACTIONS,
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_generated_src_helper_single_dep_no_aspect_action_impl(env, target):
    validate_actions = [a for a in target.actions if a.mnemonic == "ThriftPyValidate"]
    env.expect.that_collection(validate_actions).has_size(0)

def _test_bridge_zero_copy_and_validation_only(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    _py_lib_pyi_srcs_pyi_deps(
        name = name + "_lib",
        thrift = name + "_thrift",
        tags = ["manual"],
    )
    analysis_test(
        name = name,
        impl = _test_bridge_zero_copy_and_validation_only_impl,
        target = "_" + name + "_lib_py",
        config_settings = {"//command_line_option:extra_toolchains": _DUAL_TOOLCHAINS},
    )

def _test_bridge_zero_copy_and_validation_only_impl(env, target):
    mnemonics = [a.mnemonic for a in target.actions]
    env.expect.that_collection(mnemonics).contains_exactly(["ThriftPyValidate"])
    env.expect.that_target(target).output_group("_validation").contains_exactly([
        "tests/python/_py_thrift/test_bridge_zero_copy_and_validation_only_lib.py.closure",
        "tests/python/_py_thrift_py/test_bridge_zero_copy_and_validation_only_thrift.include_paths",
    ])

def _test_pyi_bridge_no_output_group_and_empty_runfiles(name):
    util.helper_target(thrift_library, name = name + "_dep_thrift", srcs = ["dep.thrift"])
    _py_lib_pyi_srcs_pyi_deps(
        name = name + "_dep",
        thrift = name + "_dep_thrift",
        tags = ["manual"],
    )
    util.helper_target(
        thrift_library,
        name = name + "_thrift",
        srcs = ["default.thrift"],
        deps = [":" + name + "_dep_thrift"],
    )
    _py_lib_pyi_srcs_pyi_deps(
        name = name + "_lib",
        thrift = name + "_thrift",
        deps = [":" + name + "_dep"],
        tags = ["manual"],
    )
    analysis_test(
        name = name,
        impl = _test_pyi_bridge_no_output_group_and_empty_runfiles_impl,
        target = "_" + name + "_lib_pyi",
        config_settings = {"//command_line_option:extra_toolchains": _DUAL_TOOLCHAINS},
    )

def _test_pyi_bridge_no_output_group_and_empty_runfiles_impl(env, target):
    env.expect.that_collection([f.short_path for f in target[DefaultInfo].files.to_list()]).contains_exactly([
        "tests/python/_py_thrift_py/test_pyi_bridge_no_output_group_and_empty_runfiles_thrift/pyi",
    ])
    env.expect.that_collection(target[DefaultInfo].default_runfiles.files.to_list()).has_size(0)
    env.expect.that_target(target).attr("py_deps", factory = subjects.collection).has_size(0)
    env.expect.that_collection([
        g
        for g in dir(target[OutputGroupInfo])
        if g not in ("to_json", "to_proto") and not g.startswith("_")
    ]).contains_exactly([])
    mnemonics = [a.mnemonic for a in target.actions]
    env.expect.that_collection(mnemonics).contains_exactly([])

_DiamondProbeInfo = provider(
    doc = "Captures transitive generated sources from two bridges sharing a common thrift_library.",
    fields = {
        "common_gen_count": "int",
        "left_sources": "list[str]",
        "right_sources": "list[str]",
    },
)

def _diamond_probe_impl(ctx):
    left_gen = ctx.attr.left[PyThriftInfo].generated_sources.to_list()
    right_gen = ctx.attr.right[PyThriftInfo].generated_sources.to_list()
    unique_common_gen = {}
    for f in left_gen + right_gen:
        if "diamond_common" in f.path:
            unique_common_gen[f.path] = True
    return [_DiamondProbeInfo(
        left_sources = [f.short_path for f in left_gen],
        right_sources = [f.short_path for f in right_gen],
        common_gen_count = len(unique_common_gen),
    )]

_diamond_probe = rule(
    implementation = _diamond_probe_impl,
    attrs = {
        "left": attr.label(providers = [PyThriftInfo]),
        "right": attr.label(providers = [PyThriftInfo]),
    },
    provides = [_DiamondProbeInfo],
)

def _test_diamond_single_codegen(name):
    util.helper_target(thrift_library, name = name + "_diamond_common", srcs = ["dep.thrift"])
    util.helper_target(
        thrift_library,
        name = name + "_left_thrift",
        srcs = ["dup/a/same.thrift"],
        deps = [name + "_diamond_common"],
    )
    util.helper_target(
        thrift_library,
        name = name + "_right_thrift",
        srcs = ["dup/b/same.thrift"],
        deps = [name + "_diamond_common"],
    )
    _py_lib_pyi_srcs_pyi_deps(name = name + "_common", thrift = name + "_diamond_common", tags = ["manual"])
    _py_lib_pyi_srcs_pyi_deps(
        name = name + "_left",
        thrift = name + "_left_thrift",
        deps = [name + "_common"],
        tags = ["manual"],
    )
    _py_lib_pyi_srcs_pyi_deps(
        name = name + "_right",
        thrift = name + "_right_thrift",
        deps = [name + "_common"],
        tags = ["manual"],
    )
    util.helper_target(
        _diamond_probe,
        name = name + "_subject",
        left = "_" + name + "_left_py",
        right = "_" + name + "_right_py",
    )
    analysis_test(
        name = name,
        impl = _test_diamond_single_codegen_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_diamond_single_codegen_impl(env, target):
    info = target[_DiamondProbeInfo]
    env.expect.that_int(info.common_gen_count).equals(1)
    common_tree = "tests/python/_py_thrift_py/test_diamond_single_codegen_diamond_common/py"
    env.expect.that_collection(info.left_sources).contains(common_tree)
    env.expect.that_collection(info.right_sources).contains(common_tree)

def _test_mismatched_toolchain_type(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    _py_lib_mismatched_toolchain(name = name + "_lib", thrift = name + "_thrift", tags = ["manual"])
    analysis_test(
        name = name,
        impl = _test_mismatched_toolchain_type_impl,
        target = "_" + name + "_lib_py",
        config_settings = {
            "//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS + [
                str(Label("//tests/python:alt_py_thrift_toolchain")),
            ],
        },
        expect_failure = True,
    )

def _test_mismatched_toolchain_type_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*pass the same py_thrift_toolchain_type to py_thrift_aspect and py_thrift_sources_rule*"),
    )

def _test_mismatched_aspect_name(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    _py_lib_mismatched_aspect_name(name = name + "_lib", thrift = name + "_thrift", tags = ["manual"])
    analysis_test(
        name = name,
        impl = _test_mismatched_aspect_name_impl,
        target = "_" + name + "_lib_py",
        config_settings = {
            "//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS + [
                str(Label("//tests/python:alt_py_thrift_toolchain")),
            ],
        },
        expect_failure = True,
    )

def _test_mismatched_aspect_name_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*does not match aspect variant*"),
    )

def _test_alias_thrift_fails(name):
    util.helper_target(thrift_library, name = name + "_real", srcs = ["default.thrift"])
    util.helper_target(native.alias, name = name + "_alias", actual = name + "_real")
    _py_lib_pyi_srcs_pyi_deps(name = name + "_lib", thrift = name + "_alias", tags = ["manual"])
    analysis_test(
        name = name,
        impl = _test_alias_thrift_fails_impl,
        target = "_" + name + "_lib_py",
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
        expect_failure = True,
    )

def _test_alias_thrift_fails_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*resolved to*via alias*"),
    )

def _bad_provider_impl(_ctx):
    return [PyThriftInfo(
        generated_sources = [],
        generated_stubs = depset(),
    )]

_bad_provider_rule = rule(implementation = _bad_provider_impl)

def _test_provider_rejects_list(name):
    util.helper_target(_bad_provider_rule, name = name + "_subject")
    analysis_test(
        name = name,
        impl = _test_provider_rejects_list_impl,
        target = name + "_subject",
        expect_failure = True,
    )

def _test_provider_rejects_list_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*PyThriftInfo.generated_sources must be a depset*"),
    )

def _test_aspect_name_errors(name):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"])
    _aspect_test(name, _test_aspect_name_errors_impl, name + "_subject")

def _test_aspect_name_errors_impl(env, _target):
    env.expect.that_str(aspect_name_error("py")).contains("reserved")
    env.expect.that_str(aspect_name_error("")).contains("must match")
    env.expect.that_str(aspect_name_error("bad-name")).contains("must match")
    env.expect.that_str(aspect_name_error("custom_2")).equals("")
    env.expect.that_str(format_label(Label("//tests/python:foo"))).equals("//tests/python:foo")
    env.expect.that_str(format_label(Label("//:root_target"))).equals("//:root_target")
    env.expect.that_str(format_label(Label("@bazel_skylib//lib:paths.bzl"))).equals(str(Label("@bazel_skylib//lib:paths.bzl")))
    env.expect.that_bool(format_label(Label("//tests/python:foo")).startswith("@")).equals(False)

def _test_include_path_validation(name):
    util.helper_target(thrift_library, name = name + "_dep", srcs = ["dep.thrift"], strip_include_prefix = ".")
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"], deps = [name + "_dep"])
    _aspect_test(name, _test_include_path_validation_impl, name + "_subject")

def _test_include_path_validation_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftPyValidateIncludePaths")
    env.expect.that_str(action.actual.argv[0]).contains("tests/toolchains/fake_validator.sh")
    env.expect.that_target(target).output_group("_validation").contains_exactly([
        "tests/python/_py_thrift_py/test_include_path_validation_subject.include_paths",
    ])

def _preorder_thrift_info(ctx, thrift_deps):
    return ThriftInfo(
        direct_sources = ctx.files.srcs,
        transitive_sources = depset(ctx.files.srcs, transitive = [dep[ThriftInfo].transitive_sources for dep in thrift_deps], order = "preorder"),
        include_root = ".",
        transitive_include_roots = depset(["."], transitive = [dep[ThriftInfo].transitive_include_roots for dep in thrift_deps], order = "preorder"),
        generator_options = {},
    )

def _unadvertised_producer_impl(ctx):
    return [_preorder_thrift_info(ctx, [])]

_unadvertised_producer = rule(
    implementation = _unadvertised_producer_impl,
    attrs = {"srcs": attr.label_list(allow_files = [".thrift"])},
)

def _list_producer_impl(ctx):
    return [_preorder_thrift_info(ctx, [dep for dep in ctx.attr.deps if ThriftInfo in dep])]

_list_producer = rule(
    implementation = _list_producer_impl,
    attrs = {
        "deps": attr.label_list(allow_files = True),
        "srcs": attr.label_list(allow_files = [".thrift"]),
    },
    provides = [ThriftInfo],
)

def _test_unadvertised_producer_fails(name):
    util.helper_target(_unadvertised_producer, name = name + "_hidden", srcs = ["dep.thrift"])
    util.helper_target(_list_producer, name = name + "_subject", srcs = ["default.thrift"], deps = [name + "_hidden"])
    _aspect_test(name, _test_unadvertised_producer_fails_impl, name + "_subject", expect_failure = True)

def _test_unadvertised_producer_fails_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*its rule must declare provides = *ThriftInfo*"),
    )

def py_thrift_test_suite(name):
    """Declares all analysis and unit tests for @rules_thrift//python."""
    test_suite(
        name = name,
        tests = [
            _test_aspect_single_pass,
            _test_aspect_dual_generator,
            _test_strip_include_prefix_and_root_package,
            _test_same_basename_subdirs,
            _test_matrix_pyi_srcs_pyi_deps,
            _test_matrix_srcs_pyi_deps,
            _test_matrix_pyi_srcs_type_deps,
            _test_matrix_minimal_inline,
            _test_deps_select_supported,
            _test_cross_package_zero_copy_imports,
            _test_linear_closure_validation_inputs,
            _test_closure_test_rule_and_aspect,
            _test_closure_aspect_merges_only_when_needed,
            _test_generated_src_helper_preserves_dep_closures,
            _test_generated_src_helper_closure_aspect,
            _test_generated_src_helper_single_dep_no_aspect_action,
            _test_bridge_zero_copy_and_validation_only,
            _test_pyi_bridge_no_output_group_and_empty_runfiles,
            _test_diamond_single_codegen,
            _test_mismatched_toolchain_type,
            _test_mismatched_aspect_name,
            _test_alias_thrift_fails,
            _test_provider_rejects_list,
            _test_aspect_name_errors,
            _test_include_path_validation,
            _test_unadvertised_producer_fails,
        ],
    )

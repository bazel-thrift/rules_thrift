"""Unit and analysis tests for python.bind multi-module conflict resolution."""

load("@rules_testing//lib:analysis_test.bzl", "analysis_test", "test_suite")
load("@rules_testing//lib:truth.bzl", "matching")
load("@rules_testing//lib:util.bzl", "util")
load("//python/private:binding.bzl", "resolve_bindings")

_BindingResultInfo = provider(
    doc = "Carries resolved binding keys for analysis tests.",
    fields = {
        "names": "list[str]",
        "bzl_by_name": "dict[str, str]",
    },
)

def _tag(name, bzl, symbol = "py_library", runtime = [], pyi_srcs_attr = "pyi_srcs", type_deps_attr = "pyi_deps"):
    return struct(
        name = name,
        py_library_bzl = bzl,
        py_library_symbol = symbol,
        runtime = runtime,
        pyi_srcs_attr = pyi_srcs_attr,
        type_deps_attr = type_deps_attr,
    )

def _scenario_rule_impl(ctx):
    scenario = ctx.attr.scenario
    if scenario == "identical_shared":
        resolved = resolve_bindings([
            ("root_mod", [_tag("thrift_py", "@@a+//py:defs.bzl", runtime = ["@@a+//:rt"])]),
            ("dep_mod", [_tag("thrift_py", "@@a+//py:defs.bzl", runtime = ["@@a+//:rt"])]),
        ])
    elif scenario == "distinct_names":
        resolved = resolve_bindings([
            ("root_mod", [_tag("thrift_py_a", "@@a+//py:defs.bzl")]),
            ("dep_mod", [_tag("thrift_py_b", "@@b+//py:defs.bzl", pyi_srcs_attr = "srcs", type_deps_attr = "type_deps")]),
        ])
    elif scenario == "conflict_across_modules":
        resolved = resolve_bindings([
            ("root_mod", [_tag("thrift_py", "@@a+//py:defs.bzl")]),
            ("dep_mod", [_tag("thrift_py", "@@b+//py:defs.bzl", pyi_srcs_attr = "srcs")]),
        ])
    elif scenario == "duplicate_in_module":
        resolved = resolve_bindings([
            ("root_mod", [
                _tag("thrift_py", "@@a+//py:defs.bzl"),
                _tag("thrift_py", "@@a+//py:defs.bzl"),
            ]),
        ])
    else:
        fail("unknown scenario: %s" % scenario)
    return [_BindingResultInfo(
        names = sorted(resolved.keys()),
        bzl_by_name = {k: v.py_library_bzl for k, v in resolved.items()},
    )]

_scenario_rule = rule(
    implementation = _scenario_rule_impl,
    attrs = {"scenario": attr.string(mandatory = True)},
    provides = [_BindingResultInfo],
)

def _test_identical_shared(name):
    util.helper_target(_scenario_rule, name = name + "_subject", scenario = "identical_shared")
    analysis_test(name = name, impl = _test_identical_shared_impl, target = name + "_subject")

def _test_identical_shared_impl(env, target):
    info = target[_BindingResultInfo]
    env.expect.that_collection(info.names).contains_exactly(["thrift_py"])
    env.expect.that_str(info.bzl_by_name["thrift_py"]).equals("@@a+//py:defs.bzl")

def _test_distinct_names(name):
    util.helper_target(_scenario_rule, name = name + "_subject", scenario = "distinct_names")
    analysis_test(name = name, impl = _test_distinct_names_impl, target = name + "_subject")

def _test_distinct_names_impl(env, target):
    info = target[_BindingResultInfo]
    env.expect.that_collection(info.names).contains_exactly(["thrift_py_a", "thrift_py_b"])
    env.expect.that_str(info.bzl_by_name["thrift_py_a"]).equals("@@a+//py:defs.bzl")
    env.expect.that_str(info.bzl_by_name["thrift_py_b"]).equals("@@b+//py:defs.bzl")

def _test_conflict_across_modules(name):
    util.helper_target(_scenario_rule, name = name + "_subject", scenario = "conflict_across_modules")
    analysis_test(name = name, impl = _test_conflict_across_modules_impl, target = name + "_subject", expect_failure = True)

def _test_conflict_across_modules_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*Modules root_mod and dep_mod both call python.bind(name = \"thrift_py\") with different configurations*"),
    )

def _test_duplicate_in_module(name):
    util.helper_target(_scenario_rule, name = name + "_subject", scenario = "duplicate_in_module")
    analysis_test(name = name, impl = _test_duplicate_in_module_impl, target = name + "_subject", expect_failure = True)

def _test_duplicate_in_module_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*Module root_mod calls python.bind(name = \"thrift_py\") more than once*"),
    )

def binding_test_suite(name):
    """Declares tests for multi-module python.bind conflict resolution."""
    test_suite(
        name = name,
        tests = [
            _test_identical_shared,
            _test_distinct_names,
            _test_conflict_across_modules,
            _test_duplicate_in_module,
        ],
    )

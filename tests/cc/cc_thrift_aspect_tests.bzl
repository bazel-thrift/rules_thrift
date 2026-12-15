"""Analysis tests for the C++ aspect and cc_thrift_library."""

load("@rules_cc//cc:cc_library.bzl", "cc_library")
load("@rules_testing//lib:analysis_test.bzl", "analysis_test", "test_suite")
load("@rules_testing//lib:truth.bzl", "matching")
load("@rules_testing//lib:util.bzl", "util")
load("//cc:cc_thrift_library.bzl", "default_cc_thrift_aspect")
load("//cc:defs.bzl", "CcThriftInfo", "cc_thrift_library")
load("//thrift:defs.bzl", "thrift_library")

_FAKE_TOOLCHAINS = [
    str(Label("//tests/toolchains:fake_thrift_toolchain")),
    str(Label("//tests/toolchains:fake_cc_thrift_toolchain")),
]

_APACHE_SHAPED_TOOLCHAINS = [
    str(Label("//tests/toolchains:fake_thrift_toolchain")),
    str(Label("//tests/toolchains:fake_cc_thrift_apache_toolchain")),
]

_ASPECT_ACTIONS = util.make_testing_aspect(aspects = [default_cc_thrift_aspect])

def _aspect_test(name, impl, target, toolchains = _FAKE_TOOLCHAINS):
    analysis_test(
        name = name,
        impl = impl,
        target = target,
        testing_aspect = _ASPECT_ACTIONS,
        config_settings = {"//command_line_option:extra_toolchains": toolchains},
    )

def _flag_values(action, flag):
    argv = action.actual.argv
    return [argv[index + 1] for index, arg in enumerate(argv[:-1]) if arg == flag]

def _test_default_include_root(name):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"])
    _aspect_test(name, _test_default_include_root_impl, name + "_subject")

def _test_default_include_root_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftCcGen")
    action.contains_flag_values([("--gen", "mstch_cpp2:include_prefix=tests/cc")])
    env.expect.that_collection(_flag_values(action, "-I")).contains_exactly(["."])
    out = _flag_values(action, "-out")
    env.expect.that_collection(out).has_size(1)
    env.expect.that_collection(out).contains_predicate(matching.str_endswith(
        "/bin/tests/cc/_cc_thrift/test_default_include_root_subject/default/gen/tests/cc/gen-cpp2",
    ))

def _test_package_include_root(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        strip_include_prefix = ".",
    )
    _aspect_test(name, _test_package_include_root_impl, name + "_subject")

def _test_package_include_root_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftCcGen")
    action.contains_flag_values([("--gen", "mstch_cpp2:include_prefix=tests/cc")])
    env.expect.that_collection(_flag_values(action, "-I")).contains_exactly(["tests/cc"])
    out = _flag_values(action, "-out")
    env.expect.that_collection(out).has_size(1)
    env.expect.that_collection(out).contains_predicate(matching.str_endswith(
        "/bin/tests/cc/_cc_thrift/test_package_include_root_subject/default/gen/tests/cc/gen-cpp2",
    ))

def _test_root_package(name):
    _aspect_test(name, _test_root_package_impl, "//:root_package_fixture")

def _test_root_package_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftCcGen")
    action.contains_flag_values([("--gen", "mstch_cpp2:include_prefix=.")])
    env.expect.that_collection(_flag_values(action, "-I")).contains_exactly(["."])
    out = _flag_values(action, "-out")
    env.expect.that_collection(out).has_size(1)
    env.expect.that_collection(out).contains_predicate(matching.str_endswith(
        "/bin/_cc_thrift/root_package_fixture/root_package_fixture/gen/gen-cpp2",
    ))

def _test_repository_root_prefix(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["abs/absolute.thrift"],
        strip_include_prefix = "/",
    )
    _aspect_test(name, _test_repository_root_prefix_impl, name + "_subject")

def _test_repository_root_prefix_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftCcGen")
    action.contains_flag_values([("--gen", "mstch_cpp2:include_prefix=tests/cc/abs")])
    env.expect.that_collection(_flag_values(action, "-I")).contains_exactly(["."])
    out = _flag_values(action, "-out")
    env.expect.that_collection(out).has_size(1)
    env.expect.that_collection(out).contains_predicate(matching.str_endswith(
        "/bin/tests/cc/_cc_thrift/test_repository_root_prefix_subject/absolute/gen/tests/cc/abs/gen-cpp2",
    ))

def _test_apache_shaped_toolchain(name):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"])
    _aspect_test(name, _test_apache_shaped_toolchain_impl, name + "_subject", _APACHE_SHAPED_TOOLCHAINS)

def _test_apache_shaped_toolchain_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftCcGen")
    action.contains_flag_values([("--gen", "cpp")])
    env.expect.that_collection(_flag_values(action, "-I")).contains_exactly(["."])
    out = _flag_values(action, "-out")
    env.expect.that_collection(out).has_size(1)
    env.expect.that_collection(out).contains_predicate(matching.str_endswith(
        "/bin/tests/cc/_cc_thrift/test_apache_shaped_toolchain_subject/default/gen/tests/cc/gen-cpp",
    ))
    action.argv().not_contains_predicate(matching.str_matches("*mstch_cpp2*"))

def _test_generation_action(name):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"])
    _aspect_test(name, _test_generation_action_impl, name + "_subject")

def _test_generation_action_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftCcGen")
    action.mnemonic().equals("ThriftCcGen")
    action.argv().contains("--strict")
    action.argv().not_contains_predicate(matching.str_endswith("bash"))
    action.argv().contains_predicate(matching.str_endswith("fake_compiler.sh"))
    action.argv().contains_predicate(matching.str_endswith("tests/cc/default.thrift"))
    action.inputs().contains_predicate(matching.file_basename_equals("default.thrift"))

def _test_providers(name):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"])
    _aspect_test(name, _test_providers_impl, name + "_subject")

def _test_providers_impl(env, target):
    info = target[CcThriftInfo]
    env.expect.that_collection([f.short_path for f in info.archives.to_list()]).contains_predicate(
        matching.str_matches("tests/cc/libtest_providers_subject__cc_thrift*.a"),
    )
    env.expect.that_collection([f.short_path for f in info.generated_sources.to_list()]).contains_exactly([
        "tests/cc/_cc_thrift/test_providers_subject/default/gen/tests/cc/gen-cpp2",
    ])
    env.expect.that_collection([
        f.short_path
        for f in info.cc_info.compilation_context.headers.to_list()
    ]).contains("tests/cc/_cc_thrift/test_providers_subject/default/gen/tests/cc/gen-cpp2")
    archive = env.expect.that_target(target).action_named("CppArchive")
    archive.inputs().contains_predicate(
        matching.file_path_matches("*/bin/tests/cc/_objs/test_providers_subject__cc_thrift/*"),
    )

def _test_output_group(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    util.helper_target(cc_thrift_library, name = name + "_subject", deps = [name + "_thrift"])
    analysis_test(
        name = name,
        impl = _test_output_group_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_output_group_impl(env, target):
    env.expect.that_target(target).output_group("thrift_generated_sources").contains_exactly([
        "tests/cc/_cc_thrift/test_output_group_thrift/default/gen/tests/cc/gen-cpp2",
    ])
    env.expect.that_target(target).default_outputs().contains_predicate(
        matching.file_basename_equals("libtest_output_group_thrift__cc_thrift.a"),
    )

def _test_consumer_isystem_count(name):
    util.helper_target(
        thrift_library,
        name = name + "_thrift",
        srcs = ["many/m1.thrift", "many/m2.thrift", "many/m3.thrift", "many/m4.thrift", "many/m5.thrift"],
    )
    util.helper_target(cc_thrift_library, name = name + "_cc", deps = [name + "_thrift"])
    util.helper_target(cc_library, name = name + "_subject", srcs = ["consumer.cc"], deps = [name + "_cc"])
    analysis_test(
        name = name,
        impl = _test_consumer_isystem_count_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_consumer_isystem_count_impl(env, target):
    action = env.expect.that_target(target).action_generating("{package}/_objs/{name}/consumer.o")
    generated = [
        directory
        for directory in _flag_values(action, "-isystem")
        if "/_cc_thrift/test_consumer_isystem_count_thrift/" in directory
    ]
    env.expect.that_collection([directory[directory.index("/bin/"):] for directory in generated]).contains_exactly([
        "/bin/tests/cc/_cc_thrift/test_consumer_isystem_count_thrift/m%d/gen" % number
        for number in range(1, 6)
    ])

def cc_thrift_aspect_test_suite(name):
    """Declares the analysis tests for the C++ aspect and cc_thrift_library.

    Args:
        name: name of the test suite.
    """
    test_suite(
        name = name,
        tests = [
            _test_default_include_root,
            _test_package_include_root,
            _test_root_package,
            _test_repository_root_prefix,
            _test_apache_shaped_toolchain,
            _test_generation_action,
            _test_providers,
            _test_output_group,
            _test_consumer_isystem_count,
        ],
    )

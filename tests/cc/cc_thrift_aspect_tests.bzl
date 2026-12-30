"""Analysis tests for the C++ aspect and cc_thrift_library."""

load("@rules_cc//cc:cc_library.bzl", "cc_library")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("@rules_testing//lib:analysis_test.bzl", "analysis_test", "test_suite")
load("@rules_testing//lib:truth.bzl", "matching")
load("@rules_testing//lib:util.bzl", "util")
load("//cc:defs.bzl", "CcThriftHintInfo", "CcThriftInfo", "cc_thrift_hint", "cc_thrift_library", "default_cc_thrift_aspect")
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

def _foreign_hint_impl(ctx):
    return [CcThriftHintInfo(cc_info = CcInfo(), include_prefix = ctx.attr.include_prefix)]

_foreign_hint = rule(
    implementation = _foreign_hint_impl,
    attrs = {"include_prefix": attr.string()},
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

def _argv_flag_values(argv, flag):
    return [argv[index + 1] for index, arg in enumerate(argv[:-1]) if arg == flag]

def _flag_values(action, flag):
    return _argv_flag_values(action.actual.argv, flag)

def _consumer_compile_actions(env, target):
    actions = [
        action
        for action in target.actions
        if action.mnemonic == "CppCompile" and any([
            output.basename in ("consumer.o", "consumer.pic.o")
            for output in action.outputs.to_list()
        ])
    ]
    env.expect.that_int(len(actions)).is_greater_than(0)
    return actions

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
        "/bin/tests/cc/_cc_thrift_cc/test_default_include_root_subject/default/gen/tests/cc/gen-cpp2",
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
    action.contains_flag_values([("--gen", "mstch_cpp2:include_prefix=.")])
    env.expect.that_collection(_flag_values(action, "-I")).contains_exactly(["tests/cc"])
    out = _flag_values(action, "-out")
    env.expect.that_collection(out).has_size(1)
    env.expect.that_collection(out).contains_predicate(matching.str_endswith(
        "/bin/tests/cc/_cc_thrift_cc/test_package_include_root_subject/default/gen/gen-cpp2",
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
        "/bin/_cc_thrift_cc/root_package_fixture/root_package_fixture/gen/gen-cpp2",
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
        "/bin/tests/cc/_cc_thrift_cc/test_repository_root_prefix_subject/absolute/gen/tests/cc/abs/gen-cpp2",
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
        "/bin/tests/cc/_cc_thrift_cc/test_apache_shaped_toolchain_subject/default/gen/tests/cc/gen-cpp",
    ))
    action.argv().not_contains_predicate(matching.str_matches("*mstch_cpp2*"))
    includes = target[CcThriftInfo].cc_info.compilation_context.system_includes.to_list()
    env.expect.that_collection(includes).contains_predicate(matching.str_endswith(
        "/bin/tests/cc/_cc_thrift_cc/test_apache_shaped_toolchain_subject/default/gen",
    ))
    env.expect.that_collection(includes).contains_predicate(matching.str_endswith(
        "/bin/tests/cc/_cc_thrift_cc/test_apache_shaped_toolchain_subject/default/gen/tests/cc/gen-cpp",
    ))
    validation = env.expect.that_target(target).action_named("ThriftCcValidateIncludePaths").actual.argv
    pairs = validation[validation.index("--headers") + 1:]
    stems = [pairs[index] for index in range(0, len(pairs), 2)]
    env.expect.that_collection(stems).contains_exactly(["tests/cc/gen-cpp/default", "default"])

def _test_apache_bare_header_clash_across_packages(name):
    util.helper_target(
        cc_thrift_library,
        name = name + "_subject",
        deps = [
            "//tests/cc/clash_a:common_prefixed_thrift",
            "//tests/cc/clash_b:common_prefixed_thrift",
        ],
    )
    _aspect_test(
        name,
        _test_apache_bare_header_clash_across_packages_impl,
        name + "_subject",
        _APACHE_SHAPED_TOOLCHAINS,
    )

def _test_apache_bare_header_clash_across_packages_impl(env, target):
    argv = env.expect.that_target(target).action_named("ThriftCcValidateIncludePaths").actual.argv
    pairs = argv[argv.index("--headers") + 1:]
    owners = {}
    for index in range(0, len(pairs), 2):
        owners.setdefault(pairs[index], []).append(pairs[index + 1])
    shared = {stem: sorted(labels) for stem, labels in owners.items() if len(labels) > 1}
    env.expect.that_dict(shared).contains_exactly({
        "common": [
            str(Label("//tests/cc/clash_a:common_prefixed_thrift")),
            str(Label("//tests/cc/clash_b:common_prefixed_thrift")),
        ],
    })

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
        matching.str_matches("tests/cc/_cc_thrift_cc/libtest_providers_subject*.a"),
    )
    env.expect.that_collection([f.short_path for f in info.generated_sources.to_list()]).contains_exactly([
        "tests/cc/_cc_thrift_cc/test_providers_subject/default/gen/tests/cc/gen-cpp2",
    ])
    env.expect.that_collection([
        f.short_path
        for f in info.cc_info.compilation_context.headers.to_list()
    ]).contains("tests/cc/_cc_thrift_cc/test_providers_subject/default/gen/tests/cc/gen-cpp2")
    archives = [action for action in target.actions if action.mnemonic == "CppArchive"]
    env.expect.that_int(len(archives)).is_greater_than(0)
    for archive in archives:
        env.expect.that_collection([f.path for f in archive.inputs.to_list()]).contains_predicate(
            matching.any(
                matching.str_matches("*/bin/tests/cc/_objs/_cc_thrift_cc/test_providers_subject/*"),
                matching.str_matches("*/bin/tests/cc/_pic_objs/_cc_thrift_cc/test_providers_subject/*"),
            ),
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
        "tests/cc/_cc_thrift_cc/test_output_group_thrift/default/gen/tests/cc/gen-cpp2",
    ])
    env.expect.that_target(target).default_outputs().contains_predicate(
        matching.any(
            matching.file_path_matches("*/bin/tests/cc/_cc_thrift_cc/libtest_output_group_thrift.a"),
            matching.file_path_matches("*/bin/tests/cc/_cc_thrift_cc/libtest_output_group_thrift.pic.a"),
        ),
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
    for action in _consumer_compile_actions(env, target):
        generated = [
            directory
            for directory in _argv_flag_values(action.argv, "-isystem")
            if "/_cc_thrift_cc/test_consumer_isystem_count_thrift/" in directory
        ]
        env.expect.that_collection([directory[directory.index("/bin/"):] for directory in generated]).contains_exactly([
            "/bin/tests/cc/_cc_thrift_cc/test_consumer_isystem_count_thrift/m%d/gen" % number
            for number in range(1, 6)
        ])

def _test_header_clash_between_deps(name):
    util.helper_target(
        cc_thrift_library,
        name = name + "_subject",
        deps = ["//tests/cc/clash_a:common_thrift", "//tests/cc/clash_b:common_thrift"],
    )
    _aspect_test(name, _test_header_clash_between_deps_impl, name + "_subject")

def _test_header_clash_between_deps_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftCcValidateIncludePaths")
    argv = action.actual.argv
    env.expect.that_str(argv[0]).contains("tests/toolchains/fake_validator.sh")
    env.expect.that_collection(argv[argv.index("--sources") + 1:argv.index("--headers")]).contains_exactly([])
    _expect_shared_header_owners(env, argv)
    env.expect.that_target(target).output_group("_validation").contains_exactly([
        "tests/cc/_cc_thrift_library/test_header_clash_between_deps_subject.header_paths",
        "tests/cc/clash_a/_cc_thrift_cc/common_thrift.include_paths",
        "tests/cc/clash_b/_cc_thrift_cc/common_thrift.include_paths",
    ])

def _test_header_clash_through_thrift_deps(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        deps = ["//tests/cc/clash_a:common_thrift", "//tests/cc/clash_b:common_thrift"],
    )
    _aspect_test(name, _test_header_clash_through_thrift_deps_impl, name + "_subject")

def _test_header_clash_through_thrift_deps_impl(env, target):
    _expect_shared_header_owners(env, env.expect.that_target(target).action_named("ThriftCcValidateIncludePaths").actual.argv)

def _expect_shared_header_owners(env, argv):
    pairs = argv[argv.index("--headers") + 1:]
    owners = {}
    for index in range(0, len(pairs), 2):
        owners.setdefault(pairs[index], []).append(pairs[index + 1])
    shared = {stem: sorted(labels) for stem, labels in owners.items() if len(labels) > 1}
    env.expect.that_dict(shared).contains_exactly({
        "gen-cpp2/common": [
            str(Label("//tests/cc/clash_a:common_thrift")),
            str(Label("//tests/cc/clash_b:common_thrift")),
        ],
    })

def _test_single_dep_validates_through_its_aspect(name):
    util.helper_target(cc_thrift_library, name = name + "_subject", deps = ["//tests/cc/clash_a:common_thrift"])
    _aspect_test(name, _test_single_dep_validates_through_its_aspect_impl, name + "_subject")

def _test_single_dep_validates_through_its_aspect_impl(env, target):
    env.expect.that_target(target).output_group("_validation").contains_exactly([
        "tests/cc/clash_a/_cc_thrift_cc/common_thrift.include_paths",
    ])

def _test_union_without_cc_thrift_toolchain(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    util.helper_target(
        cc_thrift_library,
        name = name + "_subject",
        deps = ["//tests/cc/clash_a:common_thrift", name + "_thrift"],
        exec_compatible_with = [Label("//tests/toolchains/exec:without_cc_thrift")],
    )
    analysis_test(
        name = name,
        impl = _test_union_without_cc_thrift_toolchain_impl,
        target = name + "_subject",
        config_settings = {
            "//command_line_option:extra_toolchains": [
                str(Label("//tests/toolchains:fake_thrift_toolchain")),
                str(Label("//tests/toolchains/exec:cc_thrift_toolchain")),
            ],
            "//command_line_option:extra_execution_platforms": [
                str(Label("//tests/toolchains/exec:with_cc_thrift_platform")),
                str(Label("//tests/toolchains/exec:without_cc_thrift_platform")),
            ],
        },
        expect_failure = True,
    )

def _test_union_without_cc_thrift_toolchain_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(matching.all(
        matching.str_matches("*no toolchain of type*//cc:toolchain_type matches the execution platforms of*test_union_without_cc_thrift_toolchain_subject*"),
        matching.str_matches("*so its generated header paths cannot be checked*"),
    ))

def _test_header_clash_across_closures(name):
    util.helper_target(cc_thrift_library, name = name + "_a", deps = ["//tests/cc/clash_a:common_thrift"])
    util.helper_target(cc_thrift_library, name = name + "_b", deps = ["//tests/cc/clash_b:common_thrift"])
    util.helper_target(cc_library, name = name + "_subject", srcs = ["consumer.cc"], deps = [name + "_a", name + "_b"])
    analysis_test(
        name = name,
        impl = _test_header_clash_across_closures_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_header_clash_across_closures_impl(env, target):
    for action in _consumer_compile_actions(env, target):
        generated = [
            directory[directory.index("/bin/"):]
            for directory in _argv_flag_values(action.argv, "-isystem")
            if "/_cc_thrift_cc/common_thrift/" in directory
        ]
        env.expect.that_collection(generated).contains_exactly([
            "/bin/tests/cc/clash_a/_cc_thrift_cc/common_thrift/common/gen",
            "/bin/tests/cc/clash_b/_cc_thrift_cc/common_thrift/common/gen",
        ])

def _test_same_basename(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["dup/a/same.thrift", "dup/b/same.thrift"],
    )
    _aspect_test(name, _test_same_basename_impl, name + "_subject")

def _test_same_basename_impl(env, target):
    trees = [
        "{package}/_cc_thrift_cc/{name}/same/gen/tests/cc/dup/%s/gen-cpp2" % directory
        for directory in ["a", "b"]
    ]
    env.expect.that_collection([f.short_path for f in target[CcThriftInfo].generated_sources.to_list()]).contains_exactly([
        tree.format(package = "tests/cc", name = "test_same_basename_subject")
        for tree in trees
    ])
    for tree in trees:
        env.expect.that_target(target).action_generating(tree).mnemonic().equals("ThriftCcGen")

_SharedOutputsInfo = provider(
    doc = "What a rule outside rules_thrift sees through default_cc_thrift_aspect, next to a cc_thrift_library.",
    fields = {
        "aspect_archives": "list[str]: archive paths from CcThriftInfo of the deps.",
        "aspect_sources": "list[str]: generated directory paths from CcThriftInfo of the deps.",
        "library_archives": "list[str]: archive paths in DefaultInfo of the cc_thrift_library.",
        "library_sources": "list[str]: paths in its thrift_generated_sources output group.",
    },
)

def _foreign_rule_impl(ctx):
    library = ctx.attr.library
    return [_SharedOutputsInfo(
        aspect_archives = [f.path for dep in ctx.attr.deps for f in dep[CcThriftInfo].archives.to_list()],
        aspect_sources = [f.path for dep in ctx.attr.deps for f in dep[CcThriftInfo].generated_sources.to_list()],
        library_archives = [f.path for f in library[DefaultInfo].files.to_list()],
        library_sources = [f.path for f in library[OutputGroupInfo].thrift_generated_sources.to_list()],
    )]

_foreign_rule = rule(
    implementation = _foreign_rule_impl,
    attrs = {
        "deps": attr.label_list(aspects = [default_cc_thrift_aspect]),
        "library": attr.label(),
    },
)

def _test_foreign_rule_shares_outputs(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    util.helper_target(cc_thrift_library, name = name + "_cc", deps = [name + "_thrift"])
    util.helper_target(_foreign_rule, name = name + "_subject", deps = [name + "_thrift"], library = name + "_cc")
    analysis_test(
        name = name,
        impl = _test_foreign_rule_shares_outputs_impl,
        target = name + "_subject",
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _test_foreign_rule_shares_outputs_impl(env, target):
    info = target[_SharedOutputsInfo]
    env.expect.that_int(len(info.aspect_archives)).is_greater_than(0)
    env.expect.that_collection(info.aspect_archives).contains_exactly(info.library_archives)
    env.expect.that_collection(info.aspect_sources).has_size(1)
    env.expect.that_collection(info.aspect_sources).contains_exactly(info.library_sources)

def _test_include_path_validation(name):
    util.helper_target(thrift_library, name = name + "_dep", srcs = ["many/m1.thrift"], strip_include_prefix = "many")
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"], deps = [name + "_dep"])
    _aspect_test(name, _test_include_path_validation_impl, name + "_subject")

def _test_include_path_validation_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftCcValidateIncludePaths")
    argv = action.actual.argv
    sources = argv[argv.index("--sources") + 1:argv.index("--headers")]
    headers = argv[argv.index("--headers") + 1:]
    roots = argv[argv.index("--sources") - 2:argv.index("--sources")]
    env.expect.that_collection(roots).contains_exactly([".", "tests/cc/many"])
    env.expect.that_collection(sources).contains_exactly([
        "tests/cc/default.thrift",
        str(Label("//tests/cc:test_include_path_validation_subject")),
        "tests/cc/many/m1.thrift",
        str(Label("//tests/cc:test_include_path_validation_dep")),
    ])
    env.expect.that_collection(headers).contains_exactly([
        "tests/cc/gen-cpp2/default",
        str(Label("//tests/cc:test_include_path_validation_subject")),
        "gen-cpp2/m1",
        str(Label("//tests/cc:test_include_path_validation_dep")),
    ])
    env.expect.that_str(argv[0]).contains("tests/toolchains/fake_validator.sh")
    inputs = [input.short_path for input in action.actual.inputs.to_list()]
    env.expect.that_collection(inputs).contains("tests/toolchains/fake_validator.sh")
    env.expect.that_collection([path for path in inputs if path.endswith(".thrift")]).contains_exactly([])
    env.expect.that_target(target).output_group("_validation").contains_exactly([
        "tests/cc/_cc_thrift_cc/test_include_path_validation_subject.include_paths",
    ])

def _test_include_prefix_at_include_root(name):
    util.helper_target(cc_thrift_hint, name = name + "_hint", include_prefix = "legacy/headers")
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        strip_include_prefix = ".",
        aspect_hints = [":" + name + "_hint"],
    )
    _aspect_test(name, _test_include_prefix_at_include_root_impl, name + "_subject")

def _test_include_prefix_at_include_root_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftCcGen")
    action.contains_flag_values([("--gen", "mstch_cpp2:include_prefix=legacy/headers")])
    env.expect.that_collection(_flag_values(action, "-I")).contains_exactly(["tests/cc"])
    env.expect.that_collection(_flag_values(action, "-out")).contains_predicate(matching.str_endswith(
        "/bin/tests/cc/_cc_thrift_cc/test_include_prefix_at_include_root_subject/default/gen/legacy/headers/gen-cpp2",
    ))

def _test_include_prefix_under_include_root(name):
    util.helper_target(cc_thrift_hint, name = name + "_hint", include_prefix = "vendor")
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        aspect_hints = [":" + name + "_hint"],
    )
    _aspect_test(name, _test_include_prefix_under_include_root_impl, name + "_subject")

def _test_include_prefix_under_include_root_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftCcGen")
    action.contains_flag_values([("--gen", "mstch_cpp2:include_prefix=vendor/tests/cc")])
    env.expect.that_collection(_flag_values(action, "-out")).contains_predicate(matching.str_endswith(
        "/bin/tests/cc/_cc_thrift_cc/test_include_prefix_under_include_root_subject/default/gen/vendor/tests/cc/gen-cpp2",
    ))

def _test_two_include_prefixes(name):
    util.helper_target(cc_thrift_hint, name = name + "_a", include_prefix = "a")
    util.helper_target(cc_thrift_hint, name = name + "_b", include_prefix = "b")
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        aspect_hints = [":" + name + "_a", ":" + name + "_b"],
    )
    _aspect_test(name, _test_two_include_prefixes_impl, name + "_subject", expect_failure = True)

def _test_two_include_prefixes_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*at most one hint may set it*"),
    )

def _test_empty_hint(name):
    util.helper_target(cc_thrift_hint, name = name + "_subject")
    analysis_test(
        name = name,
        impl = _test_empty_hint_impl,
        target = name + "_subject",
        expect_failure = True,
    )

def _test_empty_hint_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*set deps, include_prefix or both*"),
    )

def _test_include_prefix_not_normalized(name):
    util.helper_target(cc_thrift_hint, name = name + "_subject", include_prefix = "../outside")
    analysis_test(
        name = name,
        impl = _test_include_prefix_not_normalized_impl,
        target = name + "_subject",
        expect_failure = True,
    )

def _test_include_prefix_not_normalized_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*must be a normalized relative path*"),
    )

def _test_two_equal_include_prefixes(name):
    util.helper_target(cc_thrift_hint, name = name + "_a", include_prefix = "same")
    util.helper_target(cc_thrift_hint, name = name + "_b", include_prefix = "same")
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        aspect_hints = [":" + name + "_a", ":" + name + "_b"],
    )
    _aspect_test(name, _test_two_include_prefixes_impl, name + "_subject", expect_failure = True)

def _test_foreign_hint_parent_prefix(name):
    util.helper_target(_foreign_hint, name = name + "_subject", include_prefix = "../x")
    analysis_test(
        name = name,
        impl = _test_foreign_hint_rejected_impl,
        target = name + "_subject",
        expect_failure = True,
    )

def _test_foreign_hint_absolute_prefix(name):
    util.helper_target(_foreign_hint, name = name + "_subject", include_prefix = "/abs")
    analysis_test(
        name = name,
        impl = _test_foreign_hint_rejected_impl,
        target = name + "_subject",
        expect_failure = True,
    )

def _test_foreign_hint_rejected_impl(env, target):
    env.expect.that_target(target).failures().contains_predicate(
        matching.str_matches("*CcThriftHintInfo.include_prefix*must be a normalized relative path*"),
    )

def _own_libraries_to_link(target):
    prefix = "lib%s" % target.label.name
    return [
        library
        for linker_input in target[CcThriftInfo].cc_info.linking_context.linker_inputs.to_list()
        for library in linker_input.libraries
        if [archive for archive in [library.static_library, library.pic_static_library] if archive and archive.basename.startswith(prefix)]
    ]

def _one_archive_of_the_aspect_impl(env, target):
    built = [
        output.short_path
        for action in target.actions
        if action.mnemonic == "CppArchive"
        for output in action.outputs.to_list()
    ]
    archives = [f.short_path for f in target[CcThriftInfo].archives.to_list()]
    env.expect.that_collection(archives).has_size(1)
    env.expect.that_collection(built).contains_at_least(archives)
    libraries = _own_libraries_to_link(target)
    env.expect.that_collection(libraries).has_size(1)
    linked = [
        archive.short_path
        for library in libraries
        for archive in [library.static_library, library.pic_static_library]
        if archive
    ]
    env.expect.that_collection(linked).contains_exactly(built)

def _one_archive_of_the_library_impl(env, target):
    archives = [f.basename for f in target[DefaultInfo].files.to_list()]
    env.expect.that_collection(archives).has_size(1)
    env.expect.that_collection(archives).contains_predicate(matching.str_matches("lib%s_thrift*.a" % target.label.name.removesuffix("_subject")))

def _one_archive_config(force_pic, compilation_mode):
    return {
        "//command_line_option:compilation_mode": compilation_mode,
        "//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS,
        "//command_line_option:force_pic": force_pic,
    }

def _one_archive_of_the_library_test(name, force_pic, compilation_mode):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    util.helper_target(cc_thrift_library, name = name + "_subject", deps = [name + "_thrift"])
    analysis_test(
        name = name,
        impl = _one_archive_of_the_library_impl,
        target = name + "_subject",
        config_settings = _one_archive_config(force_pic, compilation_mode),
    )

def _one_archive_of_the_aspect_test(name, force_pic, compilation_mode):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"])
    analysis_test(
        name = name,
        impl = _one_archive_of_the_aspect_impl,
        target = name + "_subject",
        testing_aspect = _ASPECT_ACTIONS,
        config_settings = _one_archive_config(force_pic, compilation_mode),
    )

def _test_one_archive(name):
    _one_archive_of_the_library_test(name, force_pic = False, compilation_mode = "fastbuild")

def _test_one_archive_in_opt(name):
    _one_archive_of_the_library_test(name, force_pic = False, compilation_mode = "opt")

def _test_one_archive_with_force_pic(name):
    _one_archive_of_the_library_test(name, force_pic = True, compilation_mode = "opt")

def _test_one_archive_of_the_aspect(name):
    _one_archive_of_the_aspect_test(name, force_pic = False, compilation_mode = "fastbuild")

def _test_one_archive_of_the_aspect_in_opt(name):
    _one_archive_of_the_aspect_test(name, force_pic = False, compilation_mode = "opt")

def _test_one_archive_of_the_aspect_with_force_pic(name):
    _one_archive_of_the_aspect_test(name, force_pic = True, compilation_mode = "opt")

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
            _test_apache_bare_header_clash_across_packages,
            _test_generation_action,
            _test_providers,
            _test_output_group,
            _test_consumer_isystem_count,
            _test_header_clash_between_deps,
            _test_header_clash_through_thrift_deps,
            _test_header_clash_across_closures,
            _test_single_dep_validates_through_its_aspect,
            _test_union_without_cc_thrift_toolchain,
            _test_same_basename,
            _test_foreign_rule_shares_outputs,
            _test_include_path_validation,
            _test_include_prefix_at_include_root,
            _test_include_prefix_under_include_root,
            _test_two_include_prefixes,
            _test_empty_hint,
            _test_include_prefix_not_normalized,
            _test_two_equal_include_prefixes,
            _test_foreign_hint_parent_prefix,
            _test_foreign_hint_absolute_prefix,
            _test_one_archive,
            _test_one_archive_in_opt,
            _test_one_archive_with_force_pic,
            _test_one_archive_of_the_aspect,
            _test_one_archive_of_the_aspect_in_opt,
            _test_one_archive_of_the_aspect_with_force_pic,
        ],
    )

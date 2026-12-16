"""Analysis tests for the Java aspect and java_thrift_library."""

load("@rules_java//java/common:java_info.bzl", "JavaInfo")
load("@rules_testing//lib:analysis_test.bzl", "analysis_test", "test_suite")
load("@rules_testing//lib:truth.bzl", "matching")
load("@rules_testing//lib:util.bzl", "util")
load("//java:defs.bzl", "JavaThriftInfo", "default_java_thrift_aspect", "java_thrift_library")
load("//thrift:defs.bzl", "thrift_library")

_FAKE_TOOLCHAINS = [
    str(Label("//tests/toolchains:fake_thrift_toolchain")),
    str(Label("//tests/toolchains:fake_java_thrift_toolchain")),
]

_ASPECT_ACTIONS = util.make_testing_aspect(aspects = [default_java_thrift_aspect])

def _aspect_test(name, impl, target, expect_failure = False):
    analysis_test(
        name = name,
        impl = impl,
        target = target,
        testing_aspect = _ASPECT_ACTIONS,
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
        expect_failure = expect_failure,
    )

def _library_test(name, impl, target):
    analysis_test(
        name = name,
        impl = impl,
        target = target,
        config_settings = {"//command_line_option:extra_toolchains": _FAKE_TOOLCHAINS},
    )

def _flag_values(action, flag):
    argv = action.actual.argv
    return [argv[index + 1] for index, arg in enumerate(argv[:-1]) if arg == flag]

def _basenames(files):
    return [f.basename for f in files.to_list()]

def _test_generation_action(name):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"])
    _aspect_test(name, _test_generation_action_impl, name + "_subject")

def _test_generation_action_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftJavaGen")
    action.contains_flag_values([("--gen", "java:generated_annotations=suppress")])
    action.argv().contains("--strict")
    action.argv().contains_predicate(matching.str_endswith("fake_compiler.sh"))
    action.argv().contains_predicate(matching.str_endswith("tests/java/default.thrift"))
    env.expect.that_collection(_flag_values(action, "-I")).contains_exactly(["."])
    out = _flag_values(action, "-out")
    env.expect.that_collection(out).has_size(1)
    env.expect.that_collection(out).contains_predicate(matching.str_endswith(
        "/bin/tests/java/_java_thrift_java/test_generation_action_subject/default/gen",
    ))
    action.inputs().contains_predicate(matching.file_basename_equals("default.thrift"))

def _test_library_generator_options(name):
    util.helper_target(
        thrift_library,
        name = name + "_subject",
        srcs = ["default.thrift"],
        generator_options = {"java": ["beans"], "mstch_cpp2": ["json"]},
    )
    _aspect_test(name, _test_library_generator_options_impl, name + "_subject")

def _test_library_generator_options_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftJavaGen")
    action.contains_flag_values([("--gen", "java:generated_annotations=suppress,beans")])
    action.argv().not_contains_predicate(matching.str_matches("*json*"))

def _test_root_package(name):
    _aspect_test(name, _test_root_package_impl, "//:root_package_fixture")

def _test_root_package_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftJavaGen")
    env.expect.that_collection(_flag_values(action, "-I")).contains_exactly(["."])
    env.expect.that_collection(_flag_values(action, "-out")).contains_predicate(matching.str_endswith(
        "/bin/_java_thrift_java/root_package_fixture/root_package_fixture/gen",
    ))

def _test_srcjar_and_compile(name):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift", "other.thrift"])
    _aspect_test(name, _test_srcjar_and_compile_impl, name + "_subject")

def _test_srcjar_and_compile_impl(env, target):
    subject = env.expect.that_target(target)
    generations = [action for action in target.actions if action.mnemonic == "ThriftJavaGen"]
    env.expect.that_int(len(generations)).equals(2)
    srcjar = subject.action_named("ThriftJavaSrcJar")
    env.expect.that_collection([f.short_path for f in srcjar.actual.inputs.to_list() if f.is_directory]).contains_exactly([
        "tests/java/_java_thrift_java/test_srcjar_and_compile_subject/default/gen",
        "tests/java/_java_thrift_java/test_srcjar_and_compile_subject/other/gen",
    ])
    env.expect.that_collection([f.short_path for f in srcjar.actual.outputs.to_list()]).contains_exactly([
        "tests/java/_java_thrift_java/test_srcjar_and_compile_subject.srcjar",
    ])
    srcjar.argv().contains_predicate(matching.str_matches("META-INF/rules_thrift/srcjar=*java/private/srcjar_placeholder"))
    javac = subject.action_named("Javac")
    javac.argv().contains("-Xlint:none")
    javac.inputs().contains_predicate(matching.file_basename_equals("test_srcjar_and_compile_subject.srcjar"))
    javac.inputs().contains_predicate(matching.file_basename_equals("libfake_java_runtime-hjar.jar"))

def _test_same_basename(name):
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["same/a/x.thrift", "same/b/x.thrift"])
    _aspect_test(name, _test_same_basename_impl, name + "_subject")

def _test_same_basename_impl(env, target):
    outs = [
        out
        for action in target.actions
        if action.mnemonic == "ThriftJavaGen"
        for out in _flag_values(struct(actual = action), "-out")
    ]
    env.expect.that_collection(outs).has_size(2)
    env.expect.that_collection(outs).contains_predicate(matching.str_endswith(
        "/bin/tests/java/_java_thrift_java/test_same_basename_subject/same/a/x/gen",
    ))
    env.expect.that_collection(outs).contains_predicate(matching.str_endswith(
        "/bin/tests/java/_java_thrift_java/test_same_basename_subject/same/b/x/gen",
    ))

def _test_providers(name):
    util.helper_target(thrift_library, name = name + "_dep", srcs = ["many/m1.thrift"], strip_include_prefix = "many")
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"], deps = [name + "_dep"])
    _aspect_test(name, _test_providers_impl, name + "_subject")

def _test_providers_impl(env, target):
    info = target[JavaThriftInfo]
    env.expect.that_collection([f.short_path for f in info.srcjars.to_list()]).contains_exactly([
        "tests/java/_java_thrift_java/test_providers_subject.srcjar",
        "tests/java/_java_thrift_java/test_providers_dep.srcjar",
    ])
    java_info = info.java_info
    env.expect.that_collection(_basenames(depset(java_info.runtime_output_jars))).contains_exactly([
        "libtest_providers_subject.jar",
    ])
    env.expect.that_collection(_basenames(java_info.compile_jars)).contains_exactly([
        "libtest_providers_subject-hjar.jar",
        "libtest_providers_dep-hjar.jar",
    ])
    env.expect.that_collection(_basenames(java_info.transitive_runtime_jars)).contains_exactly([
        "libtest_providers_subject.jar",
        "libtest_providers_dep.jar",
        "libfake_java_runtime.jar",
    ])

def _test_diamond(name):
    util.helper_target(thrift_library, name = name + "_common", srcs = ["many/m1.thrift"])
    util.helper_target(thrift_library, name = name + "_left", srcs = ["default.thrift"], deps = [name + "_common"])
    util.helper_target(thrift_library, name = name + "_right", srcs = ["other.thrift"], deps = [name + "_common"])
    util.helper_target(java_thrift_library, name = name + "_left_java", deps = [name + "_left"])
    util.helper_target(java_thrift_library, name = name + "_subject", deps = [name + "_left", name + "_right"])
    util.helper_target(_diamond_rule, name = name + "_pair", left = name + "_left_java", both = name + "_subject")
    _library_test(name, _test_diamond_impl, name + "_pair")

def _diamond_rule_impl(ctx):
    return [_DiamondInfo(left = ctx.attr.left[JavaInfo], both = ctx.attr.both[JavaInfo])]

_DiamondInfo = provider(doc = "The JavaInfo of two java_thrift_library targets that share a thrift_library.", fields = ["left", "both"])

_diamond_rule = rule(
    implementation = _diamond_rule_impl,
    attrs = {"both": attr.label(), "left": attr.label()},
)

def _test_diamond_impl(env, target):
    left = target[_DiamondInfo].left
    both = target[_DiamondInfo].both
    common = [f for f in both.transitive_runtime_jars.to_list() if f.basename == "libtest_diamond_common.jar"]
    env.expect.that_collection(common).has_size(1)
    env.expect.that_collection([f for f in left.transitive_runtime_jars.to_list() if f.basename == "libtest_diamond_common.jar"]).contains_exactly(common)
    env.expect.that_collection(_basenames(both.transitive_runtime_jars)).contains_exactly([
        "libtest_diamond_left.jar",
        "libtest_diamond_right.jar",
        "libtest_diamond_common.jar",
        "libfake_java_runtime.jar",
    ])

def _test_output_group(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    util.helper_target(java_thrift_library, name = name + "_subject", deps = [name + "_thrift"])
    _library_test(name, _test_output_group_impl, name + "_subject")

def _test_output_group_impl(env, target):
    subject = env.expect.that_target(target)
    subject.output_group("thrift_generated_sources").contains_exactly([
        "tests/java/_java_thrift_java/test_output_group_thrift.srcjar",
    ])
    subject.default_outputs().contains_exactly([
        "tests/java/_java_thrift_java/libtest_output_group_thrift.jar",
    ])
    subject.has_provider(JavaInfo)
    env.expect.that_int(len([action for action in target.actions if action.mnemonic == "Javac"])).equals(0)

def _test_include_path_validation(name):
    util.helper_target(thrift_library, name = name + "_dep", srcs = ["many/m1.thrift"], strip_include_prefix = "many")
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"], deps = [name + "_dep"])
    _aspect_test(name, _test_include_path_validation_impl, name + "_subject")

def _test_include_path_validation_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftJavaValidateIncludePaths")
    argv = action.actual.argv
    env.expect.that_str(argv[0]).contains("tests/toolchains/fake_validator.sh")
    env.expect.that_collection(argv[argv.index("--sources") - 2:argv.index("--sources")]).contains_exactly([".", "tests/java/many"])
    env.expect.that_collection(argv[argv.index("--sources") + 1:argv.index("--headers")]).contains_exactly([
        "tests/java/default.thrift",
        str(Label("//tests/java:test_include_path_validation_subject")),
        "tests/java/many/m1.thrift",
        str(Label("//tests/java:test_include_path_validation_dep")),
    ])
    env.expect.that_collection(argv[argv.index("--headers") + 1:]).contains_exactly([])
    env.expect.that_collection([f.short_path for f in action.actual.inputs.to_list() if f.short_path.endswith(".thrift")]).contains_exactly([])
    env.expect.that_target(target).output_group("_validation").contains(
        "tests/java/_java_thrift_java/test_include_path_validation_subject.include_paths",
    )

def _test_class_path_validation(name):
    util.helper_target(thrift_library, name = name + "_base", srcs = ["other.thrift"])
    util.helper_target(thrift_library, name = name + "_dep", srcs = ["many/m1.thrift"], deps = [name + "_base"])
    util.helper_target(thrift_library, name = name + "_subject", srcs = ["default.thrift"], deps = [name + "_dep"])
    _aspect_test(name, _test_class_path_validation_impl, name + "_subject")

def _test_class_path_validation_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftJavaValidateClassPaths")
    argv = action.actual.argv
    env.expect.that_str(argv[0]).contains("java/private/validate_class_paths")
    env.expect.that_str(argv[1]).equals(argv[1].rsplit("/", 1)[0] + "/test_class_path_validation_subject.classes")
    env.expect.that_str(argv[2]).equals(str(Label("//tests/java:test_class_path_validation_subject")))
    trees = argv[argv.index("--trees") + 1:argv.index("--manifests")]
    env.expect.that_collection(trees).has_size(1)
    env.expect.that_collection(trees).contains_predicate(matching.str_endswith(
        "/bin/tests/java/_java_thrift_java/test_class_path_validation_subject/default/gen",
    ))
    manifests = argv[argv.index("--manifests") + 1:]
    env.expect.that_collection(manifests).has_size(1)
    env.expect.that_collection(manifests).contains_predicate(matching.str_endswith(
        "/bin/tests/java/_java_thrift_java/test_class_path_validation_dep.classes",
    ))
    env.expect.that_collection([f.short_path for f in action.actual.inputs.to_list() if f.short_path.endswith(".classes") or f.is_directory]).contains_exactly([
        "tests/java/_java_thrift_java/test_class_path_validation_subject/default/gen",
        "tests/java/_java_thrift_java/test_class_path_validation_dep.classes",
    ])
    env.expect.that_target(target).output_group("_validation").contains_exactly([
        "tests/java/_java_thrift_java/test_class_path_validation_subject.include_paths",
        "tests/java/_java_thrift_java/test_class_path_validation_subject.classes",
    ])

def _test_library_class_paths(name):
    util.helper_target(thrift_library, name = name + "_common", srcs = ["many/m1.thrift"])
    util.helper_target(thrift_library, name = name + "_left", srcs = ["default.thrift"], deps = [name + "_common"])
    util.helper_target(thrift_library, name = name + "_right", srcs = ["other.thrift"], deps = [name + "_common"])
    util.helper_target(java_thrift_library, name = name + "_subject", deps = [name + "_left", name + "_right"])
    _library_test(name, _test_library_class_paths_impl, name + "_subject")

def _test_library_class_paths_impl(env, target):
    action = env.expect.that_target(target).action_named("ThriftJavaValidateClassPaths")
    argv = action.actual.argv
    env.expect.that_str(argv[2]).equals("")
    env.expect.that_collection(argv[argv.index("--trees") + 1:argv.index("--manifests")]).contains_exactly([])
    env.expect.that_collection([path.rsplit("/", 1)[1] for path in argv[argv.index("--manifests") + 1:]]).contains_exactly([
        "test_library_class_paths_left.classes",
        "test_library_class_paths_right.classes",
    ])
    env.expect.that_collection([f.short_path for f in action.actual.inputs.to_list() if f.short_path.endswith(".classes")]).contains_exactly([
        "tests/java/_java_thrift_java/test_library_class_paths_left.classes",
        "tests/java/_java_thrift_java/test_library_class_paths_right.classes",
    ])
    env.expect.that_target(target).output_group("_validation").contains_exactly([
        "tests/java/_java_thrift_library/test_library_class_paths_subject.classes",
        "tests/java/_java_thrift_java/test_library_class_paths_left.classes",
        "tests/java/_java_thrift_java/test_library_class_paths_left.include_paths",
        "tests/java/_java_thrift_java/test_library_class_paths_right.classes",
        "tests/java/_java_thrift_java/test_library_class_paths_right.include_paths",
    ])

def _test_single_dep_checks_through_its_aspect(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    util.helper_target(java_thrift_library, name = name + "_subject", deps = [name + "_thrift"])
    _library_test(name, _test_single_dep_checks_through_its_aspect_impl, name + "_subject")

def _test_single_dep_checks_through_its_aspect_impl(env, target):
    env.expect.that_int(len([action for action in target.actions if action.mnemonic == "ThriftJavaValidateClassPaths"])).equals(0)
    env.expect.that_target(target).output_group("_validation").contains_exactly([
        "tests/java/_java_thrift_java/test_single_dep_checks_through_its_aspect_thrift.classes",
        "tests/java/_java_thrift_java/test_single_dep_checks_through_its_aspect_thrift.include_paths",
    ])

def _foreign_rule_impl(ctx):
    return [_SharedOutputsInfo(
        aspect_jars = [f.path for dep in ctx.attr.deps for f in dep[JavaThriftInfo].java_info.runtime_output_jars],
        library_jars = [f.path for f in ctx.attr.library[DefaultInfo].files.to_list()],
    )]

_SharedOutputsInfo = provider(
    doc = "The jars that a rule of its own gets through the default aspect and the ones of java_thrift_library.",
    fields = ["aspect_jars", "library_jars"],
)

_foreign_rule = rule(
    implementation = _foreign_rule_impl,
    attrs = {
        "deps": attr.label_list(aspects = [default_java_thrift_aspect]),
        "library": attr.label(),
    },
)

def _test_foreign_rule_shares_outputs(name):
    util.helper_target(thrift_library, name = name + "_thrift", srcs = ["default.thrift"])
    util.helper_target(java_thrift_library, name = name + "_java", deps = [name + "_thrift"])
    util.helper_target(_foreign_rule, name = name + "_subject", deps = [name + "_thrift"], library = name + "_java")
    _library_test(name, _test_foreign_rule_shares_outputs_impl, name + "_subject")

def _test_foreign_rule_shares_outputs_impl(env, target):
    info = target[_SharedOutputsInfo]
    env.expect.that_collection(info.aspect_jars).has_size(1)
    env.expect.that_collection(info.aspect_jars).contains_exactly(info.library_jars)

def java_thrift_aspect_test_suite(name):
    """Declares the analysis tests for the Java aspect and java_thrift_library.

    Args:
        name: name of the test suite.
    """
    test_suite(
        name = name,
        tests = [
            _test_generation_action,
            _test_library_generator_options,
            _test_root_package,
            _test_srcjar_and_compile,
            _test_same_basename,
            _test_providers,
            _test_diamond,
            _test_output_group,
            _test_include_path_validation,
            _test_foreign_rule_shares_outputs,
            _test_class_path_validation,
            _test_library_class_paths,
            _test_single_dep_checks_through_its_aspect,
        ],
    )

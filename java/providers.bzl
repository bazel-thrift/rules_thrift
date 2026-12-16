"""Providers of the Java rules: the generated library and the Java thrift toolchain."""

def _check(provider, field, value, expected_type):
    if type(value) != expected_type:
        fail("%s.%s must be a %s, got %s %r" % (provider, field, expected_type, type(value), value))

def _check_java_info(provider, field, value):
    if not hasattr(value, "transitive_runtime_jars") or not hasattr(value, "compile_jars"):
        fail("%s.%s must be a JavaInfo, got %s %r" % (provider, field, type(value), value))

def _java_thrift_info_init(*, java_info, srcjars):
    _check_java_info("JavaThriftInfo", "java_info", java_info)
    _check("JavaThriftInfo", "srcjars", srcjars, "depset")
    return {"java_info": java_info, "srcjars": srcjars}

JavaThriftInfo, _new_java_thrift_info = provider(
    doc = """The Java library generated for one thrift_library, compiled against the ones for its deps.

Every field is required. The constructor checks the type of each field, and fails naming it.""",
    fields = {
        "java_info": "JavaInfo: the classes of this thrift_library, exporting those of its deps.",
        "srcjars": "depset[File]: the source jar generated for this thrift_library and for all its deps.",
    },
    init = _java_thrift_info_init,
)

def _java_thrift_toolchain_info_init(*, generator, generator_options, runtime, javacopts, include_path_validator):
    _check("JavaThriftToolchainInfo", "generator", generator, "string")
    _check("JavaThriftToolchainInfo", "generator_options", generator_options, "list")
    _check_java_info("JavaThriftToolchainInfo", "runtime", runtime)
    _check("JavaThriftToolchainInfo", "javacopts", javacopts, "list")
    if not hasattr(include_path_validator, "executable"):
        fail("JavaThriftToolchainInfo.include_path_validator must be a FilesToRunProvider, got %s %r" % (type(include_path_validator), include_path_validator))
    return {
        "generator": generator,
        "generator_options": generator_options,
        "runtime": runtime,
        "javacopts": javacopts,
        "include_path_validator": include_path_validator,
    }

JavaThriftToolchainInfo, _new_java_thrift_toolchain_info = provider(
    doc = """How to generate and compile Java from thrift.

Every field is required. The constructor checks the type of each field, and fails naming it.""",
    fields = {
        "generator": "str: the compiler's --gen name, for example java.",
        "generator_options": "list[str]: options for every library, before its own generator_options.",
        "runtime": "JavaInfo: what the generated code compiles and runs against. It is a dep of every generated library, not an export.",
        "javacopts": "list[str]: javac flags for the generated sources.",
        "include_path_validator": "FilesToRunProvider: the exec tool that checks that no include path names two .thrift files.",
    },
    init = _java_thrift_toolchain_info_init,
)

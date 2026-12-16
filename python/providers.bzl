"""Providers of the Python rules: generated sources/stubs and the Python thrift toolchain."""

def _check(provider_name, field, value, expected_type):
    if type(value) != expected_type:
        fail("%s.%s must be a %s, got %s %r" % (provider_name, field, expected_type, type(value), value))

def _py_thrift_info_init(*, generated_sources, generated_stubs):
    _check("PyThriftInfo", "generated_sources", generated_sources, "depset")
    _check("PyThriftInfo", "generated_stubs", generated_stubs, "depset")
    return {
        "generated_sources": generated_sources,
        "generated_stubs": generated_stubs,
    }

PyThriftInfo, _new_py_thrift_info = provider(
    doc = """The Python outputs generated for one thrift_library and its transitive deps.

Every field is required. The constructor checks the type of each field without flattening depsets.""",
    fields = {
        "generated_sources": "depset[File]: generated directories carrying Python source files for this thrift_library and all its deps.",
        "generated_stubs": "depset[File]: generated directories carrying Python type stub (.pyi) files for this thrift_library and all its deps.",
    },
    init = _py_thrift_info_init,
)

def _py_thrift_toolchain_info_init(
        *,
        generator,
        generator_options,
        pyi_generator,
        pyi_generator_options,
        strip_empty_init_files,
        stager,
        include_path_validator):
    _check("PyThriftToolchainInfo", "generator", generator, "string")
    _check("PyThriftToolchainInfo", "generator_options", generator_options, "list")
    _check("PyThriftToolchainInfo", "pyi_generator", pyi_generator, "string")
    _check("PyThriftToolchainInfo", "pyi_generator_options", pyi_generator_options, "list")
    _check("PyThriftToolchainInfo", "strip_empty_init_files", strip_empty_init_files, "bool")
    return {
        "generator": generator,
        "generator_options": generator_options,
        "pyi_generator": pyi_generator,
        "pyi_generator_options": pyi_generator_options,
        "strip_empty_init_files": strip_empty_init_files,
        "stager": stager,
        "include_path_validator": include_path_validator,
    }

PyThriftToolchainInfo, _new_py_thrift_toolchain_info = provider(
    doc = "How to generate and stage Python code and type stubs from thrift.",
    fields = {
        "generator": "str: the compiler's --gen name for Python sources, for example py.",
        "generator_options": "list[str]: generator options for every library, before its own generator_options.",
        "pyi_generator": "str: optional second --gen name for .pyi type stubs, for example mstch_pyi. When empty, any .pyi files emitted by generator itself are still collected.",
        "pyi_generator_options": "list[str]: options for pyi_generator, before the library's own generator_options for that generator.",
        "strip_empty_init_files": "bool: whether to drop 0-byte __init__.py files when staging so shared parent namespaces act as PEP 420 namespace packages.",
        "stager": "FilesToRunProvider: the exec tool that filters, checks collisions, and stages generated trees.",
        "include_path_validator": "FilesToRunProvider: the exec tool that checks that no include path names two .thrift files.",
    },
    init = _py_thrift_toolchain_info_init,
)

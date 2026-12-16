"""Providers of the Python rules: generated sources/stubs and the Python thrift toolchain."""

_INIT_FILE_POLICIES = ("none", "empty", "all")

def _check(provider_name, field, value, expected_type):
    if type(value) != expected_type:
        fail("%s.%s must be a %s, got %s %r" % (provider_name, field, expected_type, type(value), value))

def _py_thrift_info_init(*, generated_sources, generated_stubs, staged_sources, staged_stubs):
    _check("PyThriftInfo", "generated_sources", generated_sources, "depset")
    _check("PyThriftInfo", "generated_stubs", generated_stubs, "depset")
    _check("PyThriftInfo", "staged_sources", staged_sources, "depset")
    _check("PyThriftInfo", "staged_stubs", staged_stubs, "depset")
    return {
        "generated_sources": generated_sources,
        "generated_stubs": generated_stubs,
        "staged_sources": staged_sources,
        "staged_stubs": staged_stubs,
    }

PyThriftInfo, _new_py_thrift_info = provider(
    doc = """The Python outputs generated and staged for one thrift_library and its transitive deps.

Every field is required. The constructor checks the type of each field without flattening depsets.""",
    fields = {
        "generated_sources": "depset[File]: raw generated directories produced by the Python generator for this thrift_library and all its deps.",
        "generated_stubs": "depset[File]: raw generated directories produced by pyi_generator for this thrift_library and all its deps; empty when the toolchain does not configure pyi_generator.",
        "staged_sources": "depset[File]: per-thrift_library staged .py directory artifacts for this thrift_library and all its deps.",
        "staged_stubs": "depset[File]: per-thrift_library staged .pyi directory artifacts for this thrift_library and all its deps.",
    },
    init = _py_thrift_info_init,
)

def _py_thrift_toolchain_info_init(
        *,
        generator,
        generator_options,
        pyi_generator,
        pyi_generator_options,
        init_file_policy,
        stager,
        include_path_validator):
    _check("PyThriftToolchainInfo", "generator", generator, "string")
    _check("PyThriftToolchainInfo", "generator_options", generator_options, "list")
    _check("PyThriftToolchainInfo", "pyi_generator", pyi_generator, "string")
    _check("PyThriftToolchainInfo", "pyi_generator_options", pyi_generator_options, "list")
    _check("PyThriftToolchainInfo", "init_file_policy", init_file_policy, "string")
    if init_file_policy not in _INIT_FILE_POLICIES:
        fail("PyThriftToolchainInfo.init_file_policy must be one of %r, got %r" % (_INIT_FILE_POLICIES, init_file_policy))
    return {
        "generator": generator,
        "generator_options": generator_options,
        "pyi_generator": pyi_generator,
        "pyi_generator_options": pyi_generator_options,
        "init_file_policy": init_file_policy,
        "stager": stager,
        "include_path_validator": include_path_validator,
    }

PyThriftToolchainInfo, _new_py_thrift_toolchain_info = provider(
    doc = "How to generate and stage Python code and type stubs from thrift.",
    fields = {
        "generator": "str: the compiler's --gen name for Python sources, for example py.",
        "generator_options": "list[str]: generator options for every library, before its own generator_options.",
        "pyi_generator": "str: optional second --gen name for .pyi type stubs, for example mstch_pyi. When empty, generated_stubs is empty and the per-node stub stager still scans direct generated_sources for any .pyi files emitted alongside .py.",
        "pyi_generator_options": "list[str]: options for pyi_generator, before the library's own generator_options for that generator.",
        "init_file_policy": "str: how generated __init__.py and __init__.pyi files are handled when staging (all, empty, or none).",
        "stager": "FilesToRunProvider: the exec tool that stages per-node trees, writes manifests, copies direct trees across repos when needed, and validates coverage and cross-tree collisions.",
        "include_path_validator": "FilesToRunProvider: the exec tool that checks that no include path names two .thrift files.",
    },
    init = _py_thrift_toolchain_info_init,
)

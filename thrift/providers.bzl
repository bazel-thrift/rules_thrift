"""Providers shared by thrift_library, the toolchains and the language rules."""

def _check(provider, field, value, expected_type):
    if type(value) != expected_type:
        fail("%s.%s must be a %s, got %s %r" % (provider, field, expected_type, type(value), value))

def _thrift_info_init(*, direct_sources, transitive_sources, include_root, transitive_include_roots, generator_options):
    _check("ThriftInfo", "direct_sources", direct_sources, "list")
    for source in direct_sources:
        _check("ThriftInfo", "direct_sources element", source, "File")
    _check("ThriftInfo", "transitive_sources", transitive_sources, "depset")
    _check("ThriftInfo", "include_root", include_root, "string")
    _check("ThriftInfo", "transitive_include_roots", transitive_include_roots, "depset")
    _check("ThriftInfo", "generator_options", generator_options, "dict")
    for generator, options in generator_options.items():
        _check("ThriftInfo", "generator_options key", generator, "string")
        _check("ThriftInfo", "generator_options[%r]" % generator, options, "list")
        for option in options:
            _check("ThriftInfo", "generator_options[%r] element" % generator, option, "string")
    return {
        "direct_sources": direct_sources,
        "transitive_sources": transitive_sources,
        "include_root": include_root,
        "transitive_include_roots": transitive_include_roots,
        "generator_options": generator_options,
    }

ThriftInfo, _new_thrift_info = provider(
    doc = """The .thrift sources of a thrift_library and of everything it includes.

Every field is required. The constructor checks the type of each field and of the elements of
direct_sources and generator_options, and fails naming the field. It does not look inside the
depsets, which would flatten them.""",
    fields = {
        "direct_sources": "list[File]: the library's own .thrift files.",
        "transitive_sources": "depset[File]: direct_sources of this library and of all its deps.",
        "include_root": "str: the directory that `include` paths are resolved against for direct_sources.",
        "transitive_include_roots": "depset[str]: include_root of this library and of all its deps.",
        "generator_options": "dict[str, list[str]]: generator name to the extra options for direct_sources.",
    },
    init = _thrift_info_init,
)

ThriftToolchainInfo = provider(
    doc = "A thrift compiler.",
    fields = {
        "compiler": "FilesToRunProvider: the compiler executable.",
        "compiler_flags": "list[str]: flags passed to every invocation.",
        "data": "depset[File]: files the compiler reads at run time, such as templates.",
        "env": "dict[str, str]: environment for every invocation.",
    },
)

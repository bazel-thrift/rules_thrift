"""Providers shared by thrift_library, the toolchains and the language rules."""

ThriftInfo = provider(
    doc = "The .thrift sources of a thrift_library and of everything it includes.",
    fields = {
        "direct_sources": "list[File]: the library's own .thrift files.",
        "transitive_sources": "depset[File]: direct_sources of this library and of all its deps.",
        "include_root": "str: the directory that `include` paths are resolved against for direct_sources.",
        "transitive_include_roots": "depset[str]: include_root of this library and of all its deps.",
        "generator_options": "dict[str, list[str]]: generator name to the extra options for direct_sources.",
    },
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

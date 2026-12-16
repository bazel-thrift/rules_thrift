"""Providers of the Java rules: the generated library and the Java thrift toolchain."""

JavaThriftInfo = provider(
    doc = "The Java library generated for one thrift_library, compiled against the ones for its deps.",
    fields = {
        "java_info": "JavaInfo: the classes of this thrift_library, exporting those of its deps.",
    },
)

JavaThriftToolchainInfo = provider(
    doc = "How to generate and compile Java from thrift.",
    fields = {
        "generator": "str: the compiler's --gen name, for example java.",
        "generator_options": "list[str]: options for every library, before its own generator_options.",
        "runtime": "JavaInfo: what the generated code compiles and runs against.",
        "javacopts": "list[str]: javac flags for the generated sources.",
    },
)

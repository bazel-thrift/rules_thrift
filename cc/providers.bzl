"""Providers of the C++ rules: the generated library, the C++ thrift toolchain and the C++ hint."""

def _check(field, value, expected_type):
    if type(value) != expected_type:
        fail("CcThriftInfo.%s must be a %s, got %s %r" % (field, expected_type, type(value), value))

def _cc_thrift_info_init(*, cc_info, archives, generated_sources):
    if not hasattr(cc_info, "compilation_context") or not hasattr(cc_info, "linking_context"):
        fail("CcThriftInfo.cc_info must be a CcInfo, got %s %r" % (type(cc_info), cc_info))
    _check("archives", archives, "depset")
    _check("generated_sources", generated_sources, "depset")
    return {
        "cc_info": cc_info,
        "archives": archives,
        "generated_sources": generated_sources,
    }

CcThriftInfo, _new_cc_thrift_info = provider(
    doc = """The C++ library generated for one thrift_library, linked with the ones for its deps.

Every field is required. The constructor checks the type of each field, and fails naming it.""",
    fields = {
        "cc_info": "CcInfo: the headers and archive of this thrift_library, with those of its deps, the runtime and the hints.",
        "archives": "depset[File]: the static library built for this thrift_library: the non-PIC one, or the PIC one when the toolchain builds no other. Linking reads both from cc_info.",
        "generated_sources": "depset[File]: the generated directory of each .thrift file of this thrift_library and of all its deps.",
    },
    init = _cc_thrift_info_init,
)

CcThriftToolchainInfo = provider(
    doc = "How to generate and compile C++ from thrift.",
    fields = {
        "generator": "str: the compiler's --gen name, for example mstch_cpp2.",
        "generator_options": "list[str]: options for every library, before its own generator_options.",
        "include_prefix_option": "str: the generator option that makes generated code include headers as <prefix>/<output_dir>/<file>, with {prefix} replaced. Empty when the generator needs none.",
        "output_dir": "str: the directory, under the package, that headers are included from.",
        "runtime": "CcInfo: what the generated code links against.",
        "copts": "list[str]: compile flags for the generated sources.",
        "include_path_validator": "FilesToRunProvider: the exec tool that checks that no include path names two .thrift files and that no two libraries generate the same header paths.",
    },
)

def _cc_thrift_hint_info_init(*, cc_info):
    if not hasattr(cc_info, "compilation_context") or not hasattr(cc_info, "linking_context"):
        fail("CcThriftHintInfo.cc_info must be a CcInfo, got %s %r" % (type(cc_info), cc_info))
    return {"cc_info": cc_info}

CcThriftHintInfo, _new_cc_thrift_hint_info = provider(
    doc = """The C++ libraries that the code generated for a thrift target depends on.

A target that returns it, put in aspect_hints of a thrift target, adds cc_info to the
generated code. The constructor checks that cc_info is a CcInfo.""",
    fields = {
        "cc_info": "CcInfo: what the generated code compiles and links against, besides the runtime.",
    },
    init = _cc_thrift_hint_info_init,
)

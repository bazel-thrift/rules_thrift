<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Public API for C++ code generated from thrift.

<a id="cc_thrift_hint"></a>

## cc_thrift_hint

<pre>
load("@rules_thrift//cc:defs.bzl", "cc_thrift_hint")

cc_thrift_hint(<a href="#cc_thrift_hint-name">name</a>, <a href="#cc_thrift_hint-deps">deps</a>, <a href="#cc_thrift_hint-include_prefix">include_prefix</a>)
</pre>

The C++ libraries that the code generated from a thrift target needs, such as the ones
that its cpp_include statements name, and the directory its headers go under. Put it in
aspect_hints of the thrift target. It returns CcThriftHintInfo, not CcInfo, so a C++ library put
in aspect_hints for another reason is ignored.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="cc_thrift_hint-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="cc_thrift_hint-deps"></a>deps |  The C++ libraries the generated code compiles and links against.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="cc_thrift_hint-include_prefix"></a>include_prefix |  A directory that the generated header paths start with: headers are included as <include_prefix>/<path under the include root>/<output_dir>/<file>. It keeps the header paths of an existing C++ code base when include paths are shorter, for example include_prefix = "schemas" for #include "schemas/gen-cpp2/ads_types.h" from a file included by its bare name. At most one hint of a thrift target may set it. Only include statements without a directory reach these headers: for an include with a directory, thrift1 writes the C++ include from that directory alone, without include_prefix. Files of such a target include each other by bare name, and the files they include need the same hint and the same path under their include root.   | String | optional |  `""`  |


<a id="cc_thrift_library"></a>

## cc_thrift_library

<pre>
load("@rules_thrift//cc:defs.bzl", "cc_thrift_library")

cc_thrift_library(<a href="#cc_thrift_library-name">name</a>, <a href="#cc_thrift_library-deps">deps</a>)
</pre>

The C++ code for thrift_library targets.

Code is generated and compiled once per thrift_library in the graph, so two targets of the same
rule that reach the same thrift_library share its objects. Headers are included as
<prefix>/<output_dir of the toolchain>/<file>. The prefix is the directory of the .thrift file
relative to its include root, so it matches the paths that `include` statements use; a file at
its include root has no prefix. With the default include root, the repository root, the prefix
is the package, for example #include "schemas/gen-cpp2/ads_types.h". A cc_thrift_hint with
include_prefix in aspect_hints of the thrift_library puts that directory in front of the prefix.
Two libraries in the deps of one cc_thrift_library must not generate the same header paths: a
validation action checks it, and --norun_validations skips it.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="cc_thrift_library-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="cc_thrift_library-deps"></a>deps |  The thrift_library targets to generate C++ for.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | required |  |


<a id="cc_thrift_toolchain"></a>

## cc_thrift_toolchain

<pre>
load("@rules_thrift//cc:defs.bzl", "cc_thrift_toolchain")

cc_thrift_toolchain(<a href="#cc_thrift_toolchain-name">name</a>, <a href="#cc_thrift_toolchain-copts">copts</a>, <a href="#cc_thrift_toolchain-generator">generator</a>, <a href="#cc_thrift_toolchain-generator_options">generator_options</a>, <a href="#cc_thrift_toolchain-include_path_validator">include_path_validator</a>,
                    <a href="#cc_thrift_toolchain-include_prefix_option">include_prefix_option</a>, <a href="#cc_thrift_toolchain-output_dir">output_dir</a>, <a href="#cc_thrift_toolchain-runtime">runtime</a>)
</pre>

Declares C++ code generation. Register it with a toolchain() of type @rules_thrift//cc:toolchain_type.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="cc_thrift_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="cc_thrift_toolchain-copts"></a>copts |  Compile flags for the generated sources.   | List of strings | optional |  `[]`  |
| <a id="cc_thrift_toolchain-generator"></a>generator |  The compiler's --gen name.   | String | optional |  `"mstch_cpp2"`  |
| <a id="cc_thrift_toolchain-generator_options"></a>generator_options |  Generator options for every library, for example process_in_event_base.   | List of strings | optional |  `[]`  |
| <a id="cc_thrift_toolchain-include_path_validator"></a>include_path_validator |  Checks that no include path names two .thrift files and that no two libraries generate the same header paths. The default builds from source with the C++ toolchain of the execution platform; set a prebuilt one where there is none. It runs as <tool> <output> <param file>, see the README.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `"@rules_thrift//cc/private:validate_include_paths"`  |
| <a id="cc_thrift_toolchain-include_prefix_option"></a>include_prefix_option |  The generator option for header include paths; {prefix} is the header prefix of the .thrift file, see cc_thrift_library. When empty (for example Apache Thrift cpp without include_prefix), each generated output directory is also added to system_includes so bare generated #include directives resolve, and bare header basenames are checked for collisions.   | String | optional |  `"include_prefix={prefix}"`  |
| <a id="cc_thrift_toolchain-output_dir"></a>output_dir |  Generated headers are included as <prefix>/<output_dir>/<file>.   | String | optional |  `"gen-cpp2"`  |
| <a id="cc_thrift_toolchain-runtime"></a>runtime |  The libraries the generated code uses, such as @fbthrift//:protocol.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | required |  |


<a id="CcThriftHintInfo"></a>

## CcThriftHintInfo

<pre>
load("@rules_thrift//cc:defs.bzl", "CcThriftHintInfo")

CcThriftHintInfo(*, <a href="#CcThriftHintInfo-cc_info">cc_info</a>, <a href="#CcThriftHintInfo-include_prefix">include_prefix</a>)
</pre>

The C++ libraries that the code generated for a thrift target depends on, and where its headers go.

A target that returns it, put in aspect_hints of a thrift target, adds cc_info to the
generated code and, when include_prefix is set, puts the generated headers under it. The
constructor checks that cc_info is a CcInfo and that include_prefix is "" or a normalized
relative path.

**FIELDS**

| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="CcThriftHintInfo-cc_info"></a>cc_info | CcInfo: what the generated code compiles and links against, besides the runtime. | none |
| <a id="CcThriftHintInfo-include_prefix"></a>include_prefix | str: the directory that the paths of the generated headers start with, before their path under the include root, or "" for none. | `""` |


<a id="CcThriftInfo"></a>

## CcThriftInfo

<pre>
load("@rules_thrift//cc:defs.bzl", "CcThriftInfo")

CcThriftInfo(*, <a href="#CcThriftInfo-cc_info">cc_info</a>, <a href="#CcThriftInfo-archives">archives</a>, <a href="#CcThriftInfo-generated_sources">generated_sources</a>)
</pre>

The C++ library generated for one thrift_library, linked with the ones for its deps.

Every field is required. The constructor checks the type of each field, and fails naming it.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="CcThriftInfo-cc_info"></a>cc_info | CcInfo: the headers and archive of this thrift_library, with those of its deps, the runtime and the hints. |
| <a id="CcThriftInfo-archives"></a>archives | depset[File]: the static library built for this thrift_library: the non-PIC one, or the PIC one when the toolchain builds no other. Linking reads both from cc_info. |
| <a id="CcThriftInfo-generated_sources"></a>generated_sources | depset[File]: the generated directory of each .thrift file of this thrift_library and of all its deps. |


<a id="CcThriftToolchainInfo"></a>

## CcThriftToolchainInfo

<pre>
load("@rules_thrift//cc:defs.bzl", "CcThriftToolchainInfo")

CcThriftToolchainInfo(<a href="#CcThriftToolchainInfo-generator">generator</a>, <a href="#CcThriftToolchainInfo-generator_options">generator_options</a>, <a href="#CcThriftToolchainInfo-include_prefix_option">include_prefix_option</a>, <a href="#CcThriftToolchainInfo-output_dir">output_dir</a>, <a href="#CcThriftToolchainInfo-runtime">runtime</a>,
                      <a href="#CcThriftToolchainInfo-copts">copts</a>, <a href="#CcThriftToolchainInfo-include_path_validator">include_path_validator</a>)
</pre>

How to generate and compile C++ from thrift.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="CcThriftToolchainInfo-generator"></a>generator |  str: the compiler's --gen name, for example mstch_cpp2.    |
| <a id="CcThriftToolchainInfo-generator_options"></a>generator_options |  list[str]: options for every library, before its own generator_options.    |
| <a id="CcThriftToolchainInfo-include_prefix_option"></a>include_prefix_option |  str: the generator option that makes generated code include headers as <prefix>/<output_dir>/<file>, with {prefix} replaced. When empty, each generated output directory is also added to system_includes so bare generated #include directives resolve, and bare header basenames are checked for collisions.    |
| <a id="CcThriftToolchainInfo-output_dir"></a>output_dir |  str: the directory, under the package, that headers are included from.    |
| <a id="CcThriftToolchainInfo-runtime"></a>runtime |  CcInfo: what the generated code links against.    |
| <a id="CcThriftToolchainInfo-copts"></a>copts |  list[str]: compile flags for the generated sources.    |
| <a id="CcThriftToolchainInfo-include_path_validator"></a>include_path_validator |  FilesToRunProvider: the exec tool that checks that no include path names two .thrift files and that no two libraries generate the same header paths.    |


<a id="cc_thrift_aspect"></a>

## cc_thrift_aspect

<pre>
load("@rules_thrift//cc:defs.bzl", "cc_thrift_aspect")

cc_thrift_aspect(<a href="#cc_thrift_aspect-name">name</a>, <a href="#cc_thrift_aspect-thrift_toolchain_type">thrift_toolchain_type</a>, <a href="#cc_thrift_aspect-cc_thrift_toolchain_type">cc_thrift_toolchain_type</a>)
</pre>

Returns an aspect that generates C++ with the toolchains of the given types.

Assign the result to a global in a .bzl file and pass it to cc_thrift_library_rule.
Each aspect is a variant: it generates into _cc_thrift_<name> in each package, so one build
can use several thrift compilers. Two aspects with the same name declare the same outputs,
and Bazel reports conflicting actions.


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="cc_thrift_aspect-name"></a>name |  the name of the variant, matching [a-z0-9_]+. "cc" is reserved for default_cc_thrift_aspect.   |  none |
| <a id="cc_thrift_aspect-thrift_toolchain_type"></a>thrift_toolchain_type |  the toolchain type of the thrift compiler.   |  `Label("@rules_thrift//thrift:toolchain_type")` |
| <a id="cc_thrift_aspect-cc_thrift_toolchain_type"></a>cc_thrift_toolchain_type |  the toolchain type of the C++ generator and runtime.   |  `Label("@rules_thrift//cc:toolchain_type")` |

**RETURNS**

An aspect.


<a id="cc_thrift_library_rule"></a>

## cc_thrift_library_rule

<pre>
load("@rules_thrift//cc:defs.bzl", "cc_thrift_library_rule")

cc_thrift_library_rule(<a href="#cc_thrift_library_rule-aspect">aspect</a>, <a href="#cc_thrift_library_rule-cc_thrift_toolchain_type">cc_thrift_toolchain_type</a>)
</pre>

Returns a cc_thrift_library rule that generates C++ through the given aspect.

**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="cc_thrift_library_rule-aspect"></a>aspect |  an aspect from cc_thrift_aspect.   |  none |
| <a id="cc_thrift_library_rule-cc_thrift_toolchain_type"></a>cc_thrift_toolchain_type |  the cc_thrift_toolchain_type passed to cc_thrift_aspect, as a Label. The rule checks the generated header paths of its deps together with the validator of that toolchain, and fails in analysis when a dep was generated with another type.   |  none |

**RETURNS**

A rule.


<a id="default_cc_thrift_aspect"></a>

## default_cc_thrift_aspect

<pre>
load("@rules_thrift//cc:defs.bzl", "default_cc_thrift_aspect")

default_cc_thrift_aspect()
</pre>

Generates and compiles C++ for each thrift_library reachable through deps, and returns CcThriftInfo for it. A rule that attaches it to an attribute gets the same actions and outputs as cc_thrift_library on the same libraries.

**ASPECT ATTRIBUTES**


| Name | Type |
| :------------- | :------------- |
| deps| String |


**ATTRIBUTES**




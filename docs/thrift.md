<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Public API for describing thrift sources and compilers.

<a id="thrift_library"></a>

## thrift_library

<pre>
load("@rules_thrift//thrift:defs.bzl", "thrift_library")

thrift_library(<a href="#thrift_library-name">name</a>, <a href="#thrift_library-deps">deps</a>, <a href="#thrift_library-srcs">srcs</a>, <a href="#thrift_library-generator_options">generator_options</a>, <a href="#thrift_library-strip_include_prefix">strip_include_prefix</a>)
</pre>

A set of .thrift files and the thrift_library targets they include.

Every `include "path"` in srcs must name a file in srcs or in the srcs of a transitive dep,
relative to that library's include root. Language rules, such as cc_thrift_library, generate
code once for each thrift_library in the graph, from its own srcs.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="thrift_library-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="thrift_library-deps"></a>deps |  The thrift_library targets that srcs include.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="thrift_library-srcs"></a>srcs |  The .thrift files of this library. All must be source files, or all generated.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | required |  |
| <a id="thrift_library-generator_options"></a>generator_options |  Extra generator options for srcs, by generator name. For example, {"mstch_cpp2": ["types_cpp_splits=8"]}. They apply to this library only, not to its deps.   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> List of strings</a> | optional |  `{}`  |
| <a id="thrift_library-strip_include_prefix"></a>strip_include_prefix |  The directory that `include` paths are relative to, for srcs and for files that include them. Relative to the package, or to the repository root when it starts with /. The default is the repository root, so `include` paths start with the package path. "." and "" name the package directory.   | String | optional |  `"/"`  |


<a id="thrift_toolchain"></a>

## thrift_toolchain

<pre>
load("@rules_thrift//thrift:defs.bzl", "thrift_toolchain")

thrift_toolchain(<a href="#thrift_toolchain-name">name</a>, <a href="#thrift_toolchain-data">data</a>, <a href="#thrift_toolchain-compiler">compiler</a>, <a href="#thrift_toolchain-compiler_flags">compiler_flags</a>, <a href="#thrift_toolchain-env">env</a>)
</pre>

Declares a thrift compiler. Register it with a toolchain() of type @rules_thrift//thrift:toolchain_type.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="thrift_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="thrift_toolchain-data"></a>data |  Files the compiler reads at run time.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="thrift_toolchain-compiler"></a>compiler |  The thrift compiler, for example fbthrift's thrift1.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="thrift_toolchain-compiler_flags"></a>compiler_flags |  Flags for every invocation, before the generator flags.   | List of strings | optional |  `[]`  |
| <a id="thrift_toolchain-env"></a>env |  Environment for every invocation. Values may use $(execpath) on data.   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |


<a id="ThriftInfo"></a>

## ThriftInfo

<pre>
load("@rules_thrift//thrift:defs.bzl", "ThriftInfo")

ThriftInfo(*, <a href="#ThriftInfo-direct_sources">direct_sources</a>, <a href="#ThriftInfo-transitive_sources">transitive_sources</a>, <a href="#ThriftInfo-include_root">include_root</a>, <a href="#ThriftInfo-transitive_include_roots">transitive_include_roots</a>,
           <a href="#ThriftInfo-generator_options">generator_options</a>)
</pre>

The .thrift sources of a thrift_library and of everything it includes.

Every field is required. The constructor checks the type of each field and of the elements of
direct_sources and generator_options, and fails naming the field. It does not look inside the
depsets, which would flatten them.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="ThriftInfo-direct_sources"></a>direct_sources | list[File]: the library's own .thrift files. |
| <a id="ThriftInfo-transitive_sources"></a>transitive_sources | depset[File]: direct_sources of this library and of all its deps. |
| <a id="ThriftInfo-include_root"></a>include_root | str: the directory that `include` paths are resolved against for direct_sources. |
| <a id="ThriftInfo-transitive_include_roots"></a>transitive_include_roots | depset[str]: include_root of this library and of all its deps. |
| <a id="ThriftInfo-generator_options"></a>generator_options | dict[str, list[str]]: generator name to the extra options for direct_sources. |


<a id="ThriftToolchainInfo"></a>

## ThriftToolchainInfo

<pre>
load("@rules_thrift//thrift:defs.bzl", "ThriftToolchainInfo")

ThriftToolchainInfo(<a href="#ThriftToolchainInfo-compiler">compiler</a>, <a href="#ThriftToolchainInfo-compiler_flags">compiler_flags</a>, <a href="#ThriftToolchainInfo-data">data</a>, <a href="#ThriftToolchainInfo-env">env</a>)
</pre>

A thrift compiler.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="ThriftToolchainInfo-compiler"></a>compiler |  FilesToRunProvider: the compiler executable.    |
| <a id="ThriftToolchainInfo-compiler_flags"></a>compiler_flags |  list[str]: flags passed to every invocation.    |
| <a id="ThriftToolchainInfo-data"></a>data |  depset[File]: files the compiler reads at run time, such as templates.    |
| <a id="ThriftToolchainInfo-env"></a>env |  dict[str, str]: environment for every invocation.    |



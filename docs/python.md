<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Public API for provider-agnostic Python code generated from thrift.

<a id="default_py_thrift_sources"></a>

## default_py_thrift_sources

<pre>
load("@rules_thrift//python:defs.bzl", "default_py_thrift_sources")

default_py_thrift_sources(<a href="#default_py_thrift_sources-name">name</a>, <a href="#default_py_thrift_sources-aspect_name">aspect_name</a>, <a href="#default_py_thrift_sources-copy_direct">copy_direct</a>, <a href="#default_py_thrift_sources-expected_thrift_name">expected_thrift_name</a>,
                          <a href="#default_py_thrift_sources-expected_thrift_package">expected_thrift_package</a>, <a href="#default_py_thrift_sources-expected_thrift_raw">expected_thrift_raw</a>, <a href="#default_py_thrift_sources-library_name">library_name</a>, <a href="#default_py_thrift_sources-mode">mode</a>, <a href="#default_py_thrift_sources-py_deps">py_deps</a>,
                          <a href="#default_py_thrift_sources-thrift">thrift</a>)
</pre>

Exposes one thrift_library's per-node staged Python sources or .pyi stubs and validates dependency coverage and cross-tree collisions.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="default_py_thrift_sources-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="default_py_thrift_sources-aspect_name"></a>aspect_name |  Variant name of the py_thrift_aspect, verified in analysis.   | String | optional |  `"py"`  |
| <a id="default_py_thrift_sources-copy_direct"></a>copy_direct |  When true (external-repo thrift_library fallback), copies only this node's direct staged tree into the local package.   | Boolean | optional |  `False`  |
| <a id="default_py_thrift_sources-expected_thrift_name"></a>expected_thrift_name |  Target name of thrift computed at loading time for alias mismatch detection.   | String | optional |  `""`  |
| <a id="default_py_thrift_sources-expected_thrift_package"></a>expected_thrift_package |  Package of thrift computed at loading time for alias mismatch detection.   | String | optional |  `""`  |
| <a id="default_py_thrift_sources-expected_thrift_raw"></a>expected_thrift_raw |  Original thrift label string passed to py_thrift_library, for diagnostics.   | String | optional |  `""`  |
| <a id="default_py_thrift_sources-library_name"></a>library_name |  Name of the enclosing py_thrift_library target.   | String | required |  |
| <a id="default_py_thrift_sources-mode"></a>mode |  Which per-node staged tree to expose: py (.py only), pyi (.pyi only), or inline (.py and .pyi together).   | String | optional |  `"py"`  |
| <a id="default_py_thrift_sources-py_deps"></a>py_deps |  The py_thrift_library or py_library deps of the enclosing py_thrift_library, inspected for coverage and cross-tree collision validation.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="default_py_thrift_sources-thrift"></a>thrift |  The thrift_library target wrapped by this py_thrift_library.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="py_thrift_toolchain"></a>

## py_thrift_toolchain

<pre>
load("@rules_thrift//python:defs.bzl", "py_thrift_toolchain")

py_thrift_toolchain(<a href="#py_thrift_toolchain-name">name</a>, <a href="#py_thrift_toolchain-generator">generator</a>, <a href="#py_thrift_toolchain-generator_options">generator_options</a>, <a href="#py_thrift_toolchain-include_path_validator">include_path_validator</a>, <a href="#py_thrift_toolchain-init_file_policy">init_file_policy</a>,
                    <a href="#py_thrift_toolchain-pyi_generator">pyi_generator</a>, <a href="#py_thrift_toolchain-pyi_generator_options">pyi_generator_options</a>, <a href="#py_thrift_toolchain-stager">stager</a>)
</pre>

Declares Python code generation from thrift.

Register it with a toolchain() of type @rules_thrift//python:toolchain_type. The Python runtime
library itself is passed through make_py_thrift_library(runtime = [...]) or the Bzlmod binding
extension so it stays in the consumer's Python ruleset without coupling rules_thrift to any
Python provider.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="py_thrift_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="py_thrift_toolchain-generator"></a>generator |  The compiler's --gen name for Python sources, for example py.   | String | optional |  `"py"`  |
| <a id="py_thrift_toolchain-generator_options"></a>generator_options |  Generator options for every library, for example enum and type_hints.   | List of strings | optional |  `[]`  |
| <a id="py_thrift_toolchain-include_path_validator"></a>include_path_validator |  Checks that no include path names two .thrift files under different include roots.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `"@rules_thrift//cc/private:validate_include_paths"`  |
| <a id="py_thrift_toolchain-init_file_policy"></a>init_file_policy |  How generated __init__.py and __init__.pyi files are handled during per-node staging: - "all" (default): drop every generated __init__.py and __init__.pyi file so a library with   namespace py acme and another with namespace py acme.alpha in separate per-thrift_library trees   compose across sys.path and type-checker search paths via PEP 420 out of the box (omitting   generated __all__ lists). - "empty": drop only 0-byte __init__.py and __init__.pyi files; sibling subpackages under an empty   parent namespace still compose while non-empty leaf __init__.py / __init__.pyi files are kept   (a parent namespace that defines its own types will shadow child subpackages in separate trees). - "none": keep every generated __init__.py and __init__.pyi file verbatim; if two thrift_library   targets in a closure emit the same __init__.py or __init__.pyi path, validation reports a   collision.   | String | optional |  `"all"`  |
| <a id="py_thrift_toolchain-pyi_generator"></a>pyi_generator |  Optional second --gen name that generates .pyi type stubs, for example mstch_pyi. When empty, no second compiler invocation runs and PyThriftInfo.generated_stubs is empty, while the per-node stub stager still scans direct generated_sources for any .pyi files emitted alongside .py.   | String | optional |  `""`  |
| <a id="py_thrift_toolchain-pyi_generator_options"></a>pyi_generator_options |  Generator options for pyi_generator, before each library's own generator_options.   | List of strings | optional |  `[]`  |
| <a id="py_thrift_toolchain-stager"></a>stager |  Stages each thrift_library's direct generated outputs into .py and .pyi trees with module manifests, applies init_file_policy, copies a single direct tree for cross-repo fallback when needed, and validates dependency coverage and cross-tree module collisions. The default builds from source with the execution platform's C++ toolchain (POSIX: Linux and macOS); override with a prebuilt tool where needed.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `"@rules_thrift//python/private:stage_py_thrift"`  |


<a id="PyThriftInfo"></a>

## PyThriftInfo

<pre>
load("@rules_thrift//python:defs.bzl", "PyThriftInfo")

PyThriftInfo(*, <a href="#PyThriftInfo-generated_sources">generated_sources</a>, <a href="#PyThriftInfo-generated_stubs">generated_stubs</a>, <a href="#PyThriftInfo-staged_sources">staged_sources</a>, <a href="#PyThriftInfo-staged_stubs">staged_stubs</a>)
</pre>

The Python outputs generated and staged for one thrift_library and its transitive deps.

Every field is required. The constructor checks the type of each field without flattening depsets.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="PyThriftInfo-generated_sources"></a>generated_sources | depset[File]: raw generated directories produced by the Python generator for this thrift_library and all its deps. |
| <a id="PyThriftInfo-generated_stubs"></a>generated_stubs | depset[File]: raw generated directories produced by pyi_generator for this thrift_library and all its deps; empty when the toolchain does not configure pyi_generator. |
| <a id="PyThriftInfo-staged_sources"></a>staged_sources | depset[File]: per-thrift_library staged .py directory artifacts for this thrift_library and all its deps. |
| <a id="PyThriftInfo-staged_stubs"></a>staged_stubs | depset[File]: per-thrift_library staged .pyi directory artifacts for this thrift_library and all its deps. |


<a id="PyThriftToolchainInfo"></a>

## PyThriftToolchainInfo

<pre>
load("@rules_thrift//python:defs.bzl", "PyThriftToolchainInfo")

PyThriftToolchainInfo(*, <a href="#PyThriftToolchainInfo-generator">generator</a>, <a href="#PyThriftToolchainInfo-generator_options">generator_options</a>, <a href="#PyThriftToolchainInfo-pyi_generator">pyi_generator</a>, <a href="#PyThriftToolchainInfo-pyi_generator_options">pyi_generator_options</a>,
                      <a href="#PyThriftToolchainInfo-init_file_policy">init_file_policy</a>, <a href="#PyThriftToolchainInfo-stager">stager</a>, <a href="#PyThriftToolchainInfo-include_path_validator">include_path_validator</a>)
</pre>

How to generate and stage Python code and type stubs from thrift.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="PyThriftToolchainInfo-generator"></a>generator | str: the compiler's --gen name for Python sources, for example py. |
| <a id="PyThriftToolchainInfo-generator_options"></a>generator_options | list[str]: generator options for every library, before its own generator_options. |
| <a id="PyThriftToolchainInfo-pyi_generator"></a>pyi_generator | str: optional second --gen name for .pyi type stubs, for example mstch_pyi. When empty, generated_stubs is empty and the per-node stub stager still scans direct generated_sources for any .pyi files emitted alongside .py. |
| <a id="PyThriftToolchainInfo-pyi_generator_options"></a>pyi_generator_options | list[str]: options for pyi_generator, before the library's own generator_options for that generator. |
| <a id="PyThriftToolchainInfo-init_file_policy"></a>init_file_policy | str: how generated __init__.py and __init__.pyi files are handled when staging (all, empty, or none). |
| <a id="PyThriftToolchainInfo-stager"></a>stager | FilesToRunProvider: the exec tool that stages per-node trees, writes manifests, copies direct trees across repos when needed, and validates coverage and cross-tree collisions. |
| <a id="PyThriftToolchainInfo-include_path_validator"></a>include_path_validator | FilesToRunProvider: the exec tool that checks that no include path names two .thrift files. |


<a id="make_py_thrift_library"></a>

## make_py_thrift_library

<pre>
load("@rules_thrift//python:defs.bzl", "make_py_thrift_library")

make_py_thrift_library(*, <a href="#make_py_thrift_library-py_library">py_library</a>, <a href="#make_py_thrift_library-sources_rule">sources_rule</a>, <a href="#make_py_thrift_library-aspect_name">aspect_name</a>, <a href="#make_py_thrift_library-runtime">runtime</a>, <a href="#make_py_thrift_library-pyi_srcs_attr">pyi_srcs_attr</a>,
                       <a href="#make_py_thrift_library-type_deps_attr">type_deps_attr</a>)
</pre>

Returns a py_thrift_library macro bound to the caller's py_library rule.

Each py_thrift_library wraps one thrift_library 1:1 and mirrors its dependencies through deps
(analogous to py_proto_library / go_proto_library). Thrift code generation and per-node staging
run once per thrift_library inside py_thrift_aspect. For thrift_library targets in the same
repository, py_thrift_library forwards the aspect's staged directory directly with zero copies
and sets imports to that directory; the consumer's py_library composes transitive trees and
type-checking stubs through deps without rules_thrift referencing any Python ruleset provider.

When wrapping a thrift_library from an external repository that does not define its own
py_thrift_library, the bridge falls back to an O(1) copy of only that single direct node's
staged tree into the local package so imports stay within the workspace root.

A _validation action (ThriftPyValidate) reads per-node module manifests across deps to fail the
build on cross-tree module collisions or missing py_thrift_library deps. Validation covers the
closure of each py_thrift_library and not unrelated py_thrift_library targets joined only at an
arbitrary downstream consumer such as py_test or py_binary.

When type_deps_attr is set (default "pyi_deps"; also supports "type_deps"), .py runtime sources
and .pyi type stubs are staged into separate per-node directories. The stub tree is wrapped in
a private py_library using pyi_srcs_attr and attached via type_deps_attr so type checkers see
the stub import root while runtime sys.path and runfiles stay free of .pyi files.

When type_deps_attr is None, .py and .pyi files are staged together in one PEP 561 inline tree
passed to py_library(srcs = ...).


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="make_py_thrift_library-py_library"></a>py_library |  the consumer's py_library rule or macro.   |  none |
| <a id="make_py_thrift_library-sources_rule"></a>sources_rule |  a bridge rule from py_thrift_sources_rule (defaults to default_py_thrift_sources).   |  `<rule default_py_thrift_sources>` |
| <a id="make_py_thrift_library-aspect_name"></a>aspect_name |  variant name of the py_thrift_aspect bound to sources_rule (defaults to "py").   |  `"py"` |
| <a id="make_py_thrift_library-runtime"></a>runtime |  list of Python runtime library targets passed to py_library(deps = ...).   |  `[]` |
| <a id="make_py_thrift_library-pyi_srcs_attr"></a>pyi_srcs_attr |  attribute name on the private stub py_library that receives the staged .pyi tree (for example "pyi_srcs" or "srcs"). Ignored when type_deps_attr is None.   |  `"pyi_srcs"` |
| <a id="make_py_thrift_library-type_deps_attr"></a>type_deps_attr |  attribute name on py_library for type-checking-only dependencies (for example "pyi_deps" or "type_deps"), or None for PEP 561 inline staging in srcs.   |  `"pyi_deps"` |

**RETURNS**

A py_thrift_library(name, thrift, deps = [], data = [], visibility = None, tags = [], **kwargs) macro.


<a id="py_thrift_aspect"></a>

## py_thrift_aspect

<pre>
load("@rules_thrift//python:defs.bzl", "py_thrift_aspect")

py_thrift_aspect(<a href="#py_thrift_aspect-name">name</a>, <a href="#py_thrift_aspect-thrift_toolchain_type">thrift_toolchain_type</a>, <a href="#py_thrift_aspect-py_thrift_toolchain_type">py_thrift_toolchain_type</a>)
</pre>

Returns an aspect that generates and stages Python code with the given toolchain types.

Assign the result to a global in a .bzl file and pass it to py_thrift_sources_rule.
Each aspect variant writes to _py_thrift_<name> in each package so one build can use
multiple thrift compilers or generator configurations without action collisions.


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="py_thrift_aspect-name"></a>name |  the name of the variant, matching [a-z0-9_]+. "py" is reserved for default_py_thrift_aspect.   |  none |
| <a id="py_thrift_aspect-thrift_toolchain_type"></a>thrift_toolchain_type |  the toolchain type of the thrift compiler.   |  `Label("@rules_thrift//thrift:toolchain_type")` |
| <a id="py_thrift_aspect-py_thrift_toolchain_type"></a>py_thrift_toolchain_type |  the toolchain type of the Python generator and stager.   |  `Label("@rules_thrift//python:toolchain_type")` |

**RETURNS**

An aspect.


<a id="py_thrift_sources_rule"></a>

## py_thrift_sources_rule

<pre>
load("@rules_thrift//python:defs.bzl", "py_thrift_sources_rule")

py_thrift_sources_rule(<a href="#py_thrift_sources_rule-aspect">aspect</a>, <a href="#py_thrift_sources_rule-py_thrift_toolchain_type">py_thrift_toolchain_type</a>)
</pre>

Returns a bridge rule that exposes one thrift_library's per-node staged Python tree.

Assign the result to a global in a .bzl file and pass it as sources_rule (with the matching
aspect_name) to make_py_thrift_library when using a custom py_thrift_aspect variant.


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="py_thrift_sources_rule-aspect"></a>aspect |  an aspect from py_thrift_aspect.   |  none |
| <a id="py_thrift_sources_rule-py_thrift_toolchain_type"></a>py_thrift_toolchain_type |  the py_thrift_toolchain_type passed to py_thrift_aspect, as a Label. The rule checks in analysis that thrift was visited by an aspect using the same toolchain type.   |  none |

**RETURNS**

A rule.


<a id="default_py_thrift_aspect"></a>

## default_py_thrift_aspect

<pre>
load("@rules_thrift//python:defs.bzl", "default_py_thrift_aspect")

default_py_thrift_aspect()
</pre>

Generates and stages Python sources (and optional .pyi stubs) once per thrift_library reachable through deps, returning PyThriftInfo.

**ASPECT ATTRIBUTES**


| Name | Type |
| :------------- | :------------- |
| deps| String |


**ATTRIBUTES**




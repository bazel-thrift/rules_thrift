<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Public API for provider-agnostic Python code generated from thrift.

<a id="default_py_thrift_stage"></a>

## default_py_thrift_stage

<pre>
load("@rules_thrift//python:defs.bzl", "default_py_thrift_stage")

default_py_thrift_stage(<a href="#default_py_thrift_stage-name">name</a>, <a href="#default_py_thrift_stage-deps">deps</a>, <a href="#default_py_thrift_stage-library_name">library_name</a>, <a href="#default_py_thrift_stage-mode">mode</a>)
</pre>

Stages generated Python sources or .pyi stubs from thrift_library deps into a single directory artifact.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="default_py_thrift_stage-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="default_py_thrift_stage-deps"></a>deps |  The thrift_library targets whose generated Python files are staged.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | required |  |
| <a id="default_py_thrift_stage-library_name"></a>library_name |  Name of the enclosing py_thrift_library, used to place the staged directory at _py_thrift/<library_name>/<py\|pyi>.   | String | required |  |
| <a id="default_py_thrift_stage-mode"></a>mode |  Which generated files to stage: py (.py only), pyi (.pyi only), or inline (.py and .pyi together).   | String | optional |  `"py"`  |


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
| <a id="py_thrift_toolchain-init_file_policy"></a>init_file_policy |  How generated __init__.py and __init__.pyi files are handled during staging: - "empty" (default): drop 0-byte __init__.py and __init__.pyi stubs so sibling subpackages under   an empty parent namespace act as PEP 420 namespace packages while preserving non-empty leaf   __init__.py and __init__.pyi files. - "all": drop every generated __init__.py and __init__.pyi file so parent namespaces that define   their own types and child subpackages in separate py_thrift_library targets compose across   sys.path and type-checker search paths without shadowing each other (omitting generated __all__   lists). - "none": keep every generated __init__.py and __init__.pyi file verbatim; if two thrift_library   targets in one closure both emit the same __init__.py or __init__.pyi path, staging reports a   collision.   | String | optional |  `"empty"`  |
| <a id="py_thrift_toolchain-pyi_generator"></a>pyi_generator |  Optional second --gen name that generates .pyi type stubs, for example mstch_pyi. When empty, no second compiler invocation runs and PyThriftInfo.generated_stubs is empty, while the stub stager still scans generated_sources for any .pyi files emitted alongside .py.   | String | optional |  `""`  |
| <a id="py_thrift_toolchain-pyi_generator_options"></a>pyi_generator_options |  Generator options for pyi_generator, before each library's own generator_options.   | List of strings | optional |  `[]`  |
| <a id="py_thrift_toolchain-stager"></a>stager |  Stages generated trees into separate .py and .pyi trees, applies init_file_policy, and fails on module path collisions within a closure. The default builds from source with the execution platform's C++ toolchain (POSIX: Linux and macOS); override with a prebuilt tool where needed.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `"@rules_thrift//python/private:stage_py_thrift"`  |


<a id="PyThriftInfo"></a>

## PyThriftInfo

<pre>
load("@rules_thrift//python:defs.bzl", "PyThriftInfo")

PyThriftInfo(*, <a href="#PyThriftInfo-generated_sources">generated_sources</a>, <a href="#PyThriftInfo-generated_stubs">generated_stubs</a>)
</pre>

The Python outputs generated for one thrift_library and its transitive deps.

Every field is required. The constructor checks the type of each field without flattening depsets.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="PyThriftInfo-generated_sources"></a>generated_sources | depset[File]: generated directories produced by the Python generator for this thrift_library and all its deps. |
| <a id="PyThriftInfo-generated_stubs"></a>generated_stubs | depset[File]: generated directories produced by pyi_generator for this thrift_library and all its deps; empty when the toolchain does not configure pyi_generator. |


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
| <a id="PyThriftToolchainInfo-pyi_generator"></a>pyi_generator | str: optional second --gen name for .pyi type stubs, for example mstch_pyi. When empty, generated_stubs is empty and the stub stager still scans generated_sources for any .pyi files emitted alongside .py. |
| <a id="PyThriftToolchainInfo-pyi_generator_options"></a>pyi_generator_options | list[str]: options for pyi_generator, before the library's own generator_options for that generator. |
| <a id="PyThriftToolchainInfo-init_file_policy"></a>init_file_policy | str: how generated __init__.py and __init__.pyi files are handled when staging (none, empty, or all). |
| <a id="PyThriftToolchainInfo-stager"></a>stager | FilesToRunProvider: the exec tool that filters, checks collisions, and stages generated trees. |
| <a id="PyThriftToolchainInfo-include_path_validator"></a>include_path_validator | FilesToRunProvider: the exec tool that checks that no include path names two .thrift files. |


<a id="make_py_thrift_library"></a>

## make_py_thrift_library

<pre>
load("@rules_thrift//python:defs.bzl", "make_py_thrift_library")

make_py_thrift_library(*, <a href="#make_py_thrift_library-py_library">py_library</a>, <a href="#make_py_thrift_library-stage_rule">stage_rule</a>, <a href="#make_py_thrift_library-runtime">runtime</a>, <a href="#make_py_thrift_library-pyi_srcs_attr">pyi_srcs_attr</a>, <a href="#make_py_thrift_library-type_deps_attr">type_deps_attr</a>)
</pre>

Returns a py_thrift_library macro bound to the caller's py_library rule.

Thrift compilation runs once per thrift_library via the aspect attached to stage_rule,
and the staged directory artifact(s) are handed to py_library via DefaultInfo without
referencing any Python ruleset provider or using OutputGroupInfo for .pyi stubs.

When type_deps_attr is set (default "pyi_deps"; also supports "type_deps" or any other
type-only dependency attribute name), .py runtime sources and .pyi type stubs are staged
into separate directories (_py_thrift/<name>/py and _py_thrift/<name>/pyi). The stub tree
is wrapped in a private py_library using pyi_srcs_attr and attached to the main py_library
via type_deps_attr so type checkers see the stub import root while runtime sys.path and
runfiles stay free of .pyi files.

When type_deps_attr is None, .py and .pyi files are staged together in one PEP 561 inline
tree passed to py_library(srcs = ...). This works with any minimal custom py_library that
accepts (name, srcs, imports, deps, data), at the cost of including .pyi files in runtime
runfiles.


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="make_py_thrift_library-py_library"></a>py_library |  the consumer's py_library rule or macro.   |  none |
| <a id="make_py_thrift_library-stage_rule"></a>stage_rule |  a staging rule from py_thrift_stage_rule (defaults to default_py_thrift_stage).   |  `<rule default_py_thrift_stage>` |
| <a id="make_py_thrift_library-runtime"></a>runtime |  list of Python runtime library targets passed to py_library(deps = ...).   |  `[]` |
| <a id="make_py_thrift_library-pyi_srcs_attr"></a>pyi_srcs_attr |  attribute name on the private stub py_library that receives the staged .pyi tree (for example "pyi_srcs" or "srcs"). Ignored when type_deps_attr is None.   |  `"pyi_srcs"` |
| <a id="make_py_thrift_library-type_deps_attr"></a>type_deps_attr |  attribute name on py_library for type-checking-only dependencies (for example "pyi_deps" or "type_deps"), or None for PEP 561 inline staging in srcs.   |  `"pyi_deps"` |

**RETURNS**

A py_thrift_library(name, deps, data = [], visibility = None, tags = [], **kwargs) macro.


<a id="py_thrift_aspect"></a>

## py_thrift_aspect

<pre>
load("@rules_thrift//python:defs.bzl", "py_thrift_aspect")

py_thrift_aspect(<a href="#py_thrift_aspect-name">name</a>, <a href="#py_thrift_aspect-thrift_toolchain_type">thrift_toolchain_type</a>, <a href="#py_thrift_aspect-py_thrift_toolchain_type">py_thrift_toolchain_type</a>)
</pre>

Returns an aspect that generates Python code with the given toolchain types.

Assign the result to a global in a .bzl file and pass it to make_py_thrift_library.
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


<a id="py_thrift_stage_rule"></a>

## py_thrift_stage_rule

<pre>
load("@rules_thrift//python:defs.bzl", "py_thrift_stage_rule")

py_thrift_stage_rule(<a href="#py_thrift_stage_rule-aspect">aspect</a>, <a href="#py_thrift_stage_rule-py_thrift_toolchain_type">py_thrift_toolchain_type</a>)
</pre>

Returns a staging rule that stages Python sources or stubs produced by aspect.

Assign the result to a global in a .bzl file and pass it as stage_rule to
make_py_thrift_library when using a custom py_thrift_aspect variant.


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="py_thrift_stage_rule-aspect"></a>aspect |  an aspect from py_thrift_aspect.   |  none |
| <a id="py_thrift_stage_rule-py_thrift_toolchain_type"></a>py_thrift_toolchain_type |  the py_thrift_toolchain_type passed to py_thrift_aspect, as a Label. The rule checks in analysis that each dep was visited by an aspect using the same toolchain type.   |  none |

**RETURNS**

A rule.


<a id="default_py_thrift_aspect"></a>

## default_py_thrift_aspect

<pre>
load("@rules_thrift//python:defs.bzl", "default_py_thrift_aspect")

default_py_thrift_aspect()
</pre>

Generates Python sources (and optional .pyi stubs) once per thrift_library reachable through deps, returning PyThriftInfo.

**ASPECT ATTRIBUTES**


| Name | Type |
| :------------- | :------------- |
| deps| String |


**ATTRIBUTES**




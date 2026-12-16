<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Public API for Java code generated from thrift.

<a id="java_thrift_library"></a>

## java_thrift_library

<pre>
load("@rules_thrift//java:defs.bzl", "java_thrift_library")

java_thrift_library(<a href="#java_thrift_library-name">name</a>, <a href="#java_thrift_library-deps">deps</a>)
</pre>

The Java code for thrift_library targets.

Code is generated and compiled once per thrift_library in the graph, so two targets of the same
rule that reach the same thrift_library share its classes. The classes of a library export those
of its deps, so code that uses a struct can use the types its fields name. The runtime of the
toolchain is not exported: code that uses its classes, such as TSerializer, depends on it itself.
No two libraries in the closure of a thrift_library, or of the deps of one java_thrift_library,
may generate the same Java file, which would put two classes with one name on the classpath: a
validation action checks it, and --norun_validations skips it.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="java_thrift_library-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="java_thrift_library-deps"></a>deps |  The thrift_library targets to generate Java for.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | required |  |


<a id="java_thrift_toolchain"></a>

## java_thrift_toolchain

<pre>
load("@rules_thrift//java:defs.bzl", "java_thrift_toolchain")

java_thrift_toolchain(<a href="#java_thrift_toolchain-name">name</a>, <a href="#java_thrift_toolchain-generator">generator</a>, <a href="#java_thrift_toolchain-generator_options">generator_options</a>, <a href="#java_thrift_toolchain-include_path_validator">include_path_validator</a>, <a href="#java_thrift_toolchain-javacopts">javacopts</a>,
                      <a href="#java_thrift_toolchain-runtime">runtime</a>)
</pre>

Declares Java code generation. Register it with a toolchain() of type @rules_thrift//java:toolchain_type.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="java_thrift_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="java_thrift_toolchain-generator"></a>generator |  The compiler's --gen name.   | String | optional |  `"java"`  |
| <a id="java_thrift_toolchain-generator_options"></a>generator_options |  Generator options for every library, for example generated_annotations=suppress.   | List of strings | optional |  `[]`  |
| <a id="java_thrift_toolchain-include_path_validator"></a>include_path_validator |  Checks that no include path names two .thrift files. The default builds from source with the C++ toolchain of the execution platform; set a prebuilt one where there is none. It runs as <tool> <output> <param file>, see the README.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `"@rules_thrift//cc/private:validate_include_paths"`  |
| <a id="java_thrift_toolchain-javacopts"></a>javacopts |  javac flags for the generated sources.   | List of strings | optional |  `[]`  |
| <a id="java_thrift_toolchain-runtime"></a>runtime |  The libraries the generated code uses, such as org.apache.thrift:libthrift. Each generated library compiles against them, but does not export them: code that uses their classes depends on them itself.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | required |  |


<a id="JavaThriftInfo"></a>

## JavaThriftInfo

<pre>
load("@rules_thrift//java:defs.bzl", "JavaThriftInfo")

JavaThriftInfo(*, <a href="#JavaThriftInfo-java_info">java_info</a>, <a href="#JavaThriftInfo-srcjars">srcjars</a>)
</pre>

The Java library generated for one thrift_library, compiled against the ones for its deps.

Every field is required. The constructor checks the type of each field, and fails naming it.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="JavaThriftInfo-java_info"></a>java_info | JavaInfo: the classes of this thrift_library, exporting those of its deps. |
| <a id="JavaThriftInfo-srcjars"></a>srcjars | depset[File]: the source jar generated for this thrift_library and for all its deps. |


<a id="JavaThriftToolchainInfo"></a>

## JavaThriftToolchainInfo

<pre>
load("@rules_thrift//java:defs.bzl", "JavaThriftToolchainInfo")

JavaThriftToolchainInfo(*, <a href="#JavaThriftToolchainInfo-generator">generator</a>, <a href="#JavaThriftToolchainInfo-generator_options">generator_options</a>, <a href="#JavaThriftToolchainInfo-runtime">runtime</a>, <a href="#JavaThriftToolchainInfo-javacopts">javacopts</a>, <a href="#JavaThriftToolchainInfo-include_path_validator">include_path_validator</a>)
</pre>

How to generate and compile Java from thrift.

Every field is required. The constructor checks the type of each field, and fails naming it.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="JavaThriftToolchainInfo-generator"></a>generator | str: the compiler's --gen name, for example java. |
| <a id="JavaThriftToolchainInfo-generator_options"></a>generator_options | list[str]: options for every library, before its own generator_options. |
| <a id="JavaThriftToolchainInfo-runtime"></a>runtime | JavaInfo: what the generated code compiles and runs against. It is a dep of every generated library, not an export. |
| <a id="JavaThriftToolchainInfo-javacopts"></a>javacopts | list[str]: javac flags for the generated sources. |
| <a id="JavaThriftToolchainInfo-include_path_validator"></a>include_path_validator | FilesToRunProvider: the exec tool that checks that no include path names two .thrift files. |


<a id="java_thrift_aspect"></a>

## java_thrift_aspect

<pre>
load("@rules_thrift//java:defs.bzl", "java_thrift_aspect")

java_thrift_aspect(<a href="#java_thrift_aspect-name">name</a>, <a href="#java_thrift_aspect-thrift_toolchain_type">thrift_toolchain_type</a>, <a href="#java_thrift_aspect-java_thrift_toolchain_type">java_thrift_toolchain_type</a>)
</pre>

Returns an aspect that generates Java with the toolchains of the given types.

Assign the result to a global in a .bzl file and pass it to java_thrift_library_rule.
Each aspect is a variant: it generates into _java_thrift_<name> in each package, so one build
can use several thrift compilers. Two aspects with the same name declare the same outputs,
and Bazel reports conflicting actions.


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="java_thrift_aspect-name"></a>name |  the name of the variant, matching [a-z0-9_]+. "java" is reserved for default_java_thrift_aspect.   |  none |
| <a id="java_thrift_aspect-thrift_toolchain_type"></a>thrift_toolchain_type |  the toolchain type of the thrift compiler.   |  `Label("@rules_thrift//thrift:toolchain_type")` |
| <a id="java_thrift_aspect-java_thrift_toolchain_type"></a>java_thrift_toolchain_type |  the toolchain type of the Java generator and runtime.   |  `Label("@rules_thrift//java:toolchain_type")` |

**RETURNS**

An aspect.


<a id="java_thrift_library_rule"></a>

## java_thrift_library_rule

<pre>
load("@rules_thrift//java:defs.bzl", "java_thrift_library_rule")

java_thrift_library_rule(<a href="#java_thrift_library_rule-aspect">aspect</a>, <a href="#java_thrift_library_rule-java_thrift_toolchain_type">java_thrift_toolchain_type</a>)
</pre>

Returns a java_thrift_library rule that generates Java through the given aspect.

**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="java_thrift_library_rule-aspect"></a>aspect |  an aspect from java_thrift_aspect.   |  none |
| <a id="java_thrift_library_rule-java_thrift_toolchain_type"></a>java_thrift_toolchain_type |  the java_thrift_toolchain_type passed to java_thrift_aspect, as a Label. The rule fails in analysis when a dep was generated with another type.   |  none |

**RETURNS**

A rule.


<a id="default_java_thrift_aspect"></a>

## default_java_thrift_aspect

<pre>
load("@rules_thrift//java:defs.bzl", "default_java_thrift_aspect")

default_java_thrift_aspect()
</pre>

Generates and compiles Java for each thrift_library reachable through deps, and returns JavaThriftInfo for it. A rule that attaches it to an attribute gets the same actions and outputs as java_thrift_library on the same libraries.

**ASPECT ATTRIBUTES**


| Name | Type |
| :------------- | :------------- |
| deps| String |


**ATTRIBUTES**




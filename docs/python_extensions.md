<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Bzlmod module extension that binds py_thrift_library to the consumer's py_library rule.

<a id="python"></a>

## python

<pre>
python = use_extension("@rules_thrift//python:extensions.bzl", "python")
python.bind(<a href="#python.bind-name">name</a>, <a href="#python.bind-py_library">py_library</a>, <a href="#python.bind-py_library_symbol">py_library_symbol</a>, <a href="#python.bind-pyi_srcs_attr">pyi_srcs_attr</a>, <a href="#python.bind-runtime">runtime</a>, <a href="#python.bind-type_deps_attr">type_deps_attr</a>)
</pre>

Binds py_thrift_library to the consumer's Python ruleset without adding a Python
ruleset dependency to rules_thrift.

Two modules binding the same repository name with identical configurations share it. Two modules
binding the same repository name with different configurations fail evaluation; give each binding
a distinct name to avoid shadowing across modules.


**TAG CLASSES**

<a id="python.bind"></a>

### bind

Generates a repository exporting py_thrift_library bound to the given py_library.

**Attributes**

| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="python.bind-name"></a>name |  Name of the generated repository (import with use_repo).   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | optional |  `"rules_thrift_python"`  |
| <a id="python.bind-py_library"></a>py_library |  Label of the .bzl file exporting the consumer's py_library rule.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="python.bind-py_library_symbol"></a>py_library_symbol |  Symbol name to load from py_library.   | String | optional |  `"py_library"`  |
| <a id="python.bind-pyi_srcs_attr"></a>pyi_srcs_attr |  Attribute name on the private stub py_library receiving staged .pyi files (for example pyi_srcs or srcs). Ignored when type_deps_attr is empty.   | String | optional |  `"pyi_srcs"`  |
| <a id="python.bind-runtime"></a>runtime |  Python runtime library targets passed to py_library(deps = ...).   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="python.bind-type_deps_attr"></a>type_deps_attr |  Attribute name on py_library for type-checking-only dependencies (for example pyi_deps or type_deps). Pass empty string for PEP 561 inline staging in srcs.   | String | optional |  `"pyi_deps"`  |



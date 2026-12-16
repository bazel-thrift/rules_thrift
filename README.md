# rules_thrift

Bazel rules for Thrift, in the shape of rules_proto: `thrift_library` describes the IDL graph,
and language rules generate code for it through an aspect.

```starlark
load("@rules_thrift//cc:defs.bzl", "cc_thrift_library")
load("@rules_thrift//thrift:defs.bzl", "thrift_library")

thrift_library(
    name = "common_thrift",
    srcs = ["common.thrift"],
)

thrift_library(
    name = "shapes_thrift",
    srcs = ["shapes.thrift"],
    generator_options = {"mstch_cpp2": ["types_cpp_splits=8"]},
    deps = [":common_thrift"],
)

cc_thrift_library(
    name = "shapes_cc_thrift",
    deps = [":shapes_thrift"],
)
```

Anything that depends on `:shapes_cc_thrift` can `#include "<package>/gen-cpp2/shapes_types.h"`.

## Installation

```starlark
bazel_dep(name = "rules_thrift", version = "<version>")
```

The versions and their notes are on the [releases](https://github.com/bazel-thrift/rules_thrift/releases)
page.

## Requirements

- Bazel 8.0.0 or later, with Bzlmod. The tests, `e2e/fbthrift` and `e2e/java` run on 8.0.0, 8.x and 9.x.
  On 8.0.0 the Stardoc diff tests, tagged `stardoc_diff`, are left out with `--config=floor`
  (`--test_tag_filters=-stardoc_diff` in `.bazelrc`): Stardoc there documents a `name` attribute
  on the aspect, so its output differs from the checked-in reference.
- `rules_cc` 0.2.17 or later: earlier versions do not load with Bazel 9.
- `rules_java` 8.6.1 or later, which Bazel 8.0.0 already resolves through `bazel_tools`; with
  Bazel 9 the module graph resolves 9.1.0 or later. `e2e/java` uses 8.6.1.
- `bazel_skylib` 1.7.1 or later, the version that `rules_cc` 0.2.17 asks for. In this
  repository the dev dependencies resolve it to 1.8, so the floor is checked by forcing 1.7.1
  with Bazel 8; with Bazel 9 the `rules_cc` graph itself needs 1.8.
- The Gazelle extension, a module of its own in `gazelle/`, needs Bazel 8.2.0 or later: its
  `rules_go` 0.66.0 does not load on 8.0 and 8.1.

## API

| File | Symbols | Reference |
|---|---|---|
| `@rules_thrift//thrift:defs.bzl` | `thrift_library`, `thrift_toolchain`, `ThriftInfo`, `ThriftToolchainInfo` | [docs/thrift.md](docs/thrift.md) |
| `@rules_thrift//cc:defs.bzl` | `cc_thrift_library`, `cc_thrift_hint`, `cc_thrift_toolchain`, `cc_thrift_aspect`, `cc_thrift_library_rule`, `default_cc_thrift_aspect`, `CcThriftInfo`, `CcThriftHintInfo`, `CcThriftToolchainInfo` | [docs/cc.md](docs/cc.md) |
| `@rules_thrift//java:defs.bzl` | `java_thrift_library`, `java_thrift_toolchain`, `java_thrift_aspect`, `java_thrift_library_rule`, `default_java_thrift_aspect`, `JavaThriftInfo`, `JavaThriftToolchainInfo` | [docs/java.md](docs/java.md) |

The references are generated from the docstrings with Stardoc: `bazel run //docs:update`
rewrites them, and `bazel test //docs:all` fails when they are out of date.

Gazelle can write these targets from `.thrift` files: see [gazelle/README.md](gazelle/README.md).

## Contracts

- `thrift_library` owns `.thrift` files. Its `deps` are the libraries its files `include`. The
  compiler only sees declared files, so an undeclared include fails code generation.
- `include` paths are relative to the library's include root. By default it is the repository
  root, as for `proto_library` imports, so a file includes `<package>/common.thrift`.
  `strip_include_prefix` names another root: `"."` for the package, a path relative to the
  package, or one that starts with `/` for a path from the repository root.
- Generated headers follow the `include` path: `<path under the include root>/gen-cpp2/<file>`.
  A `cc_thrift_hint` with `include_prefix`, in `aspect_hints` of the thrift target, puts them
  under that directory: `<include_prefix>/<path under the include root>/gen-cpp2/<file>`. It
  keeps the header paths of an existing C++ code base when the `include` paths are shorter, for
  example files included by their bare name. At most one hint of a target may set it. Only
  `include` statements without a directory reach these headers: for an `include` with a
  directory, thrift1 writes the C++ include from that directory alone, without `include_prefix`,
  so the build fails for a header that does not exist. Files under a hint include each other by
  bare name, and the files they include need the same hint and the same path under their include
  root.
  With an include root of their own, files of different packages can generate the same header
  path. A validation action fails when two libraries do in the closure of one library, or in
  the deps of one `cc_thrift_library`; `--norun_validations` skips it. A C++ target that depends
  on two `cc_thrift_library` targets is not checked, so give `.thrift` files unique paths under
  include roots that one consumer brings together.
- An `include` path must name one file across the include roots of a library and its deps:
  thrift uses the first `-I` that has it, with no error. The C++ aspect checks this in a
  validation action, which names both files and their libraries; `--norun_validations` skips it.
- `ThriftInfo` carries the transitive sources and include roots as depsets. No rule flattens
  them; they reach the compiler through `Args.add_all`.
- Code is generated once per `thrift_library`, from its own sources. Two language targets that
  reach the same library share its generated code and objects.
- The C++ aspect costs one aspect application, with its generation, compile and archive actions
  and one validation action, per `thrift_library` reachable through `deps` from a target that
  attaches it, such as a `cc_thrift_library`; a `thrift_library` that no such target reaches
  costs nothing. Of the validation actions, only those of the direct deps of a built target run. To list the
  ones that the `cc_thrift_library` targets of a tree reach, manual targets included:
  `bazel query "kind('^thrift_library ', deps(kind('^cc_thrift_library ', //...)))"`.
- Generated files are tree artifacts, so the rules never predict file names. Services,
  `types_cpp_splits` shards and compiler versions need no per-target bookkeeping.
- `generator_options` apply to the library they are set on, not to its deps.
- The C++ libraries that `cpp_include` statements need go in a `cc_thrift_hint`, put in
  `aspect_hints` of the thrift target. The aspect reads only hints that return
  `CcThriftHintInfo` and ignores any other target there; the libraries of several hints add
  up.
- Only the symbols that `thrift/defs.bzl`, `cc/defs.bzl` and `java/defs.bzl` export are API. Anything else that
  can be loaded from the other files is private and may change.

## Using the generated code from another rule

`cc/defs.bzl` exports `default_cc_thrift_aspect`. A rule that attaches it to an attribute gets
`CcThriftInfo` on each `thrift_library` there, with the same actions and outputs as
`cc_thrift_library`, so both can be built together.

## Producing ThriftInfo from another rule

A rule other than `thrift_library` can stand for thrift sources, for example one that generates
`.thrift` files. The C++ aspect reads only `ThriftInfo`, `aspect_hints` and an attribute called
`deps`, so such a rule must:

- declare `provides = [ThriftInfo]`, because aspects visit only targets that advertise it;
- put its thrift dependencies in a list attribute called `deps`. Targets there without
  `ThriftInfo`, such as a `filegroup`, are skipped.

Any depset order works for the fields of `ThriftInfo`.

## Variants

`cc_thrift_aspect(name = ..., thrift_toolchain_type = ..., cc_thrift_toolchain_type = ...)`
returns an aspect for another pair of toolchain types; `cc_thrift_library_rule(aspect,
cc_thrift_toolchain_type)` turns it into a rule. Pass it the same `cc_thrift_toolchain_type`, as
a `Label`: the rule runs the validator of that toolchain, and fails in analysis when a dep was
generated with another type. Each variant writes under `_cc_thrift_<name>` in each package, so a build can use several
thrift compilers. `name` must match `[a-z0-9_]+`, and `cc` belongs to the default aspect. Two
variants with the same name declare the same outputs, and Bazel reports conflicting actions.
Two variants cannot be applied on the same aspect path: a rule of your own that puts both on one
attribute fails with a provider returned twice. Use one `cc_thrift_library_rule` per variant.

## Java

`java_thrift_library` gives a `JavaInfo` for `thrift_library` targets, and
`java_thrift_toolchain` names the generator and the runtime:

```starlark
load("@rules_thrift//java:defs.bzl", "java_thrift_library", "java_thrift_toolchain")

java_thrift_toolchain(
    name = "apache_java_thrift",
    generator_options = ["generated_annotations=suppress"],
    runtime = ["@maven//:org_apache_thrift_libthrift"],
)

java_thrift_library(
    name = "shapes_java",
    deps = [":shapes_thrift"],
)
```

Register it with a `toolchain()` of type `@rules_thrift//java:toolchain_type`. The rules load
`JavaInfo` and `java_common` from `rules_java`, which every Bazel 8 or later module graph already
has through `bazel_tools`, so `rules_thrift` asks for no newer version than Bazel brings.

- An aspect generates each `.thrift` file into its own directory, packs the files of a
  `thrift_library` into one source jar and compiles it with `java_common.compile`, once per
  `thrift_library` however many targets reach it. Its jar exports the jars of its thrift deps. A
  library whose files generate no class, such as one with only typedefs, gets an empty jar.
- The runtime of the toolchain is a dep of every generated jar, not an export: code that uses its
  classes, such as `TSerializer`, depends on it itself.
- `java_thrift_aspect(name, ...)` and `java_thrift_library_rule(aspect)` make variants under
  `_java_thrift_<name>`; the default one is `java`. Unlike `cc_thrift_library_rule`, the rule takes
  no toolchain type: its only toolchain is the Java one, for the validation of its deps.
- One validation action, `ThriftJavaValidate`, runs per library. It fails when an include path
  names two `.thrift` files of the closure, and when two `thrift_library` targets generate the same
  Java file, as two `.thrift` files with the same `namespace java` and type name do. Without it the
  classpath would hold two classes with one name, and the first jar would win. Each action writes
  the Java files of the closure of its library, so it reads only the outputs of its direct deps.
  `java_thrift_library` also checks the union of its deps. `--norun_validations` skips it.
- The rules add no C++ tool to a Java build: the generated files go into the source jar with the
  `singlejar` of the Java toolchain, and the validator is a jar that runs on its Java runtime. So
  wherever `java_library` builds, `java_thrift_library` does too, given a thrift compiler. The
  default Java toolchain of `rules_java` still resolves a C++ toolchain in analysis, for its
  `proguard_allowlister`.

`e2e/java` builds the Apache Thrift compiler, uses `libthrift`, and runs `expect_failures.sh` for
the duplicate classes.

## Toolchains

| Type | Rule | Provides |
|---|---|---|
| `@rules_thrift//thrift:toolchain_type` | `thrift_toolchain` | The compiler, its flags, data and environment |
| `@rules_thrift//cc:toolchain_type` | `cc_thrift_toolchain` | Generator, its options, the runtime `CcInfo`, compile flags and the include path validator |
| `@rules_thrift//java:toolchain_type` | `java_thrift_toolchain` | Generator, its options, the runtime `JavaInfo` and javac flags |

The rules do not depend on a particular compiler. `e2e/fbthrift` registers the `thrift1`
compiler and `protocol` runtime of the `fbthrift` module:

```starlark
thrift_toolchain(
    name = "fbthrift",
    compiler = "@fbthrift//:thrift1",
)

cc_thrift_toolchain(
    name = "fbthrift_cc",
    runtime = ["@fbthrift//:protocol"],
)
```

`cc_thrift_toolchain` also takes `include_path_validator`, the tool of the include path check.
Its default, `@rules_thrift//cc/private:validate_include_paths`, is a small C++ program built
for the execution platform, so that platform needs a C++ toolchain. Where it has none, for
example with a prebuilt compiler and only a target C++ toolchain, set a prebuilt validator. It
runs as `<tool> <output> <param file>`. The param file has one entry per line: the include
roots (`.` for the repository root), then `--sources`, then a source path and its owner label
for every `.thrift` file of the closure, then `--headers`, then a generated header path without
its `_types.h`-style suffix and its owner label for every `.thrift` file. `cc_thrift_library`
sends no roots and no sources, only headers. The tool reports on stderr each include path that
names two files and each header path that two libraries generate, and exits non-zero, or writes
an empty `<output>` and exits 0. It exits non-zero on a file of another shape. The format is
fixed with 0.1.0; until then, use a validator built from the same version of rules_thrift.
`e2e/fbthrift/validator` defines a toolchain with another validator, and
`e2e/fbthrift/check_replaced_validator.sh` checks that a build runs it and does not build the
default one.

## Sandboxing and remote execution

`ThriftCcGen` and `ThriftCcValidateIncludePaths` declare all their inputs and read no absolute
path, so their action keys and outputs do not depend on where the workspace or the output base
are: two checkouts at different paths get the same keys and the same files. They are not
hermetic with respect to the host libraries, though. `thrift1` as `e2e/fbthrift` builds it and
the default validator are dynamically linked C++ programs that load the dynamic loader and the
C++ runtime of the execution machine, which are not inputs of the actions. A remote executor
needs the same libraries as the machine that built the tools.

Linux's hermetic sandbox mounts only declared inputs, so it needs those directories mounted. On
Debian 13 these flags are enough:

```
build --experimental_use_hermetic_linux_sandbox
build --sandbox_add_mount_pair=/usr/lib
build --sandbox_add_mount_pair=/lib
```

`--experimental_use_hermetic_linux_sandbox` applies to every action that runs in
`linux-sandbox`, including C++ compiles that use the compiler of the host. To put only these two
actions in it, run the rest in another sandbox:

```
build --spawn_strategy=processwrapper-sandbox
build --strategy=ThriftCcGen=linux-sandbox
build --strategy=ThriftCcValidateIncludePaths=linux-sandbox
```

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
- A C++ toolchain on the execution platform is required for Python rules as well as C++ rules when
  using the default `py_thrift_toolchain`, because its default `stager`
  (`@rules_thrift//python/private:stage_py_thrift`) and `include_path_validator`
  (`@rules_thrift//cc/private:validate_include_paths`) are compiled from C++ source (POSIX: Linux
  and macOS). Consumers without an exec C++ toolchain can override both attributes with prebuilt
  executables.

## API

| File | Symbols | Reference |
|---|---|---|
| `@rules_thrift//thrift:defs.bzl` | `thrift_library`, `thrift_toolchain`, `ThriftInfo`, `ThriftToolchainInfo` | [docs/thrift.md](docs/thrift.md) |
| `@rules_thrift//cc:defs.bzl` | `cc_thrift_library`, `cc_thrift_hint`, `cc_thrift_toolchain`, `cc_thrift_aspect`, `cc_thrift_library_rule`, `default_cc_thrift_aspect`, `CcThriftInfo`, `CcThriftHintInfo`, `CcThriftToolchainInfo` | [docs/cc.md](docs/cc.md) |
| `@rules_thrift//java:defs.bzl` | `java_thrift_library`, `java_thrift_toolchain`, `java_thrift_aspect`, `java_thrift_library_rule`, `default_java_thrift_aspect`, `JavaThriftInfo`, `JavaThriftToolchainInfo` | [docs/java.md](docs/java.md) |
| `@rules_thrift//python:defs.bzl` | `make_py_thrift_library`, `py_thrift_toolchain`, `py_thrift_aspect`, `py_thrift_sources_rule`, `py_thrift_closure_aspect`, `py_thrift_closure_test`, `default_py_thrift_aspect`, `default_py_thrift_sources`, `PyThriftInfo`, `PyThriftToolchainInfo` | [docs/python.md](docs/python.md) |
| `@rules_thrift//python:extensions.bzl` | `python` (Bzlmod binding extension) | [docs/python_extensions.md](docs/python_extensions.md) |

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
- Only the symbols that `thrift/defs.bzl`, `cc/defs.bzl`, `java/defs.bzl`, `python/defs.bzl`, and
  `python/extensions.bzl` export are API. Anything else that can be loaded from the other files
  is private and may change.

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
| `@rules_thrift//python:toolchain_type` | `py_thrift_toolchain` | Python generator and optional `.pyi` stub generator, options, `__init__.py` staging policy, stager and include path validator |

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

For Apache Thrift C++ using the BCR `thrift` module (`@thrift//:thrift`), `e2e/apache_thrift_cc`
registers the Apache Thrift compiler with `generator = "cpp"`, `generator_options = ["no_skeleton"]`,
`include_prefix_option = ""`, and `output_dir = "gen-cpp"`:

```starlark
cc_thrift_toolchain(
    name = "apache_cc",
    generator = "cpp",
    generator_options = ["no_skeleton"],
    include_prefix_option = "",
    output_dir = "gen-cpp",
    runtime = ["@thrift//:thrift"],
)
```

When `include_prefix_option` is empty, each generated output directory is also added to
`system_includes` so Apache Thrift's bare `#include "<dep>_types.h"` directives resolve across
transitive `thrift_library` dependencies, while consumer code still includes headers at
`<prefix>/<output_dir>/<file>` and `ThriftCcValidateIncludePaths` checks both qualified and bare
header basenames for collisions.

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
fixed as of 0.1.0. `e2e/fbthrift/validator` defines a toolchain with another validator, and
`e2e/fbthrift/check_replaced_validator.sh` checks that a build runs it and does not build the
default one.

## Python

Python support is provider-agnostic: `rules_thrift` does not depend on `rules_python` or
`rules_py`, never loads or instantiates `PyInfo` or `PyRuntimeInfo`, and never passes `.pyi`
stubs through `OutputGroupInfo`. Instead, `default_py_thrift_aspect` runs the Thrift compiler and
stages each `thrift_library` once into per-node `.py` and `.pyi` directory artifacts, and
`py_thrift_library` delegates `py_library` construction and transitive composition to the caller's
Python ruleset.

### Layer 1: pure Starlark (`make_py_thrift_library`)

Bind `py_thrift_library` to any `py_library` rule and its runtime dependency targets in a local
`.bzl` file:

```starlark
load("@rules_python//python:py_library.bzl", "py_library")
load("@rules_thrift//python:defs.bzl", "make_py_thrift_library")

py_thrift_library = make_py_thrift_library(
    py_library = py_library,
    runtime = ["@pypi//thrift"],
)
```

### Layer 2: Bzlmod extension (`@rules_thrift//python:extensions.bzl`)

Alternatively, bind once in `MODULE.bazel` and load `py_thrift_library` from
`@rules_thrift_python//:defs.bzl`. Two modules binding the same repository name with identical
configurations share it; conflicting configurations for the same name fail evaluation so a
dependency never silently receives another module's Python ruleset:

```starlark
# With rules_python 2.5.2 (default pyi_srcs_attr = "pyi_srcs", type_deps_attr = "pyi_deps"):
thrift_py = use_extension("@rules_thrift//python:extensions.bzl", "python")
thrift_py.bind(
    py_library = "@rules_python//python:py_library.bzl",
    runtime = ["@pypi//thrift"],
)
use_repo(thrift_py, "rules_thrift_python")
```

```starlark
# With rules_py 2.0.0-rc0 (uses pyi_deps, before pyi_srcs was added):
thrift_py = use_extension("@rules_thrift//python:extensions.bzl", "python")
thrift_py.bind(
    py_library = "@rules_py//py:defs.bzl",
    pyi_srcs_attr = "srcs",
    runtime = ["@pypi//thrift"],
)
use_repo(thrift_py, "rules_thrift_python")
```

Declare one `py_thrift_library` per `thrift_library` and mirror its dependencies through `deps`:

```starlark
load("@rules_thrift//thrift:defs.bzl", "thrift_library")
load("@rules_thrift_python//:defs.bzl", "py_thrift_library")

thrift_library(
    name = "common",
    srcs = ["common.thrift"],
)

py_thrift_library(
    name = "common_py",
    thrift = ":common",
)

thrift_library(
    name = "alpha",
    srcs = ["alpha.thrift"],
    deps = [":common"],
)

py_thrift_library(
    name = "alpha_py",
    thrift = ":alpha",
    deps = [":common_py"],
)
```

### Type stubs (`.pyi`), attribute names, and custom `py_library` rules

Because Python rulesets disagree on type-only attribute names, `make_py_thrift_library` and
`python.bind` take `pyi_srcs_attr` and `type_deps_attr`:

| Ruleset | `pyi_srcs_attr` | `type_deps_attr` | Behavior |
|---|---|---|---|
| `rules_python` (`>= 1.1`, e.g. `2.5.2`) | `"pyi_srcs"` (default) | `"pyi_deps"` (default) | Separate per-node `.py` and `.pyi` trees; `.pyi` stays out of runtime `sys.path` and runfiles. |
| `rules_py` `2.0.0-rc0` | `"srcs"` | `"pyi_deps"` | Separate per-node trees; `_<name>_pyi_lib` feeds `PyInfo.transitive_pyi_files` and `PyInfo.pyi_imports` without touching runtime. |
| `rules_py` (post-`2.0.0-rc0` with `type_deps` and `pyi_srcs`) | `"pyi_srcs"` | `"type_deps"` | Separate per-node trees attached through `type_deps`. |
| Custom minimal `py_library(name, srcs, imports, deps, data)` | ignored | `None` (`""` in `python.bind`) | PEP 561 inline mode: `.py` and `.pyi` are staged side-by-side in one per-node tree passed to `srcs`. |

The inline mode (`type_deps_attr = None`) works with any custom `py_library` that has no
type-only dependency attribute, but is not the default because `.pyi` stubs then enter runtime
runfiles alongside `.py` modules.

### Staging model, namespaces, and trade-offs

- **Fused per-`thrift_library` compile and stage (1 action, 1 set of blobs):** Inside
  `py_thrift_aspect`, `stager` invokes the Thrift compiler into a temporary directory inside the
  sandbox and writes the staged per-node tree and sorted module `.manifest` directly, deleting the
  raw temporary output before exiting. When `pyi_generator` is empty (single-pass compilers such
  as Apache Thrift), a single `ThriftPyGen` action writes both the `.py` and `.pyi` staged trees
  and manifests in one pass (an empty `.pyi` directory costs zero file blobs in CAS). When
  `pyi_generator` is set, `ThriftPyiGen` runs lazily only when stubs are requested. Inline mode
  (`type_deps_attr = None`) uses a lazy `ThriftPyInlineGen` action. In a same-repository
  `py_thrift_library`, the bridge forwards that staged tree directly with zero copy actions and
  sets `imports` to the aspect's output directory (same package or relative `../...`). The
  consumer's `py_library` composes transitive trees and stubs through `deps`, so staged output
  scales linearly (`O(N * B)`) instead of quadratically (`O(N^2 * B)`), and in a diamond graph
  `common` is compiled once, stored once, and placed on `sys.path` once.
- **External-repository fallback and aliases:** Because `rules_py` forbids `imports` that climb
  above the repository root, if a `py_thrift_library` wraps a `thrift_library` from another
  repository directly (instead of depending on a `py_thrift_library` defined in that repository),
  the bridge copies only that node's staged tree into `_py_thrift/<name>/<mode>`
  (`ThriftPyCopyDirect`). Passing an `alias` as `thrift` fails in analysis pointing to the
  resolved `thrift_library` label so `imports` never silently drift.
- **PEP 420 namespaces and `init_file_policy`:** `py_thrift_toolchain.init_file_policy` controls
  how generated `__init__.py` and `__init__.pyi` files are staged (the same rule applies to both
  runtime sources and type stubs):
  - `"all"` (default): drops every generated `__init__.py` and `__init__.pyi` file so a library
    with `namespace py acme` and another with `namespace py acme.alpha` in separate per-node trees
    compose across `sys.path` and type-checker search paths via PEP 420 out of the box, at the
    cost of omitting generated `__all__` lists.
  - `"empty"`: choose when leaf packages need their generated non-empty `__init__.py` /
    `__init__.pyi` (for example `from pkg import *` via Apache Thrift's `__all__`) and no parent
    namespace defines its own types alongside child subpackages. Only 0-byte `__init__.py` and
    `__init__.pyi` stubs are dropped; a parent package (`namespace py acme`) with a non-empty
    `__init__.py` will shadow child subpackages (`namespace py acme.alpha`) in separate trees.
  - `"none"`: choose when every generated `__init__.py` and `__init__.pyi` must be kept verbatim
    (for example single-tree or legacy packages relying on generated init modules). If two
    `thrift_library` targets in a closure emit the same `__init__.py` or `__init__.pyi` path, or
    one shadows another under the same package prefix, validation fails.
  Non-Python artifacts such as Apache Thrift's `*-remote` scripts are always excluded.
- **Linear closure validation (`ThriftPyValidate`) and package shadowing:** Each
  `py_thrift_library` writes a compact `.closure` summary from its own direct `.manifest` and the
  `.closure` files of its direct `deps` (an internal `srcs`/`deps` aspect stops at each
  `py_thrift_library` boundary, without referencing `PyInfo`). Each `ThriftPyValidate` action
  (`_validation`, skippable with `--norun_validations`) therefore takes only direct input files
  (`O(N + E)` validation input files across the graph; each `.closure` summary carries the
  transitive module list) and fails the build if:
  - any direct `thrift_library` dep of `thrift` is not covered by a `py_thrift_library` in `deps`
    (transitively sound by induction);
  - any two distinct `thrift_library` targets in the closure generate the same Python module path
    (including `__init__.py` / `__init__.pyi` under `"none"`);
  - one owner generates `X.py` or `X/__init__.py` (or the `.pyi` equivalent) while another owner
    generates any module under `X/` (cross-owner package shadowing).
- **Opt-in aggregated closure checks (`py_thrift_closure_aspect` and `py_thrift_closure_test`):**
  Default `ThriftPyValidate` checks the closure of each `py_thrift_library` and not unrelated
  `py_thrift_library` targets joined only at a downstream `py_test` or `py_binary`. To validate
  those aggregated closures as well (catching both exact collisions and cross-owner package
  shadowing), run the opt-in aspect on any target:

  ```sh
  bazel build --aspects=@rules_thrift//python:defs.bzl%py_thrift_closure_aspect --output_groups=+_validation //path/to:target
  ```

  or declare an explicit `py_thrift_closure_test(name = "...", deps = [...])` target. Both run
  the stager of the toolchain registered for `@rules_thrift//python:toolchain_type`, or the
  default stager when only `py_thrift_aspect` variants with their own toolchain types are
  registered.
- **Analysis and validation notes for large monorepos:**
  - The internal dependency aspect used by `py_thrift_library` and `py_thrift_closure_aspect`
    traverses `srcs` and `deps` of Python targets (including third-party packages and filegroups)
    until it hits a `py_thrift_library` boundary.
  - When both `cc_thrift_aspect` and `py_thrift_aspect` visit the same `thrift_library`,
    `ThriftPyValidateIncludePaths` runs alongside `ThriftCcValidateIncludePaths` so Python-only
    builds still check ambiguous include paths without depending on C++ actions.
- **Apache Thrift 0.22.0 and `.pyi` stubs:** Apache Thrift's `--gen py:enum,type_hints` emits
  inline PEP 484 annotations inside `.py` files and emits no `.pyi` files. When `pyi_generator`
  is empty on `py_thrift_toolchain`, the single `ThriftPyGen` pass emits the `.py` tree and an
  empty `.pyi` directory (materialized on runtime builds with zero file blobs); compilers with a
  separate stub generator (such as `fbthrift`'s `mstch_pyi`) set `pyi_generator` on
  `py_thrift_toolchain`, keeping `ThriftPyiGen` lazy so runtime builds never invoke it.
- **Bytecode precompilation:** Generated outputs are directory (tree) artifacts. In
  `rules_python`, directory `srcs` skip `.pyc` precompilation and rely on `DefaultInfo.runfiles`
  (populated by `rules_thrift`'s bridge rule).
- **Platform scope of default stager:** `@rules_thrift//python/private:stage_py_thrift` is a
  small POSIX C++11 binary (Linux and macOS, matching CI). Windows is outside v1 scope; the
  `stager` attribute on `py_thrift_toolchain` can be overridden with a prebuilt tool.
- **End-to-end workspaces:** `e2e/py_rules_python` (`rules_python` 2.5.2, which uses `flag_alias`
  in `MODULE.bazel`, requiring Bazel 8.4+) and `e2e/py_rules_py` (`rules_py` 2.0.0-rc0, Bazel
  8.6.0+) run the same `.thrift` schemas and `py_test` suite against Apache Thrift 0.22.0 on
  Bazel 8.6.0, 8.x, and 9.x, verify via `bazel mod graph` that `rules_thrift` pulls neither
  Python ruleset into the other workspace, verify via `aquery` that the 3-node diamond runs
  exactly 3 `ThriftPyGen`, 0 separate `ThriftPyStage`, and 0 `ThriftPyCopyDirect` actions, and
  exercise both `py_thrift_closure_aspect` and `py_thrift_closure_test` on collisions and
  cross-owner package shadowing. `e2e/py_variant_only` registers only a variant's toolchain
  types and runs both checks there. `rules_thrift` itself (including `//python/...` and
  `//tests/python/...`) passes on Bazel 8.0.0 (`--config=floor`).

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

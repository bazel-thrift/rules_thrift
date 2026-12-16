# Changelog

## Unreleased

### Breaking

- Requires Bazel 8.0.0 or later (`bazel_compatibility`), `rules_cc` 0.2.17 or later, the first version that loads with Bazel 9, and `bazel_skylib` 1.7.1 or later.
- `thrift_library` no longer has `cc_deps`. Put the C++ libraries in a `cc_thrift_hint` named in `aspect_hints`; Gazelle moves them there.
- `CcThriftInfo` and `CcThriftToolchainInfo` are defined in `cc/providers.bzl`, which changes their identity; load them from `cc/defs.bzl`. `cc/defs.bzl` also exports `default_cc_thrift_aspect`, so another rule can attach it and share the outputs of `cc_thrift_library`.
- `cc_thrift_aspect` takes a required `name`, and each aspect writes under `_cc_thrift_<name>`, `_cc_thrift_<name>/<target>/<file>/gen/...`; the default aspect uses `cc`. The C++ compile and link name is `_cc_thrift_<name>/<target>` instead of `<target>__cc_thrift`. A `cc_library` named `<target>__cc_thrift` and two variants whose toolchain types share a name no longer collide.
- `thrift_library` defaults `strip_include_prefix` to `/`, the repository root: `include` statements of libraries that used the default now start with the package path. Use `strip_include_prefix = "."` to keep the package as the include root. Gazelle writes `"."` where it used to leave the attribute out.
- `cc_thrift_library` generates each `.thrift` file into one directory, `_cc_thrift/<target>/<file>/gen/<prefix>/<output_dir>`, by running the compiler directly instead of a bash script. The `srcs` and `hdrs` directories are gone, and `CcThriftInfo.generated_sources` holds one directory per file.
- With an include root other than the repository root, `cc_thrift_library` generates the headers of a file at its include root as `gen-cpp2/<file>.h`, without the package, so that includes without a directory across packages resolve. It fails when two libraries in its deps generate the same header paths.
- Two libraries that generate the same header paths fail the build in a validation action instead of in analysis, so `--norun_validations` skips the check. The C++ aspect runs it on the closure of each library, so other rules that attach `default_cc_thrift_aspect` get it too, and `cc_thrift_library` runs it on the union of its deps.
- `cc_thrift_library_rule` takes the `cc_thrift_toolchain_type` of its aspect as a second, required argument, and fails in analysis when a dep was generated with another type.

### Added

- `java_thrift_library`, `java_thrift_library_rule`, `java_thrift_aspect`, `default_java_thrift_aspect`, `java_thrift_toolchain`, `JavaThriftInfo` and `JavaThriftToolchainInfo` in `@rules_thrift//java:defs.bzl`. An aspect generates Java once per `thrift_library`, packs it into a source jar and compiles it with `java_common.compile`; the jar of a library exports those of its deps, and the runtime of the toolchain is a dep, not an export. A validation action fails when an include path names two `.thrift` files (`ThriftJavaValidateIncludePaths`). `rules_thrift` depends on `rules_java` 8.6.1 or later, the version that Bazel 8.0.0 already brings. `e2e/java` builds the Apache Thrift 0.22.0 compiler and round-trips structs through the compact and binary protocols of `libthrift`.
- `bzl_library` targets `@rules_thrift//thrift:defs`, `@rules_thrift//cc:defs` and `@rules_thrift//java:defs`, for the Stardoc of macros and rules that load the API.
- An API reference generated with Stardoc, `docs/thrift.md`, `docs/cc.md` and `docs/java.md`, and a README for the Gazelle extension with its directives and the rules it owns.
- The C++ aspect fails the build when an `include` path names files under two include roots of a library's closure, through a validation action (`ThriftCcValidateIncludePaths`) that names both files and their libraries. `--norun_validations` skips it. The check runs `include_path_validator` of `cc_thrift_toolchain`, a C++ tool built for the execution platform by default, which can be replaced by a prebuilt one.
- Gazelle writes the C++ libraries of `thrift_cpp_include` into a `<library>_cc_hint` `cc_thrift_hint` named in `aspect_hints`, instead of `cc_deps`, and moves existing `cc_deps` there. It adds or removes only its own `<library>_cc_hint` in `aspect_hints`, keeps the other entries, and leaves a value that is not a list, such as a `select`, as it is, logging the hint to add by hand. It finds and removes its rules also under the kinds that `# gazelle:map_kind` maps them to, but never removes a rule whose kind more than one kind maps to, since it may belong to another language. A `cc_thrift_hint` named `*_cc_hint` that Gazelle no longer needs is removed.
- `cc_thrift_hint` and `CcThriftHintInfo`: the C++ libraries for generated code go in `aspect_hints` of the thrift target. The libraries of several hints add up.
- `cc_thrift_hint.include_prefix` and `CcThriftHintInfo.include_prefix`: a directory that the generated header paths start with, `<include_prefix>/<path under the include root>/<output_dir>/<file>`, to keep the header paths of an existing C++ code base, such as the package for files at their include root. At most one hint of a target may set it, and `deps` is optional when it is set. The `CcThriftHintInfo` constructor fails on a path that is not normalized and relative. Only `include` statements without a directory reach the prefixed headers.
- Gazelle writes one `cc_thrift_hint` named `cc_thrift_include_prefix` per package with `# gazelle:thrift_cc_include_prefix <path>`, where `{package}` stands for the package path, and names it in `aspect_hints` of every library there. An empty value turns it off for the package and its subpackages.
- The C++ aspect works on any rule that provides `ThriftInfo` and names its thrift dependencies in a list attribute called `deps`; other targets in `deps` are skipped, and a wrong contract fails naming the target.
- `ThriftInfo` and `CcThriftInfo` check the type of every field when they are built, and fail naming the field. Every field is required.

### Fixed

- `cc_thrift_library` and `CcThriftInfo.archives` give one archive per `thrift_library`, the non-PIC one when the toolchain builds both, instead of both. Building a `cc_thrift_library` directly no longer compiles each generated source twice, once with PIC and once without; binaries still link the one they need from `CcInfo`.
- `cc_thrift_library` builds `thrift_library` targets of the root package: their generated code now includes the headers of other root-package libraries as `./gen-cpp2/<file>.h` instead of `<file>.h`.

# Changelog

## Unreleased

### C++ rules and aspect (`@rules_thrift//cc:defs.bzl`)

- When `cc_thrift_toolchain.include_prefix_option` is empty (as with Apache Thrift's `cpp` generator), `cc_thrift_library` now adds each generated output directory to `system_includes` so flat `#include "<dep>_types.h"` directives resolve across transitive `thrift_library` packages, and `ThriftCcValidateIncludePaths` detects bare header basename collisions across packages. Toolchains with a non-empty `include_prefix_option` (such as `fbthrift`) are unchanged.

### Java rules and aspect (`@rules_thrift//java:defs.bzl`)

- `java_thrift_library`, `java_thrift_library_rule`, `java_thrift_aspect`, `default_java_thrift_aspect`, `java_thrift_toolchain`, `JavaThriftInfo` and `JavaThriftToolchainInfo`, generating and compiling Java per `thrift_library` via `rules_java` (8.6.1+) with no C++ tool added to the build (`e2e/java` tests Apache Thrift 0.22.0 with `libthrift`).
- `ThriftJavaValidate` checks that a closure has no ambiguous include paths and no two libraries generating the same Java class, reading only direct dep outputs (skippable with `--norun_validations`).

### Python rules and aspect (`@rules_thrift//python:defs.bzl`)

- `py_thrift_aspect`, `default_py_thrift_aspect`, `py_thrift_sources_rule`, `make_py_thrift_library`, `py_thrift_toolchain`, `PyThriftInfo` and `PyThriftToolchainInfo`, generating Python sources per `thrift_library` without depending on a specific Python ruleset (tested with `rules_python` and `aspect_rules_py`).
- `py_thrift_closure_test` and `py_thrift_closure_aspect` check that a closure has no two libraries generating the same module, with or without the default `@rules_thrift//python:toolchain_type` registered.

## 0.1.0

Initial release of `rules_thrift` for Bazel 8.0.0+ (Bzlmod), requiring `rules_cc` 0.2.17+ and `bazel_skylib` 1.7.1+.

### Thrift IDL rules (`@rules_thrift//thrift:defs.bzl`)

- `thrift_library`, `thrift_toolchain`, `ThriftInfo`, and `ThriftToolchainInfo`, with `@rules_thrift//thrift:toolchain_type` decoupled from any specific Thrift compiler.
- `strip_include_prefix` defaults to `/` (repository root) and supports package-relative (`"."`) or repository-relative roots; `generator_options` apply per library.
- Strict field validation on `ThriftInfo` and support for custom rules that provide `ThriftInfo` with a list `deps` attribute.

### C++ rules and aspect (`@rules_thrift//cc:defs.bzl`)

- `cc_thrift_library`, `cc_thrift_toolchain`, `default_cc_thrift_aspect`, `CcThriftInfo`, and `CcThriftToolchainInfo`, generating C++ sources into tree artifacts and producing one archive per `thrift_library`.
- `cc_thrift_aspect` and `cc_thrift_library_rule` for multiple compiler/toolchain variants isolated under `_cc_thrift_<name>`.
- `cc_thrift_hint` and `CcThriftHintInfo` via `aspect_hints` to attach C++ libraries for `cpp_include` statements and configure generated header prefixes (`include_prefix`).

### Include and header path validation

- `ThriftCcValidateIncludePaths` validation action checking for ambiguous `include` paths across include roots and colliding generated header paths across a library closure or `cc_thrift_library` deps (skippable with `--norun_validations`).
- Replaceable `include_path_validator` tool on `cc_thrift_toolchain`, with a fixed parameter-file format as of `0.1.0`.

### Documentation and tooling

- Stardoc API references (`docs/thrift.md` and `docs/cc.md`) and `bzl_library` targets `@rules_thrift//thrift:defs` and `@rules_thrift//cc:defs`.
- `gazelle_rules_thrift` extension (`gazelle/`, requiring Bazel 8.2.0+) generating `thrift_library`, `cc_thrift_hint`, and `cc_thrift_library` targets. It is not published as a separate BCR module in `0.1.0`; consume it from the release archive via `archive_override` (see `gazelle/README.md` and the release notes).

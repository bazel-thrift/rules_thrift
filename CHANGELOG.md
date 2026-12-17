# Changelog

## Unreleased

### Java rules (`@rules_thrift//java:defs.bzl`)

- `java_thrift_library`, `java_thrift_library_rule`, `java_thrift_aspect`, `default_java_thrift_aspect`, `java_thrift_toolchain`, `JavaThriftInfo` and `JavaThriftToolchainInfo`. An aspect generates Java once per `thrift_library`, packs it into a source jar and compiles it with `java_common.compile`; the jar of a library exports those of its deps, and the runtime of the toolchain is a dep, not an export.
- One validation action per library, `ThriftJavaValidate`, fails when an include path names two `.thrift` files and when two libraries generate the same Java file; it reads only the outputs of the direct deps. `--norun_validations` skips it.
- The Java rules add no C++ tool: they pack with the `singlejar` of the Java toolchain and run the validator on its Java runtime.
- `rules_thrift` depends on `rules_java` 8.6.1 or later, the version that Bazel 8.0.0 already brings.
- `bzl_library` target `@rules_thrift//java:defs` and Stardoc API reference `docs/java.md`.
- `e2e/java` builds the Apache Thrift 0.22.0 compiler and round-trips structs through the compact and binary protocols of `libthrift`.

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

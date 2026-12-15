# Changelog

## Unreleased

### Breaking

- `thrift_library` defaults `strip_include_prefix` to `/`, the repository root: `include` statements of libraries that used the default now start with the package path. Use `strip_include_prefix = "."` to keep the package as the include root. Gazelle writes `"."` where it used to leave the attribute out.
- `cc_thrift_library` generates each `.thrift` file into one directory, `_cc_thrift/<target>/<file>/gen/<prefix>/<output_dir>`, by running the compiler directly instead of a bash script. The `srcs` and `hdrs` directories are gone, and `CcThriftInfo.generated_sources` holds one directory per file.
- With an include root other than the repository root, `cc_thrift_library` generates the headers of a file at its include root as `gen-cpp2/<file>.h`, without the package, so that includes without a directory across packages resolve. It fails when two libraries in its deps generate the same header paths.

### Fixed

- `cc_thrift_library` builds `thrift_library` targets of the root package: their generated code now includes the headers of other root-package libraries as `./gen-cpp2/<file>.h` instead of `<file>.h`.

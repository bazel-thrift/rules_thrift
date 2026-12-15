# Changelog

## Unreleased

### Breaking

- `cc_thrift_library` generates each `.thrift` file into one directory, `_cc_thrift/<target>/<file>/gen/<prefix>/<output_dir>`, by running the compiler directly instead of a bash script. The `srcs` and `hdrs` directories are gone, and `CcThriftInfo.generated_sources` holds one directory per file.

### Fixed

- `cc_thrift_library` builds `thrift_library` targets of the root package: their generated code now includes the headers of other root-package libraries as `./gen-cpp2/<file>.h` instead of `<file>.h`.

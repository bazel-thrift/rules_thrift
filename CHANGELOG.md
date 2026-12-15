# Changelog

## Unreleased

### Breaking

- `cc_thrift_library` generates each `.thrift` file into one directory, `_cc_thrift/<target>/<file>/gen/<prefix>/<output_dir>`, by running the compiler directly instead of a bash script. The `srcs` and `hdrs` directories are gone, and `CcThriftInfo.generated_sources` holds one directory per file.

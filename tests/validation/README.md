# Validator timings

The include path validator must stay under 3 s for a closure of 4,000 `.thrift` files and 40 s for
20,000, headers included. Measured on the exec binary that Bazel builds, with a param file of
`--sources` and `--headers` pairs over 50 include roots, best and worst of three runs, process
start included:

| Platform | Bazel | 4,000 files | 20,000 files |
|---|---|---|---|
| macOS arm64 | 9.x | 0.04 to 0.05 s | 0.06 s |
| Linux arm64, Debian 13, gcc 14.2 | 9.x | 0.01 to 0.03 s | 0.03 to 0.08 s |

`validate_include_paths_test.sh` runs the 20,000 file case on every test run.

#!/bin/sh
set -u
bazel_command=${BAZEL:-bazel}

expect_failure() {
  target=$1
  shift
  if output=$($bazel_command build --build_metadata=FERRIS_PROBE=expect_failures "$target" 2>&1); then
    printf '%s built, but two of its .thrift files share an include path or a header path\n' "$target"
    exit 1
  fi
  for expected in "$@"; do
    case $output in
      *"$expected"*) ;;
      *)
        printf '%s\n%s failed without naming %s\n' "$output" "$target" "$expected"
        exit 1
        ;;
    esac
  done
  if ! output=$($bazel_command build --norun_validations "$target" 2>&1); then
    printf '%s\n%s fails even with --norun_validations\n' "$output" "$target"
    exit 1
  fi
}

expect_failure //amb:user_cc \
  "sub/shared.thrift" "amb/left/sub/shared.thrift" "amb/right/sub/shared.thrift" "//amb:left_thrift" "//amb:right_thrift" \
  "both generate the C++ headers sub/gen-cpp/shared_*.h"
expect_failure //amb:left_and_right_cc \
  "//amb:left_thrift and @@//amb:right_thrift both generate the C++ headers sub/gen-cpp/shared_*.h"
expect_failure //amb:dup_basename_cc \
  "//amb:pkg_a_dup_thrift and @@//amb:pkg_b_dup_thrift both generate the C++ headers dup_*.h"
expect_failure //amb:external_user_cc \
  "include path idl/ext_clash.thrift" "idl/ext_clash.thrift of @@//idl:ext_clash_thrift" "/idl/ext_clash.thrift of @@ext_idl+//idl:ext_clash_thrift"
printf 'ok: the ambiguous include and header paths fail the build and build with --norun_validations\n'

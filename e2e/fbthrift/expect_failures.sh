#!/bin/sh
set -u
bazel_command=${BAZEL:-bazel}

expect_failure() {
  target=$1
  shift
  if output=$($bazel_command build "$target" 2>&1); then
    printf '%s built, but two of its .thrift files share an include path\n' "$target"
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

expect_failure //amb:user_archives \
  "sub/shared.thrift" "amb/left/sub/shared.thrift" "amb/right/sub/shared.thrift" "//amb:left_thrift" "//amb:right_thrift"
expect_failure //amb:external_user_archives \
  "include path idl/ext_clash.thrift" "idl/ext_clash.thrift of @@//idl:ext_clash_thrift" "/idl/ext_clash.thrift of @@ext_idl+//idl:ext_clash_thrift"
printf 'ok: the ambiguous include paths fail the build and build with --norun_validations\n'

#!/bin/sh
set -u
bazel_command=${BAZEL:-bazel}

expect_failure() {
  target=$1
  shift
  if output=$($bazel_command build --build_metadata=FERRIS_PROBE=expect_failures "$target" 2>&1); then
    printf '%s built, but two of its thrift libraries generate the same Java class\n' "$target"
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

expect_failure //dup:a_and_b_java \
  "@@//dup:a_thrift and @@//dup:b_thrift both generate e2e/dup/Same.java"
expect_failure //dup:b_over_a_java \
  "@@//dup:a_thrift and @@//dup:b_over_a_thrift both generate e2e/dup/Same.java"
printf 'ok: two thrift libraries that generate the same Java class fail the build and build with --norun_validations\n'

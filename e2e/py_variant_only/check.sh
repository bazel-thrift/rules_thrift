#!/usr/bin/env sh
set -eu
bazel_command=${BAZEL:-bazel}

$bazel_command test //...

expect_collision() {
  if output="$("$@" 2>&1)"; then
    echo "ERROR: expected a module collision from: $*" >&2
    exit 1
  fi
  if ! printf "%s\n" "$output" | grep -q "both generate synth/greeting/ttypes.py"; then
    echo "ERROR: expected a synth/greeting/ttypes.py collision from: $*" >&2
    printf "%s\n" "$output" >&2
    exit 1
  fi
}

expect_collision $bazel_command build --build_metadata=FERRIS_PROBE=expect_failures //:collision_closure_test
expect_collision $bazel_command build \
  --build_metadata=FERRIS_PROBE=expect_failures \
  --aspects=@rules_thrift//python:defs.bzl%py_thrift_closure_aspect \
  --output_groups=+_validation \
  //:collision_consumer

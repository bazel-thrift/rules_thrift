#!/bin/sh
set -u
bazel_command=${BAZEL:-bazel}
target=//amb:user_archives

if output=$($bazel_command build "$target" 2>&1); then
  printf '%s built, but amb/left/sub/shared.thrift and amb/right/sub/shared.thrift share the include path sub/shared.thrift\n' "$target"
  exit 1
fi
for expected in "sub/shared.thrift" "amb/left/sub/shared.thrift" "amb/right/sub/shared.thrift" "//amb:left_thrift" "//amb:right_thrift"; do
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
printf 'ok: %s fails on the ambiguous include path and builds with --norun_validations\n' "$target"

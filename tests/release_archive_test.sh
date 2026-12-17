#!/usr/bin/env sh
set -eu

bazel_command=${BAZEL:-bazel}
tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/rules_thrift_release_archive.XXXXXX")
consumer="$tmpdir/consumer"

cleanup() {
  if [ -d "$consumer" ]; then
    (cd "$consumer" && $bazel_command shutdown >/dev/null 2>&1) || true
  fi
  rm -rf "$tmpdir"
}
trap cleanup EXIT INT TERM

mkdir -p "$tmpdir/extracted" "$consumer"
if [ -f .bazelversion ]; then
  cp .bazelversion "$consumer/.bazelversion"
fi

git archive --format=tar --prefix=rules_thrift-0.0.0/ HEAD \
  | tar -xf - -C "$tmpdir/extracted"

cat <<'EOF' > "$consumer/MODULE.bazel"
module(name = "release_archive_consumer")

bazel_dep(name = "rules_thrift", version = "0.0.0")
local_path_override(
    module_name = "rules_thrift",
    path = "../extracted/rules_thrift-0.0.0",
)
EOF

: > "$consumer/BUILD.bazel"

cd "$consumer"
$bazel_command query @rules_thrift//... >/dev/null
$bazel_command build \
  --java_runtime_version=remotejdk_17 \
  @rules_thrift//... \
  @rules_thrift//thrift:all \
  @rules_thrift//cc:all \
  @rules_thrift//python:all \
  @rules_thrift//python/private:all \
  @rules_thrift//java:all \
  @rules_thrift//java/private:all

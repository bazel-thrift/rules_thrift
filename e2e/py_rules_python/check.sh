#!/usr/bin/env sh
set -eu
bazel_command=${BAZEL:-bazel}

$bazel_command test //...

$bazel_command build --remote_download_outputs=toplevel //:_stub_demo_py_pyi //:_stub_demo_empty_init_py_pyi //:_alpha_py_pyi
grep -q "class Greeting:" bazel-bin/schemas/_py_thrift_synth/greeting/pyi/synth/greeting/ttypes.pyi
test ! -e bazel-bin/schemas/_py_thrift_synth/greeting/pyi/synth/__init__.pyi
test ! -e bazel-bin/schemas/_py_thrift_synth/greeting/pyi/synth/greeting/__init__.pyi
grep -q "class Greeting:" bazel-bin/schemas/_py_thrift_synth_empty_init/greeting/pyi/synth/greeting/ttypes.pyi
test ! -e bazel-bin/schemas/_py_thrift_synth_empty_init/greeting/pyi/synth/__init__.pyi
test -f bazel-bin/schemas/_py_thrift_synth_empty_init/greeting/pyi/synth/greeting/__init__.pyi
test -d bazel-bin/schemas/_py_thrift_py/alpha/pyi
test -z "$(ls -A bazel-bin/schemas/_py_thrift_py/alpha/pyi)"

GRAPH="$($bazel_command mod graph)"
if printf "%s\n" "$GRAPH" | grep -Eq '(^|[[:space:]])(aspect_)?rules_py@'; then
  echo "ERROR: rules_py appeared in e2e/py_rules_python module graph" >&2
  printf "%s\n" "$GRAPH" >&2
  exit 1
fi

GEN_COUNT="$($bazel_command aquery 'mnemonic("ThriftPyGen", deps(//:diamond_test))' | grep -c 'AspectDescriptors:.*default_py_thrift_aspect')"
if [ "$GEN_COUNT" -ne 3 ]; then
  echo "ERROR: expected exactly 3 default_py_thrift_aspect ThriftPyGen actions in diamond graph, got $GEN_COUNT" >&2
  exit 1
fi

STAGE_COUNT="$($bazel_command aquery 'mnemonic("ThriftPyStage", deps(//:diamond_test))' | grep -c '^action ' || true)"
if [ "$STAGE_COUNT" -ne 0 ]; then
  echo "ERROR: expected 0 separate ThriftPyStage actions (compile and stage are fused), got $STAGE_COUNT" >&2
  exit 1
fi

COPY_COUNT="$($bazel_command aquery 'mnemonic("ThriftPyCopyDirect", deps(//:diamond_test))' | grep -c '^action ' || true)"
if [ "$COPY_COUNT" -ne 0 ]; then
  echo "ERROR: expected 0 ThriftPyCopyDirect actions for same-repo diamond graph, got $COPY_COUNT" >&2
  exit 1
fi

EXT_COPY_COUNT="$($bazel_command aquery 'mnemonic("ThriftPyCopyDirect", deps(//:external_repo_fallback_test))' | grep -c '^action ')"
if [ "$EXT_COPY_COUNT" -ne 1 ]; then
  echo "ERROR: expected 1 ThriftPyCopyDirect action for external-repo fallback, got $EXT_COPY_COUNT" >&2
  exit 1
fi

$bazel_command build --aspects=@rules_thrift//python:defs.bzl%py_thrift_closure_aspect --output_groups=+_validation //:diamond_test //:parent_child_default_all_init_test

TMPERR="$(mktemp)"
trap 'rm -f "$TMPERR"' EXIT
probe=--build_metadata=FERRIS_PROBE=expect_failures
if $bazel_command build "$probe" //:cross_tree_collision_validated 2>"$TMPERR"; then
  echo "ERROR: expected cross_tree_collision_validated to fail" >&2
  exit 1
fi
grep -q "both generate acme/dup/" "$TMPERR"

if $bazel_command build "$probe" //:missing_dep_py 2>"$TMPERR"; then
  echo "ERROR: expected missing_dep_py to fail" >&2
  exit 1
fi
grep -q "^//:missing_dep_py requires a py_thrift_library covering //schemas:common in deps\.$" "$TMPERR"

if $bazel_command build "$probe" --aspects=@rules_thrift//python:defs.bzl%py_thrift_closure_aspect --output_groups=+_validation //:cross_tree_collision_test 2>"$TMPERR"; then
  echo "ERROR: expected py_thrift_closure_aspect to catch cross_tree_collision_test" >&2
  exit 1
fi
grep -q "both generate acme/dup/" "$TMPERR"

if $bazel_command build "$probe" --aspects=@rules_thrift//python:defs.bzl%py_thrift_closure_aspect --output_groups=+_validation //:parent_shadows_child_empty_init_test 2>"$TMPERR"; then
  echo "ERROR: expected py_thrift_closure_aspect to catch parent_shadows_child_empty_init_test" >&2
  exit 1
fi
grep -q "shadows .*under acme/" "$TMPERR"

if $bazel_command test "$probe" //:collision_closure_test 2>"$TMPERR"; then
  echo "ERROR: expected collision_closure_test to fail" >&2
  exit 1
fi
grep -q "both generate acme/dup/" "$TMPERR"

if $bazel_command test "$probe" //:shadow_closure_test 2>"$TMPERR"; then
  echo "ERROR: expected shadow_closure_test to fail" >&2
  exit 1
fi
grep -q "shadows .*under acme/" "$TMPERR"

if $bazel_command test "$probe" //:gen_src_helper_closure_test 2>"$TMPERR"; then
  echo "ERROR: expected gen_src_helper_closure_test to fail" >&2
  exit 1
fi
grep -q "both generate acme/dup/" "$TMPERR"

if $bazel_command build "$probe" --aspects=@rules_thrift//python:defs.bzl%py_thrift_closure_aspect --output_groups=+_validation //:helper_with_gen_src 2>"$TMPERR"; then
  echo "ERROR: expected py_thrift_closure_aspect to catch helper_with_gen_src" >&2
  exit 1
fi
grep -q "both generate acme/dup/" "$TMPERR"

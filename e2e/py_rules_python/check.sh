#!/usr/bin/env sh
set -eu

bazel test //...

bazel build //:_stub_demo_py_pyi //:_stub_demo_all_init_py_pyi //:_alpha_py_pyi
grep -q "class Greeting:" bazel-bin/_py_thrift/stub_demo_py/pyi/synth/greeting/ttypes.pyi
test ! -e bazel-bin/_py_thrift/stub_demo_py/pyi/synth/__init__.pyi
test -f bazel-bin/_py_thrift/stub_demo_py/pyi/synth/greeting/__init__.pyi
grep -q "class Greeting:" bazel-bin/_py_thrift/stub_demo_all_init_py/pyi/synth/greeting/ttypes.pyi
test ! -e bazel-bin/_py_thrift/stub_demo_all_init_py/pyi/synth/__init__.pyi
test ! -e bazel-bin/_py_thrift/stub_demo_all_init_py/pyi/synth/greeting/__init__.pyi
test -d bazel-bin/_py_thrift/alpha_py/pyi
test -z "$(ls -A bazel-bin/_py_thrift/alpha_py/pyi)"

GRAPH="$(bazel mod graph)"
if printf "%s\n" "$GRAPH" | grep -Eq '(^|[[:space:]])(aspect_)?rules_py@'; then
  echo "ERROR: rules_py appeared in e2e/py_rules_python module graph" >&2
  printf "%s\n" "$GRAPH" >&2
  exit 1
fi

GEN_COUNT="$(bazel aquery 'mnemonic("ThriftPyGen", deps(//:diamond_test))' | grep -c 'AspectDescriptors:.*default_py_thrift_aspect')"
if [ "$GEN_COUNT" -ne 3 ]; then
  echo "ERROR: expected exactly 3 default_py_thrift_aspect ThriftPyGen actions in diamond graph, got $GEN_COUNT" >&2
  exit 1
fi

TMPERR="$(mktemp)"
trap 'rm -f "$TMPERR"' EXIT
if bazel build //:intra_tree_collision 2>"$TMPERR"; then
  echo "ERROR: expected intra_tree_collision to fail" >&2
  exit 1
fi
grep -q "both generate acme/dup/" "$TMPERR"

#!/usr/bin/env sh
set -eu

STAGER="$1"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

mkdir -p "$TMPDIR/tree_a/acme/a" "$TMPDIR/tree_b/acme/b" "$TMPDIR/tree_dup/acme/a"

: > "$TMPDIR/tree_a/acme/__init__.py"
printf "__all__ = ['ttypes']\n" > "$TMPDIR/tree_a/acme/a/__init__.py"
printf "class A: pass\n" > "$TMPDIR/tree_a/acme/a/ttypes.py"
printf "class A: ...\n" > "$TMPDIR/tree_a/acme/a/ttypes.pyi"
printf "#!/usr/bin/env python\n" > "$TMPDIR/tree_a/acme/a/Svc-remote"
printf "" > "$TMPDIR/tree_a/acme/a/py.typed"

: > "$TMPDIR/tree_b/acme/__init__.py"
printf "__all__ = ['ttypes']\n" > "$TMPDIR/tree_b/acme/b/__init__.py"
printf "class B: pass\n" > "$TMPDIR/tree_b/acme/b/ttypes.py"

printf "%s\n//pkg:a\n%s\n//pkg:b\n" "$TMPDIR/tree_a" "$TMPDIR/tree_b" > "$TMPDIR/params.txt"

"$STAGER" py empty "$TMPDIR/out_py" "$TMPDIR/params.txt"
test ! -e "$TMPDIR/out_py/acme/__init__.py"
test -f "$TMPDIR/out_py/acme/a/__init__.py"
test -f "$TMPDIR/out_py/acme/a/ttypes.py"
test -f "$TMPDIR/out_py/acme/a/py.typed"
test -f "$TMPDIR/out_py/acme/b/ttypes.py"
test ! -e "$TMPDIR/out_py/acme/a/ttypes.pyi"
test ! -e "$TMPDIR/out_py/acme/a/Svc-remote"

printf "%s\n//pkg:a\n" "$TMPDIR/tree_a" > "$TMPDIR/params_single.txt"
"$STAGER" py none "$TMPDIR/out_py_none" "$TMPDIR/params_single.txt"
test -f "$TMPDIR/out_py_none/acme/__init__.py"
test -f "$TMPDIR/out_py_none/acme/a/__init__.py"

"$STAGER" py all "$TMPDIR/out_py_all" "$TMPDIR/params.txt"
test ! -e "$TMPDIR/out_py_all/acme/__init__.py"
test ! -e "$TMPDIR/out_py_all/acme/a/__init__.py"
test ! -e "$TMPDIR/out_py_all/acme/b/__init__.py"
test -f "$TMPDIR/out_py_all/acme/a/ttypes.py"
test -f "$TMPDIR/out_py_all/acme/b/ttypes.py"

"$STAGER" pyi empty "$TMPDIR/out_pyi" "$TMPDIR/params.txt"
test -f "$TMPDIR/out_pyi/acme/a/ttypes.pyi"
test -f "$TMPDIR/out_pyi/acme/a/py.typed"
test ! -e "$TMPDIR/out_pyi/acme/a/ttypes.py"
test ! -e "$TMPDIR/out_pyi/acme/a/Svc-remote"

printf "%s\n//pkg:b\n" "$TMPDIR/tree_b" > "$TMPDIR/params_b.txt"
"$STAGER" pyi empty "$TMPDIR/out_pyi_empty" "$TMPDIR/params_b.txt"
test -d "$TMPDIR/out_pyi_empty"
test -z "$(ls -A "$TMPDIR/out_pyi_empty")"

"$STAGER" inline empty "$TMPDIR/out_inline" "$TMPDIR/params.txt"
test ! -e "$TMPDIR/out_inline/acme/__init__.py"
test -f "$TMPDIR/out_inline/acme/a/ttypes.py"
test -f "$TMPDIR/out_inline/acme/a/ttypes.pyi"
test -f "$TMPDIR/out_inline/acme/b/ttypes.py"
test ! -e "$TMPDIR/out_inline/acme/a/Svc-remote"

printf "class Conflict: pass\n" > "$TMPDIR/tree_dup/acme/a/ttypes.py"
printf "%s\n//pkg:a\n%s\n//pkg:dup\n" "$TMPDIR/tree_a" "$TMPDIR/tree_dup" > "$TMPDIR/params_clash.txt"
if "$STAGER" py empty "$TMPDIR/out_clash" "$TMPDIR/params_clash.txt" 2>"$TMPDIR/clash.err"; then
  echo "expected collision to fail" >&2
  exit 1
fi
grep -q "//pkg:a and //pkg:dup both generate acme/a/ttypes.py" "$TMPDIR/clash.err"

printf "%s\n//pkg:a\n%s\n//pkg:a\n" "$TMPDIR/tree_a" "$TMPDIR/tree_dup" > "$TMPDIR/params_same_owner_clash.txt"
if "$STAGER" py empty "$TMPDIR/out_same_clash" "$TMPDIR/params_same_owner_clash.txt" 2>"$TMPDIR/same_clash.err"; then
  echo "expected same-owner content conflict to fail" >&2
  exit 1
fi
grep -q "generates conflicting versions of acme/a/ttypes.py" "$TMPDIR/same_clash.err"

#!/usr/bin/env sh
set -eu

STAGER="$1"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

mkdir -p "$TMPDIR/tree_a/acme/a" "$TMPDIR/tree_b/acme/b" "$TMPDIR/tree_dup/acme/a"

: > "$TMPDIR/tree_a/acme/__init__.py"
: > "$TMPDIR/tree_a/acme/__init__.pyi"
printf "__all__ = ['ttypes']\n" > "$TMPDIR/tree_a/acme/a/__init__.py"
printf "from . import ttypes as ttypes\n" > "$TMPDIR/tree_a/acme/a/__init__.pyi"
printf "class A: pass\n" > "$TMPDIR/tree_a/acme/a/ttypes.py"
printf "class A: ...\n" > "$TMPDIR/tree_a/acme/a/ttypes.pyi"
printf "#!/usr/bin/env python\n" > "$TMPDIR/tree_a/acme/a/Svc-remote"
printf "" > "$TMPDIR/tree_a/acme/a/py.typed"

: > "$TMPDIR/tree_b/acme/__init__.py"
: > "$TMPDIR/tree_b/acme/__init__.pyi"
printf "__all__ = ['ttypes']\n" > "$TMPDIR/tree_b/acme/b/__init__.py"
printf "class B: pass\n" > "$TMPDIR/tree_b/acme/b/ttypes.py"

printf "%s\n//pkg:a\n%s\n//pkg:b\n" "$TMPDIR/tree_a" "$TMPDIR/tree_b" > "$TMPDIR/params.txt"
printf "%s\n//pkg:a\n" "$TMPDIR/tree_a" > "$TMPDIR/params_a.txt"
printf "%s\n//pkg:b\n" "$TMPDIR/tree_b" > "$TMPDIR/params_b.txt"

"$STAGER" stage py empty "$TMPDIR/out_py" "$TMPDIR/out_py.manifest" "$TMPDIR/params.txt"
test ! -e "$TMPDIR/out_py/acme/__init__.py"
test -f "$TMPDIR/out_py/acme/a/__init__.py"
test -f "$TMPDIR/out_py/acme/a/ttypes.py"
test -f "$TMPDIR/out_py/acme/a/py.typed"
test -f "$TMPDIR/out_py/acme/b/ttypes.py"
test ! -e "$TMPDIR/out_py/acme/a/ttypes.pyi"
test ! -e "$TMPDIR/out_py/acme/a/Svc-remote"
grep -q "^acme/a/ttypes.py$" "$TMPDIR/out_py.manifest"
if grep -q "py.typed" "$TMPDIR/out_py.manifest"; then
  echo "expected py.typed to be omitted from module manifest" >&2
  exit 1
fi

"$STAGER" stage py none "$TMPDIR/out_py_none_a" "$TMPDIR/none_a.manifest" "$TMPDIR/params_a.txt"
"$STAGER" stage py none "$TMPDIR/out_py_none_b" "$TMPDIR/none_b.manifest" "$TMPDIR/params_b.txt"
test -f "$TMPDIR/out_py_none_a/acme/__init__.py"
test -f "$TMPDIR/out_py_none_a/acme/a/__init__.py"
grep -q "^acme/__init__.py$" "$TMPDIR/none_a.manifest"

if "$STAGER" stage py none "$TMPDIR/out_py_none_clash" "$TMPDIR/none_clash.manifest" "$TMPDIR/params.txt" 2>"$TMPDIR/none_clash.err"; then
  echo "expected duplicate __init__.py under none policy to fail" >&2
  exit 1
fi
grep -q "//pkg:a and //pkg:b both generate acme/__init__.py" "$TMPDIR/none_clash.err"

"$STAGER" stage py all "$TMPDIR/out_py_all_a" "$TMPDIR/all_a.manifest" "$TMPDIR/params_a.txt"
"$STAGER" stage py all "$TMPDIR/out_py_all_b" "$TMPDIR/all_b.manifest" "$TMPDIR/params_b.txt"
test ! -e "$TMPDIR/out_py_all_a/acme/__init__.py"
test ! -e "$TMPDIR/out_py_all_a/acme/a/__init__.py"
test ! -e "$TMPDIR/out_py_all_b/acme/b/__init__.py"
test -f "$TMPDIR/out_py_all_a/acme/a/ttypes.py"
test -f "$TMPDIR/out_py_all_b/acme/b/ttypes.py"

"$STAGER" stage pyi empty "$TMPDIR/out_pyi_empty_pol" "$TMPDIR/pyi_empty.manifest" "$TMPDIR/params.txt"
test ! -e "$TMPDIR/out_pyi_empty_pol/acme/__init__.pyi"
test -f "$TMPDIR/out_pyi_empty_pol/acme/a/__init__.pyi"
test -f "$TMPDIR/out_pyi_empty_pol/acme/a/ttypes.pyi"
test -f "$TMPDIR/out_pyi_empty_pol/acme/a/py.typed"
test ! -e "$TMPDIR/out_pyi_empty_pol/acme/a/ttypes.py"
test ! -e "$TMPDIR/out_pyi_empty_pol/acme/a/Svc-remote"

"$STAGER" stage pyi none "$TMPDIR/out_pyi_none" "$TMPDIR/pyi_none.manifest" "$TMPDIR/params_a.txt"
test -f "$TMPDIR/out_pyi_none/acme/__init__.pyi"
test -f "$TMPDIR/out_pyi_none/acme/a/__init__.pyi"
test -f "$TMPDIR/out_pyi_none/acme/a/ttypes.pyi"

"$STAGER" stage pyi all "$TMPDIR/out_pyi_all" "$TMPDIR/pyi_all.manifest" "$TMPDIR/params.txt"
test ! -e "$TMPDIR/out_pyi_all/acme/__init__.pyi"
test ! -e "$TMPDIR/out_pyi_all/acme/a/__init__.pyi"
test -f "$TMPDIR/out_pyi_all/acme/a/ttypes.pyi"

"$STAGER" stage pyi empty "$TMPDIR/out_pyi_empty" "$TMPDIR/pyi_empty_b.manifest" "$TMPDIR/params_b.txt"
test -d "$TMPDIR/out_pyi_empty"
test -z "$(ls -A "$TMPDIR/out_pyi_empty")"
test ! -s "$TMPDIR/pyi_empty_b.manifest"

"$STAGER" stage inline empty "$TMPDIR/out_inline_empty" "$TMPDIR/inline_empty.manifest" "$TMPDIR/params.txt"
test ! -e "$TMPDIR/out_inline_empty/acme/__init__.py"
test ! -e "$TMPDIR/out_inline_empty/acme/__init__.pyi"
test -f "$TMPDIR/out_inline_empty/acme/a/__init__.py"
test -f "$TMPDIR/out_inline_empty/acme/a/__init__.pyi"
test -f "$TMPDIR/out_inline_empty/acme/a/ttypes.py"
test -f "$TMPDIR/out_inline_empty/acme/a/ttypes.pyi"
test -f "$TMPDIR/out_inline_empty/acme/b/ttypes.py"
test ! -e "$TMPDIR/out_inline_empty/acme/a/Svc-remote"

"$STAGER" stage inline all "$TMPDIR/out_inline_all" "$TMPDIR/inline_all.manifest" "$TMPDIR/params.txt"
test ! -e "$TMPDIR/out_inline_all/acme/__init__.py"
test ! -e "$TMPDIR/out_inline_all/acme/__init__.pyi"
test ! -e "$TMPDIR/out_inline_all/acme/a/__init__.py"
test ! -e "$TMPDIR/out_inline_all/acme/a/__init__.pyi"
test -f "$TMPDIR/out_inline_all/acme/a/ttypes.py"
test -f "$TMPDIR/out_inline_all/acme/a/ttypes.pyi"

"$STAGER" copy "$TMPDIR/out_py_all_a" "$TMPDIR/copied_a"
test -f "$TMPDIR/copied_a/acme/a/ttypes.py"
test -f "$TMPDIR/copied_a/acme/a/py.typed"

printf "class Conflict: pass\n" > "$TMPDIR/tree_dup/acme/a/ttypes.py"
printf "%s\n//pkg:dup\n" "$TMPDIR/tree_dup" > "$TMPDIR/params_dup.txt"
"$STAGER" stage py all "$TMPDIR/out_dup" "$TMPDIR/dup.manifest" "$TMPDIR/params_dup.txt"

printf "%s\n//pkg:a\n%s\n//pkg:dup\n" "$TMPDIR/tree_a" "$TMPDIR/tree_dup" > "$TMPDIR/params_clash.txt"
if "$STAGER" stage py all "$TMPDIR/out_clash" "$TMPDIR/clash.manifest" "$TMPDIR/params_clash.txt" 2>"$TMPDIR/clash.err"; then
  echo "expected collision to fail" >&2
  exit 1
fi
grep -q "//pkg:a and //pkg:dup both generate acme/a/ttypes.py" "$TMPDIR/clash.err"

printf "%s\n//pkg:a\n%s\n//pkg:a\n" "$TMPDIR/tree_a" "$TMPDIR/tree_dup" > "$TMPDIR/params_same_owner_clash.txt"
if "$STAGER" stage py all "$TMPDIR/out_same_clash" "$TMPDIR/same_clash.manifest" "$TMPDIR/params_same_owner_clash.txt" 2>"$TMPDIR/same_clash.err"; then
  echo "expected same-owner content conflict to fail" >&2
  exit 1
fi
grep -q "generates conflicting versions of acme/a/ttypes.py" "$TMPDIR/same_clash.err"

cat > "$TMPDIR/validate_ok.txt" <<EOF
--subject
//pkg:app_py
--required
//pkg:a
//pkg:b
--provided
//pkg:a
//pkg:b
--manifests
$TMPDIR/all_a.manifest
//pkg:a
$TMPDIR/all_a.manifest
//pkg:a
$TMPDIR/all_b.manifest
//pkg:b
EOF
"$STAGER" validate "$TMPDIR/ok.marker" "$TMPDIR/validate_ok.txt"
test -f "$TMPDIR/ok.marker"

cat > "$TMPDIR/validate_missing.txt" <<EOF
--subject
//pkg:app_py
--required
//pkg:a
//pkg:b
--provided
//pkg:a
--manifests
$TMPDIR/all_a.manifest
//pkg:a
EOF
if "$STAGER" validate "$TMPDIR/missing.marker" "$TMPDIR/validate_missing.txt" 2>"$TMPDIR/missing.err"; then
  echo "expected missing dep validation to fail" >&2
  exit 1
fi
grep -q "//pkg:app_py requires a py_thrift_library covering //pkg:b in deps" "$TMPDIR/missing.err"

cat > "$TMPDIR/validate_collision.txt" <<EOF
--subject
//pkg:app_py
--required
//pkg:a
//pkg:dup
--provided
//pkg:a
//pkg:dup
--manifests
$TMPDIR/all_a.manifest
//pkg:a
$TMPDIR/dup.manifest
//pkg:dup
EOF
if "$STAGER" validate "$TMPDIR/collision.marker" "$TMPDIR/validate_collision.txt" 2>"$TMPDIR/val_collision.err"; then
  echo "expected cross-tree manifest collision to fail" >&2
  exit 1
fi
grep -q "//pkg:a and //pkg:dup both generate acme/a/ttypes.py" "$TMPDIR/val_collision.err"

cat > "$TMPDIR/validate_none_init_collision.txt" <<EOF
--subject
//pkg:app_py
--required
//pkg:a
//pkg:b
--provided
//pkg:a
//pkg:b
--manifests
$TMPDIR/none_a.manifest
//pkg:a
$TMPDIR/none_b.manifest
//pkg:b
EOF
if "$STAGER" validate "$TMPDIR/none_init.marker" "$TMPDIR/validate_none_init_collision.txt" 2>"$TMPDIR/val_none_init.err"; then
  echo "expected cross-tree __init__.py collision under none policy to fail" >&2
  exit 1
fi
grep -q "//pkg:a and //pkg:b both generate acme/__init__.py" "$TMPDIR/val_none_init.err"

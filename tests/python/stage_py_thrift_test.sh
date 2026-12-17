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

printf "acme.py\n" > "$TMPDIR/mod_acme.manifest"
printf "acme/foo.py\n" > "$TMPDIR/sub_acme_foo.manifest"
cat > "$TMPDIR/validate_shadow_module.txt" <<EOF
--subject
//pkg:app_py
--required
//pkg:mod
//pkg:sub
--provided
//pkg:mod
//pkg:sub
--manifests
$TMPDIR/mod_acme.manifest
//pkg:mod
$TMPDIR/sub_acme_foo.manifest
//pkg:sub
EOF
if "$STAGER" validate "$TMPDIR/shadow_mod.marker" "$TMPDIR/validate_shadow_module.txt" 2>"$TMPDIR/shadow_mod.err"; then
  echo "expected acme.py shadowing acme/foo.py across owners to fail" >&2
  exit 1
fi
grep -q "//pkg:mod" "$TMPDIR/shadow_mod.err"
grep -q "acme.py" "$TMPDIR/shadow_mod.err"
grep -q "//pkg:sub" "$TMPDIR/shadow_mod.err"
grep -q "acme/foo.py" "$TMPDIR/shadow_mod.err"

printf "acme/__init__.py\nacme/ttypes.py\n" > "$TMPDIR/parent_init.manifest"
printf "acme/beta/x.py\n" > "$TMPDIR/child_beta.manifest"
cat > "$TMPDIR/validate_shadow_init.txt" <<EOF
--subject
//pkg:app_py
--required
//pkg:parent
//pkg:child
--provided
//pkg:parent
//pkg:child
--manifests
$TMPDIR/parent_init.manifest
//pkg:parent
$TMPDIR/child_beta.manifest
//pkg:child
EOF
if "$STAGER" validate "$TMPDIR/shadow_init.marker" "$TMPDIR/validate_shadow_init.txt" 2>"$TMPDIR/shadow_init.err"; then
  echo "expected acme/__init__.py shadowing acme/beta/x.py across owners to fail" >&2
  exit 1
fi
grep -q "//pkg:parent" "$TMPDIR/shadow_init.err"
grep -q "acme/__init__.py" "$TMPDIR/shadow_init.err"
grep -q "//pkg:child" "$TMPDIR/shadow_init.err"
grep -q "acme/beta/x.py" "$TMPDIR/shadow_init.err"

printf "acme/__init__.pyi\n" > "$TMPDIR/parent_init_pyi.manifest"
printf "acme/beta/x.pyi\n" > "$TMPDIR/child_beta_pyi.manifest"
cat > "$TMPDIR/validate_shadow_pyi.txt" <<EOF
--subject
//pkg:app_py
--required
//pkg:parent
//pkg:child
--provided
//pkg:parent
//pkg:child
--manifests
$TMPDIR/parent_init_pyi.manifest
//pkg:parent
$TMPDIR/child_beta_pyi.manifest
//pkg:child
EOF
if "$STAGER" validate "$TMPDIR/shadow_pyi.marker" "$TMPDIR/validate_shadow_pyi.txt" 2>"$TMPDIR/shadow_pyi.err"; then
  echo "expected acme/__init__.pyi shadowing acme/beta/x.pyi across owners to fail" >&2
  exit 1
fi
grep -q "acme/__init__.pyi" "$TMPDIR/shadow_pyi.err"

cat > "$TMPDIR/validate_same_owner_init.txt" <<EOF
--subject
//pkg:app_py
--required
//pkg:parent
--provided
//pkg:parent
--manifests
$TMPDIR/parent_init.manifest
//pkg:parent
EOF
"$STAGER" validate "$TMPDIR/same_owner_init.marker" "$TMPDIR/validate_same_owner_init.txt"
test -f "$TMPDIR/same_owner_init.marker"
grep -q "^node //pkg:parent$" "$TMPDIR/same_owner_init.marker"
grep -q "^mod acme/ttypes.py	//pkg:parent$" "$TMPDIR/same_owner_init.marker"

cat > "$TMPDIR/validate_chain_step1.txt" <<EOF
--subject
//pkg:a_py
--provided
//pkg:a
--manifests
$TMPDIR/all_a.manifest
//pkg:a
EOF
"$STAGER" validate "$TMPDIR/a.closure" "$TMPDIR/validate_chain_step1.txt"

cat > "$TMPDIR/validate_chain_step2.txt" <<EOF
--subject
//pkg:b_py
--required
//pkg:a
--provided
//pkg:b
--manifests
$TMPDIR/all_b.manifest
//pkg:b
--closures
$TMPDIR/a.closure
EOF
"$STAGER" validate "$TMPDIR/b.closure" "$TMPDIR/validate_chain_step2.txt"
grep -q "^node //pkg:a$" "$TMPDIR/b.closure"
grep -q "^node //pkg:b$" "$TMPDIR/b.closure"
grep -q "^mod acme/a/ttypes.py	//pkg:a$" "$TMPDIR/b.closure"
grep -q "^mod acme/b/ttypes.py	//pkg:b$" "$TMPDIR/b.closure"

cat > "$TMPDIR/validate_closure_collision.txt" <<EOF
--subject
//pkg:dup_py
--provided
//pkg:dup
--manifests
$TMPDIR/dup.manifest
//pkg:dup
--closures
$TMPDIR/b.closure
EOF
if "$STAGER" validate "$TMPDIR/dup.closure" "$TMPDIR/validate_closure_collision.txt" 2>"$TMPDIR/closure_col.err"; then
  echo "expected transitive collision through closure file to fail" >&2
  exit 1
fi
grep -q "//pkg:a and //pkg:dup both generate acme/a/ttypes.py" "$TMPDIR/closure_col.err"

cat > "$TMPDIR/fake_compiler.sh" <<'EOF'
#!/usr/bin/env sh
set -eu
GEN=""
OUT=""
SRC=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --gen) GEN="$2"; shift 2 ;;
    -out) OUT="$2"; shift 2 ;;
    -I) shift 2 ;;
    --*) shift ;;
    *) SRC="$1"; shift ;;
  esac
done
mkdir -p "$OUT/acme/cs"
: > "$OUT/acme/__init__.py"
printf "__all__ = ['ttypes']\n" > "$OUT/acme/cs/__init__.py"
case "$GEN" in
  pyi*)
    printf "SRC: str\n" > "$OUT/acme/cs/ttypes.pyi"
    ;;
  py*)
    printf "SRC = '%s'\n" "$(basename "$SRC")" > "$OUT/acme/cs/ttypes.py"
    printf "#!/usr/bin/env python\n" > "$OUT/acme/cs/Svc-remote"
    ;;
esac
EOF
chmod 755 "$TMPDIR/fake_compiler.sh"
: > "$TMPDIR/demo.thrift"

cat > "$TMPDIR/compile_single.txt" <<EOF
--compiler
$TMPDIR/fake_compiler.sh
--owner
//pkg:cs
--init-policy
all
--py-gen
py:enum
--py-out
$TMPDIR/cs_py
$TMPDIR/cs_py.manifest
--pyi-out
$TMPDIR/cs_pyi
$TMPDIR/cs_pyi.manifest
--include-roots
.
--sources
$TMPDIR/demo.thrift
EOF
"$STAGER" compile-stage "$TMPDIR/compile_single.txt"
test -f "$TMPDIR/cs_py/acme/cs/ttypes.py"
test ! -e "$TMPDIR/cs_py/acme/__init__.py"
test ! -e "$TMPDIR/cs_py/acme/cs/__init__.py"
test ! -e "$TMPDIR/cs_py/acme/cs/Svc-remote"
grep -q "^acme/cs/ttypes.py$" "$TMPDIR/cs_py.manifest"
test -d "$TMPDIR/cs_pyi"
test -z "$(ls -A "$TMPDIR/cs_pyi")"

cat > "$TMPDIR/compile_inline_dual.txt" <<EOF
--compiler
$TMPDIR/fake_compiler.sh
--owner
//pkg:cs
--init-policy
all
--py-gen
py:enum
--pyi-gen
pyi:strict
--inline-out
$TMPDIR/cs_inline
$TMPDIR/cs_inline.manifest
--include-roots
.
--sources
$TMPDIR/demo.thrift
EOF
"$STAGER" compile-stage "$TMPDIR/compile_inline_dual.txt"
test -f "$TMPDIR/cs_inline/acme/cs/ttypes.py"
test -f "$TMPDIR/cs_inline/acme/cs/ttypes.pyi"
grep -q "^acme/cs/ttypes.py$" "$TMPDIR/cs_inline.manifest"
grep -q "^acme/cs/ttypes.pyi$" "$TMPDIR/cs_inline.manifest"

cat > "$TMPDIR/noop_compiler.sh" <<'EOF'
#!/usr/bin/env sh
exit 0
EOF
chmod 755 "$TMPDIR/noop_compiler.sh"

cat > "$TMPDIR/compile_noop_py.txt" <<EOF
--compiler
$TMPDIR/noop_compiler.sh
--owner
//pkg:noop
--init-policy
all
--py-gen
py:enum,type_hints
--py-out
$TMPDIR/noop_py
$TMPDIR/noop_py.manifest
--pyi-out
$TMPDIR/noop_pyi
$TMPDIR/noop_pyi.manifest
--include-roots
.
--sources
$TMPDIR/demo.thrift
EOF
if "$STAGER" compile-stage "$TMPDIR/compile_noop_py.txt" 2>"$TMPDIR/noop_py.err"; then
  echo "expected compile-stage with no-op generator producing 0 .py files to fail" >&2
  exit 1
fi
grep -q "ThriftPyGen produced no .py files for //pkg:noop; does the compiler support generator 'py'?" "$TMPDIR/noop_py.err"

cat > "$TMPDIR/compile_noop_pyi.txt" <<EOF
--compiler
$TMPDIR/noop_compiler.sh
--owner
//pkg:noop_pyi
--init-policy
all
--pyi-gen
mstch_pyi:strict
--pyi-out
$TMPDIR/noop_stub
$TMPDIR/noop_stub.manifest
--include-roots
.
--sources
$TMPDIR/demo.thrift
EOF
if "$STAGER" compile-stage "$TMPDIR/compile_noop_pyi.txt" 2>"$TMPDIR/noop_pyi.err"; then
  echo "expected compile-stage with no-op pyi_generator producing 0 .pyi files to fail" >&2
  exit 1
fi
grep -q "ThriftPyiGen produced no .pyi files for //pkg:noop_pyi; does the compiler support generator 'mstch_pyi'?" "$TMPDIR/noop_pyi.err"

cat > "$TMPDIR/compile_empty_srcs.txt" <<EOF
--compiler
$TMPDIR/noop_compiler.sh
--owner
//pkg:umbrella
--init-policy
all
--py-gen
py
--py-out
$TMPDIR/umbrella_py
$TMPDIR/umbrella_py.manifest
--pyi-out
$TMPDIR/umbrella_pyi
$TMPDIR/umbrella_pyi.manifest
--include-roots
.
--sources
EOF
"$STAGER" compile-stage "$TMPDIR/compile_empty_srcs.txt"
test -d "$TMPDIR/umbrella_py"

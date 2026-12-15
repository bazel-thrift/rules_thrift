#!/bin/sh
set -u
script=$1
work=${TEST_TMPDIR:?}
failures=0

run_with() {
  interpreter=$1
  expected=$2
  message=$3
  name=$4
  rm -f "$work/out" "$work/err"
  "$interpreter" "$script" "$work/out" "$work/params" 2> "$work/err"
  status=$?
  errors=$(cat "$work/err")
  case $expected in
    pass)
      if [ "$status" -ne 0 ] || [ ! -f "$work/out" ] || [ -n "$errors" ]; then
        printf 'FAIL %s with %s: expected a pass, got status %s and:\n%s\n' "$name" "$interpreter" "$status" "$errors"
        failures=$((failures + 1))
      fi
      ;;
    fail)
      case $errors in
        *"$message"*) found=1 ;;
        *) found=0 ;;
      esac
      if [ "$status" -eq 0 ] || [ -f "$work/out" ] || [ "$found" -ne 1 ]; then
        printf 'FAIL %s with %s: expected a failure naming "%s", got status %s and:\n%s\n' "$name" "$interpreter" "$message" "$status" "$errors"
        failures=$((failures + 1))
      fi
      ;;
  esac
}

check() {
  name=$1
  expected=$2
  message=$3
  shift 3
  printf '%s\n' "$@" > "$work/params"
  for interpreter in /bin/sh /bin/bash; do
    run_with "$interpreter" "$expected" "$message" "$name"
  done
}

check two_roots fail "include path c.thrift names a/b/c.thrift of //a:l and x/c.thrift of //x:l" \
  a/b x --sources a/b/c.thrift //a:l x/c.thrift //x:l
check external_against_main fail "include path idl/x.thrift names idl/x.thrift of //idl:x and external/dep+/idl/x.thrift of @@dep+//idl:x" \
  . external/dep+ --sources idl/x.thrift //idl:x external/dep+/idl/x.thrift @@dep+//idl:x
check space_against_plain fail "include path sub/x.thrift names we ird/sub/x.thrift of //w:x and right/sub/x.thrift of //r:x" \
  "we ird" right --sources "we ird/sub/x.thrift" //w:x right/sub/x.thrift //r:x
check non_ascii_same fail "include path é.thrift names a/é.thrift of //a:x and b/é.thrift of //b:x" \
  a b --sources a/é.thrift //a:x b/é.thrift //b:x
check non_ascii_distinct pass "" \
  a b --sources a/é.thrift //a:x b/ê.thrift //b:x
check escapes_distinct pass "" \
  a b --sources a/p_q.thrift //a:l b/p-q.thrift //b:m b/p.q.thrift //b:o b/p+q.thrift //b:p b/p~q.thrift //b:q "b/p q.thrift" //b:r b/p_x32xq.thrift //b:s b/p/q.thrift //b:t
check same_file_two_owners pass "" \
  . a --sources a/s.thrift //a:one a/s.thrift //a:two
check nested_roots pass "" \
  a a/b --sources a/b/c.thrift //a:l x/c.thrift //x:l
check incomplete_pair fail "is not a parameter file of include roots, --sources and source and owner pairs" \
  . a --sources a/s.thrift
check no_sources fail "is not a parameter file of include roots, --sources and source and owner pairs" \
  . a

printf '%s\n' a b --sources a/é.thrift //a:x b/é.thrift //b:x > "$work/params"
LC_ALL=en_US.UTF-8 run_with /bin/bash fail "include path é.thrift names a/é.thrift of //a:x and b/é.thrift of //b:x" non_ascii_same_in_utf8_locale

{
  printf '%s\n' .
  root=0
  while [ "$root" -lt 200 ]; do
    printf 'pkg/root%s\n' "$root"
    root=$((root + 1))
  done
  printf '%s\n' --sources
  file=0
  while [ "$file" -lt 20000 ]; do
    root=$((file % 200))
    printf 'pkg/root%s/dir%s/file_%s.thrift\n@@//pkg/root%s:lib%s_thrift\n' "$root" "$((file % 7))" "$file" "$root" "$file"
    file=$((file + 1))
  done
} > "$work/params"
for interpreter in /bin/sh /bin/bash; do
  run_with "$interpreter" pass "" scale_20000_files
done

if [ "$failures" -ne 0 ]; then
  printf '%s case runs failed\n' "$failures"
  exit 1
fi
printf 'all cases passed\n'

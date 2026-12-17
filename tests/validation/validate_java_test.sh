#!/bin/sh
set -u
validator=$1
work=${TEST_TMPDIR:?}
failures=0
tab=$(printf '\t')

tree() {
  for file in "$@"; do
    mkdir -p "$work/$(dirname "$file")"
    : > "$work/$file"
  done
}

params() {
  printf '%s\n' "$@" > "$work/params"
}

run() {
  name=$1
  expected=$2
  message=$3
  rm -f "$work/out" "$work/err"
  "$validator" "$work/out" "$work/params" 2> "$work/err"
  status=$?
  errors=$(cat "$work/err")
  case $expected in
    pass)
      if [ "$status" -ne 0 ] || [ ! -f "$work/out" ] || [ -n "$errors" ]; then
        printf 'FAIL %s expected a pass, got status %s and:\n%s\n' "$name" "$status" "$errors"
        failures=$((failures + 1))
      elif [ "$(cat "$work/out")" != "$message" ]; then
        printf 'FAIL %s wrote:\n%s\nexpected:\n%s\n' "$name" "$(cat "$work/out")" "$message"
        failures=$((failures + 1))
      fi
      ;;
    *)
      case $errors in
        *"$message"*) found=1 ;;
        *) found=0 ;;
      esac
      if [ "$status" -ne "$expected" ] || [ -f "$work/out" ] || [ "$found" -ne 1 ]; then
        printf 'FAIL %s expected status %s naming "%s", got status %s and:\n%s\n' "$name" "$expected" "$message" "$status" "$errors"
        failures=$((failures + 1))
      fi
      ;;
  esac
}

tree t1/x/A.java t1/x/B.java t2/x/C.java dup/x/A.java
printf 'y/D.java\t//p:dep\n' > "$work/dep.classes"
printf 'x/A.java\t//p:other\n' > "$work/other.classes"
printf 'y/D.java\t//p:third\n' > "$work/third.classes"
printf 'no tab\n' > "$work/bad.classes"

params //p:lib --sources --trees "$work/t1" "$work/t2" --closures
run "own trees" pass "x/A.java${tab}//p:lib
x/B.java${tab}//p:lib
x/C.java${tab}//p:lib"

params //p:lib --sources --trees "$work/t1" --closures "$work/dep.classes" "$work/dep.classes"
run "deps with other files" pass "x/A.java${tab}//p:lib
x/B.java${tab}//p:lib
y/D.java${tab}//p:dep"

params //p:lib --sources --trees "$work/t1" --closures "$work/other.classes"
run "a dep generates the same file" 1 "//p:lib and //p:other both generate x/A.java, so the classpath has two classes with one name"

params "" --sources --trees --closures "$work/dep.classes" "$work/third.classes"
run "two deps generate the same file" 1 "//p:dep and //p:third both generate y/D.java"

params "" --sources --trees --closures "$work/dep.classes" "$work/other.classes"
run "deps without a clash" pass "x/A.java${tab}//p:other
y/D.java${tab}//p:dep"

params //p:lib --sources --trees "$work/t1" "$work/dup" --closures
run "two files of one library" 1 "two .thrift files of //p:lib both generate x/A.java"

params //p:lib --sources --trees "$work/t1" --closures "$work/bad.classes"
run "a closure line without a tab" 1 "has a line without a tab"

params //p:lib --sources --closures --trees
run "parameters out of order" 2 "is not a parameter file of an owner, include roots, --sources"

params //p:lib . --sources a/s.thrift --trees --closures
run "an incomplete source pair" 2 "is not a parameter file of an owner, include roots, --sources"

params //p:lib a/b x --sources a/b/c.thrift //a:l x/c.thrift //x:l --trees --closures
run "two roots" 1 "include path c.thrift names a/b/c.thrift of //a:l and x/c.thrift of //x:l"

params //p:lib . external/dep+ --sources idl/x.thrift //idl:x external/dep+/idl/x.thrift @@dep+//idl:x --trees --closures
run "external against main" 1 "include path idl/x.thrift names idl/x.thrift of //idl:x and external/dep+/idl/x.thrift of @@dep+//idl:x"

params //p:lib "we ird" right --sources "we ird/sub/x.thrift" //w:x right/sub/x.thrift //r:x --trees --closures
run "a root with a space" 1 "include path sub/x.thrift names we ird/sub/x.thrift of //w:x and right/sub/x.thrift of //r:x"

params //p:lib a b --sources a/é.thrift //a:x b/é.thrift //b:x --trees --closures
run "non-ASCII names" 1 "include path é.thrift names a/é.thrift of //a:x and b/é.thrift of //b:x"

params //p:lib a b --sources a/é.thrift //a:x b/ê.thrift //b:x --trees --closures
run "distinct non-ASCII names" pass ""

params //p:lib . a --sources a/s.thrift //a:one a/s.thrift //a:two --trees --closures
run "one file of two owners" pass ""

params //p:lib a a/b --sources a/b/c.thrift //a:l x/c.thrift //x:l --trees --closures
run "nested roots" pass ""

if [ "$failures" -ne 0 ]; then
  exit 1
fi
printf 'ok\n'

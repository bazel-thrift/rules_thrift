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

params //p:lib --trees "$work/t1" "$work/t2" --manifests
run "own trees" pass "x/A.java${tab}//p:lib
x/B.java${tab}//p:lib
x/C.java${tab}//p:lib"

params //p:lib --trees "$work/t1" --manifests "$work/dep.classes" "$work/dep.classes"
run "deps with other files" pass "x/A.java${tab}//p:lib
x/B.java${tab}//p:lib
y/D.java${tab}//p:dep"

params //p:lib --trees "$work/t1" --manifests "$work/other.classes"
run "a dep generates the same file" 1 "//p:lib and //p:other both generate x/A.java, so the classpath has two classes with one name"

params "" --trees --manifests "$work/dep.classes" "$work/third.classes"
run "two deps generate the same file" 1 "//p:dep and //p:third both generate y/D.java"

params "" --trees --manifests "$work/dep.classes" "$work/other.classes"
run "deps without a clash" pass "x/A.java${tab}//p:other
y/D.java${tab}//p:dep"

params //p:lib --trees "$work/t1" "$work/dup" --manifests
run "two files of one library" 1 "two .thrift files of //p:lib both generate x/A.java"

params //p:lib --trees "$work/t1" --manifests "$work/bad.classes"
run "a manifest line without a tab" 1 "has a line without a tab"

params //p:lib --manifests --trees
run "parameters out of order" 2 "is not a parameter file of an owner, --trees and --manifests"

if [ "$failures" -ne 0 ]; then
  exit 1
fi
printf 'ok\n'

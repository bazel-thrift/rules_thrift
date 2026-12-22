#!/bin/sh
set -u
bazel_command=${BAZEL:-bazel}
run=$(date +%s)

if ! output=$($bazel_command build -s \
  --build_metadata=GRAPH_WORKSPACE=rules_thrift-e2e-fbthrift \
  --platform_suffix=rules_thrift_flag_check \
  --copt=-DRULES_THRIFT_COPT_MARKER \
  --cxxopt=-DRULES_THRIFT_CXXOPT_MARKER \
  "--per_file_copt=.*/_cc_thrift_cc/.*@-DRULES_THRIFT_RUN_$run" \
  //... 2>&1); then
  printf '%s\nthe build with marker flags failed\n' "$output"
  exit 1
fi

printf '%s\n' "$output" | awk '
  function check() {
    if (!generated) {
      return
    }
    checked++
    if (copt != 1 || cxxopt != 1) {
      printf "%s has the --copt marker %d times and the --cxxopt marker %d times\n", name, copt, cxxopt
      wrong++
    }
  }
  /^SUBCOMMAND: / {
    check()
    name = $0
    generated = index($0, "[action '\''Compiling ") > 0 && index($0, "/_cc_thrift_cc/") > 0
    copt = 0
    cxxopt = 0
    next
  }
  /^(INFO|WARNING|ERROR|Target|  bazel-)/ {
    check()
    generated = 0
    next
  }
  {
    copt += gsub(/-DRULES_THRIFT_COPT_MARKER/, "")
    cxxopt += gsub(/-DRULES_THRIFT_CXXOPT_MARKER/, "")
  }
  END {
    check()
    if (checked == 0) {
      print "no compile action of generated code ran"
      exit 1
    }
    if (wrong) {
      exit 1
    }
    printf "ok: each of the %d compile actions of generated code has --copt and --cxxopt once\n", checked
  }
'

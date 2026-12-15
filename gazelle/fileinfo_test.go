package thrift

import (
	"reflect"
	"testing"
)

func TestParseFileInfo(t *testing.T) {
	got := parseFileInfo([]byte(`
// CPP_GEN_FLAGS:json,process_in_event_base
namespace cpp2 example
include "common.thrift"
// include "commented.thrift"
/* include "blocked.thrift"
   cpp_include "blocked.h" */
  include "nested/other.thrift"
cpp_include "common/hash.h"
struct S {}
`))
	want := fileInfo{
		includes:    []string{"common.thrift", "nested/other.thrift"},
		cppIncludes: []string{"common/hash.h"},
		markers:     map[string]string{"CPP_GEN_FLAGS": "json,process_in_event_base"},
	}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("parseFileInfo() = %+v, want %+v", got, want)
	}
}

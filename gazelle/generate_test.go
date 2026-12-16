package thrift

import (
	"bytes"
	"log"
	"os"
	"strings"
	"testing"

	"github.com/bazelbuild/bazel-gazelle/config"
	"github.com/bazelbuild/bazel-gazelle/rule"
)

func TestStripIncludePrefix(t *testing.T) {
	for _, tc := range []struct {
		name         string
		pkg          string
		repoPath     string
		includeRoots []string
		want         string
	}{
		{"repository root is the default", "idl", "idl/a.thrift", []string{""}, ""},
		{"package root", "idl", "idl/a.thrift", nil, "."},
		{"root package", "", "a.thrift", nil, ""},
		{"root below the root package", "", "lib/a.thrift", []string{"lib"}, "lib"},
		{"root below the package", "idl", "idl/sub/a.thrift", []string{"idl/sub"}, "sub"},
		{"root above the package", "lib/a", "lib/a/a.thrift", []string{"lib"}, "/lib"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			src := source{pkgPath: tc.repoPath, repoPath: tc.repoPath}
			if got := stripIncludePrefix(tc.pkg, src, tc.includeRoots); got != tc.want {
				t.Errorf("stripIncludePrefix(%q, %q, %q) = %q, want %q", tc.pkg, tc.repoPath, tc.includeRoots, got, tc.want)
			}
		})
	}
}

func TestCcIncludePrefixFor(t *testing.T) {
	for _, tc := range []struct {
		name      string
		directive string
		pkg       string
		want      string
	}{
		{"fixed path", "legacy/headers", "idl", "legacy/headers"},
		{"package", "{package}", "idl/defs", "idl/defs"},
		{"package in the root package", "{package}", "", ""},
		{"package after a directory", "vendor/{package}", "idl", "vendor/idl"},
		{"package after a directory in the root package", "vendor/{package}", "", "vendor"},
		{"package before a directory in the root package", "{package}/legacy", "", "legacy"},
		{"package between directories in the root package", "a/{package}/b", "", "a/b"},
		{"off", "", "idl", ""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			conf := &thriftConfig{ccIncludePrefix: tc.directive}
			if got := conf.ccIncludePrefixFor(tc.pkg); got != tc.want {
				t.Errorf("ccIncludePrefixFor(%q) with %q = %q, want %q", tc.pkg, tc.directive, got, tc.want)
			}
		})
	}
}

func TestSetAspectHintsLogsEachHintToAddToASelect(t *testing.T) {
	f, err := rule.LoadData("idl/BUILD.bazel", "idl", []byte(`thrift_library(
    name = "ads_thrift",
    srcs = ["ads.thrift"],
    aspect_hints = select({"//conditions:default": []}),
)
`))
	if err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		name       string
		withHint   bool
		withPrefix bool
		want       []string
		notWant    []string
	}{
		{"no hint", false, false, []string{"leaving it as it is\n"}, []string{"Add"}},
		{"cc hint", true, false, []string{`Add ":ads_thrift_cc_hint"`}, []string{`Add ":cc_thrift_include_prefix"`}},
		{"include prefix", false, true, []string{`Add ":cc_thrift_include_prefix"`}, []string{`Add ":ads_thrift_cc_hint"`}},
		{"both", true, true, []string{`Add ":ads_thrift_cc_hint"`, `Add ":cc_thrift_include_prefix"`}, nil},
	} {
		t.Run(tc.name, func(t *testing.T) {
			var out bytes.Buffer
			log.SetOutput(&out)
			defer log.SetOutput(os.Stderr)
			lib := rule.NewRule(thriftLibraryKind, "ads_thrift")
			setAspectHints(lib, f, config.New(), "idl", tc.withHint, tc.withPrefix)
			for _, want := range tc.want {
				if !strings.Contains(out.String(), want) {
					t.Errorf("log %q does not contain %q", out.String(), want)
				}
			}
			for _, notWant := range tc.notWant {
				if strings.Contains(out.String(), notWant) {
					t.Errorf("log %q contains %q", out.String(), notWant)
				}
			}
			if lib.Attr("aspect_hints") != f.Rules[0].Attr("aspect_hints") {
				t.Errorf("aspect_hints = %#v, want the select kept as it is", lib.Attr("aspect_hints"))
			}
		})
	}
}

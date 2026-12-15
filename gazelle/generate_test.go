package thrift

import "testing"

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

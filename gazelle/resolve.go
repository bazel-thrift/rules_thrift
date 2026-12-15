package thrift

import (
	"log"
	"path"
	"sort"

	"github.com/bazelbuild/bazel-gazelle/config"
	"github.com/bazelbuild/bazel-gazelle/label"
	"github.com/bazelbuild/bazel-gazelle/repo"
	"github.com/bazelbuild/bazel-gazelle/resolve"
	"github.com/bazelbuild/bazel-gazelle/rule"
)

func (*thriftLang) Imports(c *config.Config, r *rule.Rule, f *rule.File) []resolve.ImportSpec {
	repoPath, ok := r.PrivateAttr(repoPathKey).(string)
	if !ok {
		return nil
	}
	specs := []resolve.ImportSpec{{Lang: languageName, Imp: repoPath}}
	for _, root := range getThriftConfig(c).includeRoots {
		if rel, ok := relativeTo(root, repoPath); ok {
			specs = append(specs, resolve.ImportSpec{Lang: languageName, Imp: rel})
		}
	}
	return specs
}

func (*thriftLang) Embeds(r *rule.Rule, from label.Label) []label.Label { return nil }

func (*thriftLang) Resolve(c *config.Config, ix *resolve.RuleIndex, rc *repo.RemoteCache, r *rule.Rule, imports interface{}, from label.Label) {
	if r.Kind() != thriftLibraryKind {
		return
	}
	tc := getThriftConfig(c)
	repoPath, _ := r.PrivateAttr(repoPathKey).(string)

	deps := map[string]bool{}
	for _, include := range imports.([]string) {
		dep, ok := findInclude(c, ix, tc, repoPath, include, from)
		if !ok {
			log.Printf("%s: no thrift_library provides include %q", from, include)
			continue
		}
		deps[dep.Rel(from.Repo, from.Pkg).String()] = true
	}
	setSorted(r, "deps", deps)

	ccDeps := map[string]bool{}
	cppIncludes, _ := r.PrivateAttr(cppIncludesKey).([]string)
	for _, header := range cppIncludes {
		if dep, ok := tc.cppIncludes[header]; ok {
			ccDeps[dep] = true
		}
	}
	setSorted(r, "cc_deps", ccDeps)
}

func findInclude(c *config.Config, ix *resolve.RuleIndex, tc *thriftConfig, repoPath, include string, from label.Label) (label.Label, bool) {
	candidates := []string{path.Clean(path.Join(path.Dir(repoPath), include))}
	for _, root := range tc.includeRoots {
		candidates = append(candidates, path.Clean(path.Join(root, include)))
	}
	candidates = append(candidates, path.Clean(include))
	for _, candidate := range candidates {
		for _, result := range ix.FindRulesByImportWithConfig(c, resolve.ImportSpec{Lang: languageName, Imp: candidate}, languageName) {
			if !result.IsSelfImport(from) {
				return result.Label, true
			}
		}
	}
	return label.NoLabel, false
}

func relativeTo(root, p string) (string, bool) {
	if root == "" || root == "." {
		return p, true
	}
	if len(p) > len(root) && p[:len(root)+1] == root+"/" {
		return p[len(root)+1:], true
	}
	return "", false
}

func setSorted(r *rule.Rule, attr string, values map[string]bool) {
	if len(values) == 0 {
		r.DelAttr(attr)
		return
	}
	sorted := make([]string, 0, len(values))
	for value := range values {
		sorted = append(sorted, value)
	}
	sort.Strings(sorted)
	r.SetAttr(attr, sorted)
}

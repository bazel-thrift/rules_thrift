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
	imports := map[string]bool{repoPath: true}
	specs := []resolve.ImportSpec{{Lang: languageName, Imp: repoPath}}
	roots := getThriftConfig(c).includeRoots
	if root, ok := r.PrivateAttr(includeRootKey).(string); ok {
		roots = append([]string{root}, roots...)
	}
	for _, root := range roots {
		if rel, ok := relativeTo(root, repoPath); ok && !imports[rel] {
			imports[rel] = true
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
		var found []label.Label
		for _, result := range ix.FindRulesByImportWithConfig(c, resolve.ImportSpec{Lang: languageName, Imp: candidate}, languageName) {
			if !result.IsSelfImport(from) {
				found = append(found, result.Label)
			}
		}
		switch len(found) {
		case 0:
			continue
		case 1:
			return found[0], true
		default:
			log.Printf("%s: include %q matches %d thrift_library targets, %v; add the dep by hand", from, include, len(found), found)
			return label.NoLabel, false
		}
	}
	log.Printf("%s: no thrift_library provides include %q", from, include)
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

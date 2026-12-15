package thrift

import (
	"io/fs"
	"log"
	"path"
	"path/filepath"
	"sort"
	"strings"

	"github.com/bazelbuild/bazel-gazelle/language"
	"github.com/bazelbuild/bazel-gazelle/rule"
)

const (
	thriftLibraryKind   = "thrift_library"
	ccThriftLibraryKind = "cc_thrift_library"
	repoPathKey         = "_thrift_repo_path"
	cppIncludesKey      = "_thrift_cpp_includes"
)

type source struct {
	pkgPath  string
	repoPath string
}

func (*thriftLang) GenerateRules(args language.GenerateArgs) language.GenerateResult {
	tc := getThriftConfig(args.Config)
	var res language.GenerateResult
	generated := map[string]bool{}
	for _, src := range sources(args, tc) {
		base := strings.TrimSuffix(path.Base(src.pkgPath), ".thrift")
		name := strings.ReplaceAll(tc.libraryName, "{base}", base)
		if generated[name] {
			log.Printf("%s: two .thrift files are named %s.thrift; skipping %s", args.Rel, base, src.repoPath)
			continue
		}
		info, err := readFileInfo(filepath.Join(args.Config.RepoRoot, filepath.FromSlash(src.repoPath)))
		if err != nil {
			log.Print(err)
			continue
		}

		lib := rule.NewRule(thriftLibraryKind, name)
		if tc.srcsDir != "" {
			lib.SetAttr("srcs", []string{path.Join(tc.srcsDir, base+".thrift")})
			lib.SetAttr("strip_include_prefix", tc.srcsDir)
		} else {
			lib.SetAttr("srcs", []string{src.pkgPath})
			if prefix := stripIncludePrefix(args.Rel, src, tc.includeRoots); prefix != "" {
				lib.SetAttr("strip_include_prefix", prefix)
			}
		}
		if options := tc.generatorOptions(base, info); len(options) > 0 {
			lib.SetAttr("generator_options", options)
		}
		if len(tc.visibility) > 0 {
			lib.SetAttr("visibility", tc.visibility)
		}
		lib.SetPrivateAttr(repoPathKey, src.repoPath)
		lib.SetPrivateAttr(cppIncludesKey, info.cppIncludes)
		res.Gen = append(res.Gen, lib)
		res.Imports = append(res.Imports, info.includes)
		generated[name] = true

		for _, cc := range tc.ccRules {
			ccLib := rule.NewRule(ccThriftLibraryKind, cc.name(base))
			ccLib.SetAttr("deps", []string{":" + name})
			for key, value := range cc.attrs {
				switch {
				case key == "visibility" || key == "tags":
					ccLib.SetAttr(key, []string{value})
				case value == "True" || value == "False":
					ccLib.SetAttr(key, value == "True")
				default:
					ccLib.SetAttr(key, value)
				}
			}
			res.Gen = append(res.Gen, ccLib)
			res.Imports = append(res.Imports, []string(nil))
			generated[ccLib.Name()] = true
		}
	}
	res.Empty = emptyRules(args.File, generated)
	return res
}

func sources(args language.GenerateArgs, tc *thriftConfig) []source {
	var srcs []source
	if tc.tree == "" {
		for _, f := range args.RegularFiles {
			if strings.HasSuffix(f, ".thrift") {
				srcs = append(srcs, source{pkgPath: f, repoPath: path.Join(args.Rel, f)})
			}
		}
		return srcs
	}
	root := filepath.Join(args.Dir, filepath.FromSlash(tc.tree))
	err := filepath.WalkDir(root, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() || !strings.HasSuffix(p, ".thrift") || excluded(d.Name(), tc.treeExcludes) {
			return nil
		}
		rel, err := filepath.Rel(args.Dir, p)
		if err != nil {
			return err
		}
		pkgPath := filepath.ToSlash(rel)
		srcs = append(srcs, source{pkgPath: pkgPath, repoPath: path.Join(args.Rel, pkgPath)})
		return nil
	})
	if err != nil {
		log.Printf("%s: %v", args.Rel, err)
	}
	sort.Slice(srcs, func(i, j int) bool { return srcs[i].pkgPath < srcs[j].pkgPath })
	return srcs
}

func excluded(name string, patterns []string) bool {
	for _, pattern := range patterns {
		if matched, _ := path.Match(pattern, name); matched {
			return true
		}
	}
	return false
}

func stripIncludePrefix(pkg string, src source, includeRoots []string) string {
	root := path.Dir(src.repoPath)
	for _, candidate := range includeRoots {
		if candidate == "" || strings.HasPrefix(src.repoPath, candidate+"/") {
			root = candidate
			break
		}
	}
	switch {
	case root == "" || root == ".":
		return ""
	case root == pkg:
		return "."
	case pkg == "":
		return root
	case strings.HasPrefix(root, pkg+"/"):
		return strings.TrimPrefix(root, pkg+"/")
	default:
		return "/" + root
	}
}

func emptyRules(f *rule.File, generated map[string]bool) []*rule.Rule {
	if f == nil {
		return nil
	}
	var empty []*rule.Rule
	for _, r := range f.Rules {
		if (r.Kind() == thriftLibraryKind || r.Kind() == ccThriftLibraryKind) && !generated[r.Name()] {
			empty = append(empty, rule.NewRule(r.Kind(), r.Name()))
		}
	}
	return empty
}

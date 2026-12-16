package thrift

import (
	"io/fs"
	"log"
	"path"
	"path/filepath"
	"sort"
	"strings"

	"github.com/bazelbuild/bazel-gazelle/config"
	"github.com/bazelbuild/bazel-gazelle/label"
	"github.com/bazelbuild/bazel-gazelle/language"
	"github.com/bazelbuild/bazel-gazelle/rule"
)

const (
	thriftLibraryKind   = "thrift_library"
	ccThriftLibraryKind = "cc_thrift_library"
	ccThriftHintKind    = "cc_thrift_hint"
	ccHintSuffix        = "_cc_hint"
	ccIncludePrefixHint = "cc_thrift_include_prefix"
	repoPathKey         = "_thrift_repo_path"
	includeRootKey      = "_thrift_include_root"
)

type source struct {
	pkgPath  string
	repoPath string
}

func (*thriftLang) GenerateRules(args language.GenerateArgs) language.GenerateResult {
	tc := getThriftConfig(args.Config)
	var res language.GenerateResult
	generated := map[string]bool{}
	includePrefix := tc.ccIncludePrefixFor(args.Rel)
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
		var root string
		if tc.srcsDir != "" {
			lib.SetAttr("srcs", []string{path.Join(tc.srcsDir, base+".thrift")})
			lib.SetAttr("strip_include_prefix", tc.srcsDir)
			root = path.Join(args.Rel, tc.srcsDir)
		} else {
			lib.SetAttr("srcs", []string{src.pkgPath})
			root = includeRootOf(src, tc.includeRoots)
			if prefix := stripIncludePrefixFor(args.Rel, root); prefix != "" {
				lib.SetAttr("strip_include_prefix", prefix)
			}
		}
		lib.SetPrivateAttr(includeRootKey, root)
		if options := tc.generatorOptions(base, info); len(options) > 0 {
			lib.SetAttr("generator_options", options)
		}
		if len(tc.visibility) > 0 {
			lib.SetAttr("visibility", tc.visibility)
		}
		lib.SetPrivateAttr(repoPathKey, src.repoPath)
		res.Gen = append(res.Gen, lib)
		res.Imports = append(res.Imports, info.includes)
		generated[name] = true

		ccDeps := tc.ccDepsOf(info.cppIncludes)
		setAspectHints(lib, args.File, args.Config, args.Rel, len(ccDeps) > 0, includePrefix != "")
		if len(ccDeps) > 0 {
			hint := rule.NewRule(ccThriftHintKind, name+ccHintSuffix)
			hint.SetAttr("deps", ccDeps)
			res.Gen = append(res.Gen, hint)
			res.Imports = append(res.Imports, []string(nil))
			generated[hint.Name()] = true
		}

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
	if includePrefix != "" && len(res.Gen) > 0 {
		hint := rule.NewRule(ccThriftHintKind, ccIncludePrefixHint)
		hint.SetAttr("include_prefix", includePrefix)
		res.Gen = append(res.Gen, hint)
		res.Imports = append(res.Imports, []string(nil))
		generated[hint.Name()] = true
	}
	res.Empty = emptyRules(args.File, args.Config, generated)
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

// includeRootOf returns the include root of src, relative to the repository root: the first
// include root directive that contains it, or its own directory.
func includeRootOf(src source, includeRoots []string) string {
	for _, candidate := range includeRoots {
		if candidate == "" || strings.HasPrefix(src.repoPath, candidate+"/") {
			return candidate
		}
	}
	if root := path.Dir(src.repoPath); root != "." {
		return root
	}
	return ""
}

func stripIncludePrefix(pkg string, src source, includeRoots []string) string {
	return stripIncludePrefixFor(pkg, includeRootOf(src, includeRoots))
}

func stripIncludePrefixFor(pkg, root string) string {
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

// setAspectHints sets aspect_hints of lib to those of the rule with its name in f, without the
// <name>_cc_hint and cc_thrift_include_prefix hints that Gazelle generates, plus <name>_cc_hint
// when withHint is true and cc_thrift_include_prefix when withPrefix is true. aspect_hints is
// shared by every aspect, so hints that Gazelle does not generate are kept in their order. A
// value that is not a plain list of strings, such as a select, is kept as it is, and the log
// names each hint that lib needs and that has to be added by hand.
func setAspectHints(lib *rule.Rule, f *rule.File, c *config.Config, pkg string, withHint, withPrefix bool) {
	own := lib.Name() + ccHintSuffix
	var hints []string
	if existing := existingRule(f, c, lib.Kind(), lib.Name()); existing != nil && existing.Attr("aspect_hints") != nil {
		values := existing.AttrStrings("aspect_hints")
		if values == nil {
			if !withHint && !withPrefix {
				log.Printf("//%s:%s: aspect_hints is not a list of strings; leaving it as it is", pkg, lib.Name())
			}
			if withHint {
				log.Printf("//%s:%s: aspect_hints is not a list of strings; leaving it as it is. Add \":%s\" to it by hand: it carries the C++ libraries of the cpp_include lines of its sources", pkg, lib.Name(), own)
			}
			if withPrefix {
				log.Printf("//%s:%s: aspect_hints is not a list of strings; leaving it as it is. Add \":%s\" to it by hand: it carries the include_prefix of # gazelle:%s", pkg, lib.Name(), ccIncludePrefixHint, ccIncludePrefixDirective)
			}
			lib.SetAttr("aspect_hints", existing.Attr("aspect_hints"))
			return
		}
		for _, value := range values {
			if !namesHint(value, pkg, own) && !namesHint(value, pkg, ccIncludePrefixHint) {
				hints = append(hints, value)
			}
		}
	}
	if withHint {
		hints = append(hints, ":"+own)
	}
	if withPrefix {
		hints = append(hints, ":"+ccIncludePrefixHint)
	}
	if len(hints) > 0 {
		lib.SetAttr("aspect_hints", hints)
	}
}

// existingRule returns the rule of f with the given name and kind, or with the kind that
// # gazelle:map_kind maps it to, since the file holds rules under their mapped kind.
func existingRule(f *rule.File, c *config.Config, kind, name string) *rule.Rule {
	if f == nil {
		return nil
	}
	kinds := map[string]bool{kind: true}
	if mapped, ok := c.KindMap[kind]; ok {
		kinds[mapped.KindName] = true
	}
	for _, r := range f.Rules {
		if kinds[r.Kind()] && r.Name() == name {
			return r
		}
	}
	return nil
}

func namesHint(value, pkg, hint string) bool {
	l, err := label.Parse(value)
	if err != nil || l.Repo != "" || l.Name != hint {
		return false
	}
	return l.Relative || l.Pkg == pkg
}

func emptyRules(f *rule.File, c *config.Config, generated map[string]bool) []*rule.Rule {
	if f == nil {
		return nil
	}
	var empty []*rule.Rule
	for _, r := range f.Rules {
		kind := unmappedKind(c, r.Kind())
		ours := kind == thriftLibraryKind || kind == ccThriftLibraryKind ||
			(kind == ccThriftHintKind && (strings.HasSuffix(r.Name(), ccHintSuffix) || r.Name() == ccIncludePrefixHint))
		if ours && !generated[r.Name()] {
			empty = append(empty, rule.NewRule(r.Kind(), r.Name()))
		}
	}
	return empty
}

// unmappedKind returns the kind that # gazelle:map_kind maps to kind, or kind itself when no
// mapping produces it. When several kinds map to it, it returns "": the rule may belong to
// another language, so Gazelle leaves it alone.
func unmappedKind(c *config.Config, kind string) string {
	from := kind
	sources := 0
	for source, mapped := range c.KindMap {
		if mapped.KindName == kind {
			from = source
			sources++
		}
	}
	if sources > 1 {
		return ""
	}
	return from
}

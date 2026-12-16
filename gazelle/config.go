package thrift

import (
	"flag"
	"fmt"
	"log"
	"path"
	"sort"
	"strings"

	"github.com/bazelbuild/bazel-gazelle/config"
	"github.com/bazelbuild/bazel-gazelle/rule"
)

const (
	treeDirective            = "thrift_tree"
	libraryNameDirective     = "thrift_library_name"
	treeExcludeDirective     = "thrift_tree_exclude"
	includeRootDirective     = "thrift_include_root"
	srcsDirDirective         = "thrift_srcs_dir"
	cppIncludeDirective      = "thrift_cpp_include"
	ccRuleDirective          = "thrift_cc_rule"
	visibilityDirective      = "thrift_visibility"
	optionsCommentDirective  = "thrift_options_comment"
	defaultOptionsDirective  = "thrift_default_options"
	generatorOptionDirective = "thrift_generator_option"
	ccIncludePrefixDirective = "thrift_cc_include_prefix"
)

type ccRule struct {
	nameTemplate string
	attrs        map[string]string
}

// packageToken in # gazelle:thrift_cc_include_prefix stands for the path of the package.
const packageToken = "{package}"

// ccIncludePrefixFor returns the include_prefix of the C++ hint for the libraries of pkg, or "".
// The root package is "", so the segments that {package} leaves empty there are dropped:
// vendor/{package} gives vendor, and {package} alone gives no hint.
func (tc *thriftConfig) ccIncludePrefixFor(pkg string) string {
	var segments []string
	for _, segment := range strings.Split(strings.ReplaceAll(tc.ccIncludePrefix, packageToken, pkg), "/") {
		if segment != "" {
			segments = append(segments, segment)
		}
	}
	return strings.Join(segments, "/")
}

type thriftConfig struct {
	libraryName     string
	tree            string
	treeExcludes    []string
	includeRoots    []string
	srcsDir         string
	cppIncludes     map[string]string
	ccRules         []ccRule
	visibility      []string
	optionsComments map[string]string
	defaultOptions  map[string][]string
	extraOptions    map[string]map[string][]string
	ccIncludePrefix string
}

func getThriftConfig(c *config.Config) *thriftConfig {
	return c.Exts[languageName].(*thriftConfig)
}

func (tc *thriftConfig) clone() *thriftConfig {
	clone := *tc
	clone.tree = ""
	clone.treeExcludes = nil
	clone.includeRoots = append([]string(nil), tc.includeRoots...)
	clone.cppIncludes = make(map[string]string, len(tc.cppIncludes))
	for header, dep := range tc.cppIncludes {
		clone.cppIncludes[header] = dep
	}
	clone.ccRules = append([]ccRule(nil), tc.ccRules...)
	clone.visibility = append([]string(nil), tc.visibility...)
	clone.optionsComments = make(map[string]string, len(tc.optionsComments))
	for generator, marker := range tc.optionsComments {
		clone.optionsComments[generator] = marker
	}
	clone.defaultOptions = make(map[string][]string, len(tc.defaultOptions))
	for generator, options := range tc.defaultOptions {
		clone.defaultOptions[generator] = options
	}
	clone.extraOptions = make(map[string]map[string][]string, len(tc.extraOptions))
	for base, byGenerator := range tc.extraOptions {
		clone.extraOptions[base] = map[string][]string{}
		for generator, options := range byGenerator {
			clone.extraOptions[base][generator] = append([]string(nil), options...)
		}
	}
	return &clone
}

func (*thriftLang) RegisterFlags(fs *flag.FlagSet, cmd string, c *config.Config) {
	c.Exts[languageName] = &thriftConfig{
		libraryName:     "{base}_thrift",
		cppIncludes:     map[string]string{},
		optionsComments: map[string]string{},
		defaultOptions:  map[string][]string{},
		extraOptions:    map[string]map[string][]string{},
	}
}

func (*thriftLang) CheckFlags(fs *flag.FlagSet, c *config.Config) error { return nil }

func (*thriftLang) KnownDirectives() []string {
	return []string{libraryNameDirective, treeDirective, treeExcludeDirective, includeRootDirective, srcsDirDirective, cppIncludeDirective, ccRuleDirective, visibilityDirective, optionsCommentDirective, defaultOptionsDirective, generatorOptionDirective, ccIncludePrefixDirective}
}

func (*thriftLang) Configure(c *config.Config, rel string, f *rule.File) {
	tc := getThriftConfig(c).clone()
	c.Exts[languageName] = tc
	if f == nil {
		return
	}
	ownCcRules := false
	for _, d := range f.Directives {
		switch d.Key {
		case libraryNameDirective:
			if !strings.Contains(d.Value, "{base}") {
				log.Printf("%s: # gazelle:%s needs {base}, got %q", f.Path, libraryNameDirective, d.Value)
				continue
			}
			tc.libraryName = d.Value
		case treeDirective:
			tc.tree = d.Value
		case treeExcludeDirective:
			if _, err := path.Match(d.Value, ""); err != nil {
				log.Printf("%s: bad # gazelle:%s pattern %q: %v", f.Path, treeExcludeDirective, d.Value, err)
				continue
			}
			tc.treeExcludes = append(tc.treeExcludes, d.Value)
		case includeRootDirective:
			root := path.Clean(path.Join(rel, d.Value))
			if strings.HasPrefix(d.Value, "/") {
				root = path.Clean(strings.TrimPrefix(d.Value, "/"))
			}
			if root == "." {
				root = ""
			}
			tc.includeRoots = append(tc.includeRoots, root)
		case srcsDirDirective:
			tc.srcsDir = d.Value
		case ccIncludePrefixDirective:
			prefix := strings.TrimSpace(d.Value)
			if prefix != "" && prefix != packageToken && (strings.HasPrefix(prefix, "/") || path.Clean(prefix) != prefix || prefix == "." || prefix == ".." || strings.HasPrefix(prefix, "../")) {
				log.Printf("%s: # gazelle:%s wants a normalized relative path or %s, got %q", f.Path, ccIncludePrefixDirective, packageToken, d.Value)
				continue
			}
			tc.ccIncludePrefix = prefix
		case cppIncludeDirective:
			fields := strings.Fields(d.Value)
			if len(fields) != 2 {
				log.Printf("%s: want # gazelle:%s <header> <label>, got %q", f.Path, cppIncludeDirective, d.Value)
				continue
			}
			tc.cppIncludes[fields[0]] = fields[1]
		case optionsCommentDirective, defaultOptionsDirective, generatorOptionDirective:
			if err := tc.addOptionDirective(d.Key, d.Value); err != nil {
				log.Printf("%s: %v", f.Path, err)
			}
		case visibilityDirective:
			tc.visibility = append(tc.visibility, d.Value)
		case ccRuleDirective:
			r, err := parseCcRule(d.Value)
			if err != nil {
				log.Printf("%s: %v", f.Path, err)
				continue
			}
			if !ownCcRules {
				tc.ccRules = nil
				ownCcRules = true
			}
			tc.ccRules = append(tc.ccRules, r)
		}
	}
}

func parseCcRule(value string) (ccRule, error) {
	fields := strings.Fields(value)
	if len(fields) == 0 {
		return ccRule{}, fmt.Errorf("want # gazelle:%s <name> [attr=value...], got %q", ccRuleDirective, value)
	}
	r := ccRule{nameTemplate: fields[0], attrs: map[string]string{}}
	for _, field := range fields[1:] {
		key, value, ok := strings.Cut(field, "=")
		if !ok {
			return ccRule{}, fmt.Errorf("%s: want attr=value, got %q", ccRuleDirective, field)
		}
		r.attrs[key] = value
	}
	return r, nil
}

func (r ccRule) name(base string) string {
	return strings.ReplaceAll(r.nameTemplate, "{base}", base)
}

func (tc *thriftConfig) addOptionDirective(key, value string) error {
	fields := strings.Fields(value)
	switch key {
	case optionsCommentDirective:
		if len(fields) != 2 {
			return fmt.Errorf("want # gazelle:%s <generator> <marker>, got %q", key, value)
		}
		tc.optionsComments[fields[0]] = fields[1]
	case defaultOptionsDirective:
		if len(fields) != 2 {
			return fmt.Errorf("want # gazelle:%s <generator> <option,option...>, got %q", key, value)
		}
		tc.defaultOptions[fields[0]] = splitOptions(fields[1])
	case generatorOptionDirective:
		if len(fields) != 3 {
			return fmt.Errorf("want # gazelle:%s <file base name> <generator> <option>, got %q", key, value)
		}
		if tc.extraOptions[fields[0]] == nil {
			tc.extraOptions[fields[0]] = map[string][]string{}
		}
		tc.extraOptions[fields[0]][fields[1]] = append(tc.extraOptions[fields[0]][fields[1]], fields[2])
	}
	return nil
}

func splitOptions(value string) []string {
	var options []string
	for _, option := range strings.Split(value, ",") {
		if option = strings.TrimSpace(option); option != "" {
			options = append(options, option)
		}
	}
	return options
}

func (tc *thriftConfig) generatorOptions(base string, info fileInfo) map[string][]string {
	options := map[string][]string{}
	for generator, marker := range tc.optionsComments {
		if value, ok := info.markers[marker]; ok {
			options[generator] = splitOptions(value)
		} else {
			options[generator] = tc.defaultOptions[generator]
		}
	}
	for generator, extra := range tc.extraOptions[base] {
		options[generator] = append(append([]string(nil), options[generator]...), extra...)
	}
	for generator, values := range options {
		if len(values) == 0 {
			delete(options, generator)
		}
	}
	return options
}

// ccDepsOf returns the sorted C++ libraries that thrift_cpp_include directives map the headers
// of cpp_include statements to. Headers without a directive are left out.
func (tc *thriftConfig) ccDepsOf(headers []string) []string {
	deps := map[string]bool{}
	for _, header := range headers {
		if dep, ok := tc.cppIncludes[header]; ok {
			deps[dep] = true
		}
	}
	sorted := make([]string, 0, len(deps))
	for dep := range deps {
		sorted = append(sorted, dep)
	}
	sort.Strings(sorted)
	return sorted
}

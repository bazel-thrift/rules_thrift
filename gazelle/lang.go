// Package thrift is a Gazelle language extension that generates rules_thrift targets.
package thrift

import (
	"github.com/bazelbuild/bazel-gazelle/config"
	"github.com/bazelbuild/bazel-gazelle/language"
	"github.com/bazelbuild/bazel-gazelle/rule"
)

const languageName = "thrift"

type thriftLang struct{}

// NewLanguage returns the thrift Gazelle extension.
func NewLanguage() language.Language { return &thriftLang{} }

func (*thriftLang) Name() string { return languageName }

func (*thriftLang) Kinds() map[string]rule.KindInfo {
	return map[string]rule.KindInfo{
		thriftLibraryKind: {
			MatchAttrs:     []string{"srcs"},
			NonEmptyAttrs:  map[string]bool{"srcs": true},
			MergeableAttrs: map[string]bool{"srcs": true, "strip_include_prefix": true, "aspect_hints": true, "cc_deps": true, "generator_options": true},
			ResolveAttrs:   map[string]bool{"deps": true},
		},
		ccThriftHintKind: {
			NonEmptyAttrs:  map[string]bool{"deps": true},
			MergeableAttrs: map[string]bool{"deps": true},
		},
		ccThriftLibraryKind: {
			NonEmptyAttrs:  map[string]bool{"deps": true},
			MergeableAttrs: map[string]bool{"deps": true},
		},
	}
}

func (*thriftLang) Loads() []rule.LoadInfo {
	return []rule.LoadInfo{
		{Name: "@rules_thrift//thrift:defs.bzl", Symbols: []string{thriftLibraryKind}},
		{Name: "@rules_thrift//cc:defs.bzl", Symbols: []string{ccThriftHintKind, ccThriftLibraryKind}},
	}
}

func (*thriftLang) Fix(c *config.Config, f *rule.File) {}

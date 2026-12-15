"""A rule outside rules_thrift that attaches default_cc_thrift_aspect to its deps."""

load("@rules_thrift//cc:defs.bzl", "CcThriftInfo", "default_cc_thrift_aspect")

def _thrift_archives_impl(ctx):
    return [DefaultInfo(files = depset(transitive = [dep[CcThriftInfo].archives for dep in ctx.attr.deps]))]

thrift_archives = rule(
    implementation = _thrift_archives_impl,
    doc = "The archives that default_cc_thrift_aspect builds for deps.",
    attrs = {
        "deps": attr.label_list(aspects = [default_cc_thrift_aspect]),
    },
)

"""Stages pure-Python Apache Thrift runtime source files into the caller's package."""

def _thrift_runtime_files_impl(ctx):
    outs = []
    marker = "/py_runtime/"
    for src in ctx.files.srcs:
        idx = src.path.find(marker)
        if idx < 0:
            fail("expected %s under py_runtime/" % src.path)
        rel = src.path[idx + len(marker):]
        out = ctx.actions.declare_file("%s/%s" % (ctx.label.name, rel))
        ctx.actions.symlink(output = out, target_file = src)
        outs.append(out)
    return [DefaultInfo(files = depset(outs), runfiles = ctx.runfiles(files = outs))]

thrift_runtime_files = rule(
    implementation = _thrift_runtime_files_impl,
    attrs = {
        "srcs": attr.label_list(allow_files = True, mandatory = True),
    },
)

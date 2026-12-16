"""Symlinks shared .thrift files into a consumer package for same-repo e2e targets."""

def _local_thrift_src_impl(ctx):
    out = ctx.actions.declare_file(ctx.attr.out)
    ctx.actions.symlink(output = out, target_file = ctx.file.src)
    return [DefaultInfo(files = depset([out]))]

local_thrift_src = rule(
    implementation = _local_thrift_src_impl,
    attrs = {
        "src": attr.label(allow_single_file = [".thrift"], mandatory = True),
        "out": attr.string(mandatory = True),
    },
)

"""An executable that stands in for a compiler in analysis tests."""

def _fake_executable_impl(ctx):
    executable = ctx.actions.declare_file(ctx.label.name + ".sh")
    ctx.actions.write(executable, "#!/bin/sh\nexit 1\n", is_executable = True)
    return [DefaultInfo(executable = executable)]

fake_executable = rule(
    implementation = _fake_executable_impl,
    doc = "A script that is never run, declared as an executable for toolchain attributes.",
    executable = True,
)

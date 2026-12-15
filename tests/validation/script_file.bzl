"""Writes the include path validation script to a file, so a test can run it."""

load("//cc/private:validation.bzl", "VALIDATE_INCLUDE_PATHS")

def _validation_script_impl(ctx):
    script = ctx.actions.declare_file(ctx.label.name + ".sh")
    ctx.actions.write(script, VALIDATE_INCLUDE_PATHS)
    return [DefaultInfo(files = depset([script]))]

validation_script = rule(
    implementation = _validation_script_impl,
    doc = "The script that ThriftCcValidateIncludePaths runs, as a file.",
)

"""cc_thrift_library: C++ code for a graph of thrift_library targets."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@rules_cc//cc:find_cc_toolchain.bzl", "find_cc_toolchain", "use_cc_toolchain")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("//thrift:providers.bzl", "ThriftInfo")
load(":providers.bzl", "CcThriftHintInfo", "CcThriftInfo")

_THRIFT_TOOLCHAIN = Label("//thrift:toolchain_type")
_CC_THRIFT_TOOLCHAIN = Label("//cc:toolchain_type")
_DEFAULT_ASPECT_NAME = "cc"
_ASPECT_NAME_CHARACTERS = "abcdefghijklmnopqrstuvwxyz0123456789_"

_GeneratedHeadersInfo = provider(
    doc = "The C++ header paths generated in the closure of a thrift_library, to find two libraries that generate the same ones.",
    fields = {
        "headers": "depset[tuple[str, str]]: (header path without the _types.h-style suffix, label of the thrift_library).",
    },
)

_ThriftSourcesInfo = provider(
    doc = "The .thrift files in the closure of a thrift target, to find include paths that two files share.",
    fields = {
        "sources": "depset[tuple[str, str]]: (path of a .thrift file, label of the target whose direct_sources have it).",
    },
)

_CHECK_INCLUDE_PATHS = """
output=$1
newline='
'
tab='\t'
set -f

escape() {
    escaped=''
    rest=$1
    while :; do
        case $rest in
            *[_./-]*)
                head=${rest%%[_./-]*}
                rest=${rest#"$head"}
                case $rest in
                    _*) escaped=${escaped}${head}_u ;;
                    /*) escaped=${escaped}${head}_s ;;
                    .*) escaped=${escaped}${head}_d ;;
                    -*) escaped=${escaped}${head}_h ;;
                esac
                rest=${rest#?}
                ;;
            *)
                escaped=$escaped$rest
                break
                ;;
        esac
    done
}

check() {
    eval "previous=\\${seen_$2-}"
    if [ -z "$previous" ]; then
        eval "seen_$2=\\$source\\$tab\\$owner"
    else
        report "$1"
    fi
}

check_other() {
    case $others in
        *"$newline$1$tab"*)
            previous=${others#*"$newline$1$tab"}
            previous=${previous%%"$newline"*}
            report "$1"
            ;;
        *) others="$others$1$tab$source$tab$owner$newline" ;;
    esac
}

report() {
    previous_source=${previous%%"$tab"*}
    if [ "$previous_source" != "$source" ]; then
        printf 'include path %s names %s of %s and %s of %s, under two include roots. thrift uses the first -I that has it, so give the files different paths under their include roots.\\n' "$1" "$previous_source" "${previous#*"$tab"}" "$source" "$owner" >&2
        status=1
    fi
}

check_ancestors() {
    escape "$source"
    escaped_source=$escaped
    if [ -n "$repository_root" ]; then
        check "$source" "$escaped_source"
    fi
    directory=$source
    escaped_directory=$escaped_source
    while :; do
        case $directory in
            */*) ;;
            *) break ;;
        esac
        directory=${directory%/*}
        escaped_directory=${escaped_directory%_s*}
        eval "is_root=\\${root_$escaped_directory-}"
        if [ -n "$is_root" ]; then
            check "${source#"$directory"/}" "${escaped_source#"$escaped_directory"_s}"
        fi
    done
}

check_all_roots() {
    IFS=$newline
    for root in $roots; do
        case $root in
            .) check_other "$source" ;;
            *)
                case $source in
                    "$root"/*) check_other "${source#"$root"/}" ;;
                esac
                ;;
        esac
    done
    unset IFS
}

roots=''
repository_root=''
others=$newline
status=0
state=roots
while IFS= read -r line; do
    case $state in
        roots)
            if [ "$line" = --sources ]; then
                state=source
                continue
            fi
            roots=$roots$line$newline
            case $line in
                .) repository_root=1 ;;
                *[!A-Za-z0-9_./-]*) ;;
                *)
                    escape "$line"
                    eval "root_$escaped=1"
                    ;;
            esac
            continue
            ;;
        source)
            source=$line
            state=owner
            continue
            ;;
    esac
    owner=$line
    state=source
    case $source in
        *[!A-Za-z0-9_./-]*) check_all_roots ;;
        *) check_ancestors ;;
    esac
done < "$2"
if [ "$state" != source ]; then
    printf '%s is not a parameter file of include roots, --sources and source and owner pairs\\n' "$2" >&2
    exit 1
fi
if [ "$status" -ne 0 ]; then
    exit 1
fi
: > "$output"
"""

def _source_args(source):
    return [source[0], source[1]]

def aspect_name_error(name):
    """Returns why name cannot name a cc_thrift_aspect, or "" when it can.

    Args:
        name: the name passed to cc_thrift_aspect.

    Returns:
        An error message, or "".
    """
    if not name or name.strip(_ASPECT_NAME_CHARACTERS):
        return "cc_thrift_aspect name %r must match [a-z0-9_]+" % name
    if name == _DEFAULT_ASPECT_NAME:
        return "cc_thrift_aspect name %r is reserved for default_cc_thrift_aspect" % name
    return ""

def _output_dir(ctx):
    return "_cc_thrift_" + ctx.attr._aspect_name

def _header_prefix(info, src):
    src_dir = paths.dirname(src.path)
    if info.include_root == ".":
        return src_dir
    if src_dir == info.include_root:
        return ""
    return paths.relativize(src_dir, info.include_root)

def _generate(ctx, thrift, cc_thrift, info, src):
    header_prefix = _header_prefix(info, src)
    include_relative = paths.join(header_prefix, cc_thrift.output_dir)
    gen_root = "%s/%s/%s/gen" % (_output_dir(ctx), ctx.label.name, paths.replace_extension(src.basename, ""))
    out_tree = ctx.actions.declare_directory(paths.join(gen_root, include_relative))
    include_dir = out_tree.path[:-len(include_relative) - 1] if include_relative else out_tree.path

    options = cc_thrift.generator_options + info.generator_options.get(cc_thrift.generator, [])
    if cc_thrift.include_prefix_option:
        options = options + [cc_thrift.include_prefix_option.format(prefix = header_prefix or ".")]
    args = ctx.actions.args()
    args.add_all(thrift.compiler_flags)
    args.add("--gen", "%s:%s" % (cc_thrift.generator, ",".join(options)) if options else cc_thrift.generator)
    args.add_all(info.transitive_include_roots, before_each = "-I")
    args.add("-out", out_tree.path)
    args.add(src)

    ctx.actions.run(
        executable = thrift.compiler,
        arguments = [args],
        inputs = depset(transitive = [info.transitive_sources, thrift.data]),
        outputs = [out_tree],
        env = thrift.env,
        mnemonic = "ThriftCcGen",
        progress_message = "Generating C++ from %{label} " + src.short_path,
    )
    return struct(
        tree = out_tree,
        include_dir = include_dir,
        header_stem = paths.join(include_relative, paths.replace_extension(src.basename, "")),
    )

def _thrift_deps(target, ctx):
    deps = getattr(ctx.rule.attr, "deps", [])
    if type(deps) != "list":
        fail("%s (%s): a target that provides ThriftInfo must name its thrift deps in a list attribute called deps, got %s" % (
            target.label,
            ctx.rule.kind,
            type(deps),
        ))
    thrift_deps = []
    for dep in deps:
        if CcThriftInfo in dep:
            thrift_deps.append(dep)
        elif ThriftInfo in dep:
            fail("%s provides ThriftInfo but the C++ aspect did not visit it: its rule must declare provides = [ThriftInfo]" % dep.label)
    return thrift_deps

def _hint_cc_infos(ctx):
    return [hint[CcThriftHintInfo].cc_info for hint in ctx.rule.attr.aspect_hints if CcThriftHintInfo in hint]

def _validate_include_paths(ctx, info, sources):
    output = ctx.actions.declare_file("%s/%s.include_paths" % (_output_dir(ctx), ctx.label.name))
    output_arg = ctx.actions.args()
    output_arg.add(output)
    args = ctx.actions.args()
    args.use_param_file("%s", use_always = True)
    args.set_param_file_format("multiline")
    args.add_all(info.transitive_include_roots)
    args.add("--sources")
    args.add_all(sources, map_each = _source_args)
    ctx.actions.run_shell(
        command = _CHECK_INCLUDE_PATHS,
        arguments = [output_arg, args],
        outputs = [output],
        mnemonic = "ThriftCcValidateIncludePaths",
        progress_message = "Checking include paths of %{label}",
    )
    return output

def _cc_thrift_aspect_impl(target, ctx):
    info = target[ThriftInfo]
    thrift_deps = _thrift_deps(target, ctx)
    thrift = ctx.toolchains[ctx.attr._thrift_toolchain_type.label].thrift
    cc_thrift = ctx.toolchains[ctx.attr._cc_thrift_toolchain_type.label].cc_thrift

    generated = [_generate(ctx, thrift, cc_thrift, info, src) for src in info.direct_sources]
    deps = (
        [dep[CcThriftInfo].cc_info for dep in thrift_deps] +
        _hint_cc_infos(ctx) +
        [cc_thrift.runtime]
    )

    cc_toolchain = find_cc_toolchain(ctx)
    feature_configuration = cc_common.configure_features(
        ctx = ctx,
        cc_toolchain = cc_toolchain,
        requested_features = ctx.features,
        unsupported_features = ctx.disabled_features,
    )
    compilation_context, compilation_outputs = cc_common.compile(
        name = "%s/%s" % (_output_dir(ctx), ctx.label.name),
        actions = ctx.actions,
        feature_configuration = feature_configuration,
        cc_toolchain = cc_toolchain,
        srcs = [output.tree for output in generated],
        public_hdrs = [output.tree for output in generated],
        system_includes = [output.include_dir for output in generated],
        user_compile_flags = ctx.fragments.cpp.cxxopts + cc_thrift.copts,
        compilation_contexts = [dep.compilation_context for dep in deps],
    )
    linking_context, linking_outputs = cc_common.create_linking_context_from_compilation_outputs(
        name = "%s/%s" % (_output_dir(ctx), ctx.label.name),
        actions = ctx.actions,
        feature_configuration = feature_configuration,
        cc_toolchain = cc_toolchain,
        compilation_outputs = compilation_outputs,
        linking_contexts = [dep.linking_context for dep in deps],
        disallow_dynamic_library = True,
    )
    library = linking_outputs.library_to_link
    sources = depset(
        [(src.path, str(target.label)) for src in info.direct_sources],
        transitive = [dep[_ThriftSourcesInfo].sources for dep in thrift_deps],
    )
    headers = _GeneratedHeadersInfo(headers = depset(
        [(output.header_stem, str(ctx.label)) for output in generated],
        transitive = [dep[_GeneratedHeadersInfo].headers for dep in thrift_deps],
    ))
    validation = _validate_include_paths(ctx, info, sources)
    return [headers, _ThriftSourcesInfo(sources = sources), OutputGroupInfo(_validation = depset([validation])), CcThriftInfo(
        cc_info = CcInfo(
            compilation_context = compilation_context,
            linking_context = linking_context,
        ),
        archives = depset([archive for archive in [library.static_library, library.pic_static_library] if archive]),
        generated_sources = depset(
            [output.tree for output in generated],
            transitive = [dep[CcThriftInfo].generated_sources for dep in thrift_deps],
        ),
    )]

def _cc_thrift_aspect(name, thrift_toolchain_type, cc_thrift_toolchain_type):
    return aspect(
        implementation = _cc_thrift_aspect_impl,
        attr_aspects = ["deps"],
        attrs = {
            "_aspect_name": attr.string(default = name),
            "_cc_thrift_toolchain_type": attr.label(default = cc_thrift_toolchain_type),
            "_thrift_toolchain_type": attr.label(default = thrift_toolchain_type),
        },
        required_providers = [ThriftInfo],
        provides = [CcThriftInfo],
        toolchains = [str(thrift_toolchain_type), str(cc_thrift_toolchain_type)] + use_cc_toolchain(),
        fragments = ["cpp"],
    )

def cc_thrift_aspect(name, thrift_toolchain_type = _THRIFT_TOOLCHAIN, cc_thrift_toolchain_type = _CC_THRIFT_TOOLCHAIN):
    """Returns an aspect that generates C++ with the toolchains of the given types.

    Assign the result to a global in a .bzl file and pass it to cc_thrift_library_rule.
    Each aspect is a variant: it generates into _cc_thrift_<name> in each package, so one build
    can use several thrift compilers. Two aspects with the same name declare the same outputs,
    and Bazel reports conflicting actions.

    Args:
        name: the name of the variant, matching [a-z0-9_]+. "cc" is reserved for
            default_cc_thrift_aspect.
        thrift_toolchain_type: the toolchain type of the thrift compiler.
        cc_thrift_toolchain_type: the toolchain type of the C++ generator and runtime.

    Returns:
        An aspect.
    """
    error = aspect_name_error(name)
    if error:
        fail(error)
    return _cc_thrift_aspect(name, thrift_toolchain_type, cc_thrift_toolchain_type)

def _fail_on_shared_header_paths(deps):
    owners = {}
    for stem, owner in depset(transitive = [dep[_GeneratedHeadersInfo].headers for dep in deps]).to_list():
        first = owners.setdefault(stem, owner)
        if first != owner:
            fail("%s and %s both generate the C++ headers %s_*.h, so an include of one can resolve to the other. Give their .thrift files different paths under their include roots." % (
                min(first, owner),
                max(first, owner),
                stem,
            ))

def _cc_thrift_library_impl(ctx):
    _fail_on_shared_header_paths(ctx.attr.deps)
    cc_info = cc_common.merge_cc_infos(direct_cc_infos = [dep[CcThriftInfo].cc_info for dep in ctx.attr.deps])
    return [
        DefaultInfo(files = depset(transitive = [dep[CcThriftInfo].archives for dep in ctx.attr.deps])),
        OutputGroupInfo(thrift_generated_sources = depset(transitive = [dep[CcThriftInfo].generated_sources for dep in ctx.attr.deps])),
        cc_info,
    ]

def cc_thrift_library_rule(aspect):
    """Returns a cc_thrift_library rule that generates C++ through the given aspect.

    Args:
        aspect: an aspect from cc_thrift_aspect.

    Returns:
        A rule.
    """
    return rule(
        implementation = _cc_thrift_library_impl,
        doc = """The C++ code for thrift_library targets.

Code is generated and compiled once per thrift_library in the graph, so two targets of the same
rule that reach the same thrift_library share its objects. Headers are included as
<prefix>/<output_dir of the toolchain>/<file>. The prefix is the directory of the .thrift file
relative to its include root, so it matches the paths that `include` statements use; a file at
its include root has no prefix. With the default include root, the repository root, the prefix
is the package, for example #include "schemas/gen-cpp2/ads_types.h". Two libraries in the deps
of one cc_thrift_library must not generate the same header paths.
""",
        attrs = {
            "deps": attr.label_list(
                providers = [ThriftInfo],
                aspects = [aspect],
                mandatory = True,
                allow_empty = False,
                doc = "The thrift_library targets to generate C++ for.",
            ),
        },
        provides = [CcInfo],
    )

default_cc_thrift_aspect = _cc_thrift_aspect(_DEFAULT_ASPECT_NAME, _THRIFT_TOOLCHAIN, _CC_THRIFT_TOOLCHAIN)

cc_thrift_library = cc_thrift_library_rule(default_cc_thrift_aspect)

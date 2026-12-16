# Gazelle extension for rules_thrift

Generates a `thrift_library` for each `.thrift` file of a package, resolves its `deps` from the
`include` lines, and, when directives ask for them, a `cc_thrift_hint` and `cc_thrift_library`
targets.

The extension is the module `gazelle_rules_thrift`, which is not in the BCR yet. It ships in
the archive of each [release](https://github.com/bazel-thrift/rules_thrift/releases), whose notes
give the `archive_override` with the integrity of that archive:

```starlark
bazel_dep(name = "gazelle_rules_thrift", dev_dependency = True)

archive_override(
    module_name = "gazelle_rules_thrift",
    integrity = "sha256-...",
    strip_prefix = "rules_thrift-<version>/gazelle",
    urls = ["https://github.com/bazel-thrift/rules_thrift/releases/download/v<version>/rules_thrift-v<version>.tar.gz"],
)
```

Then add it to a `gazelle_binary`:

```starlark
load("@gazelle//:def.bzl", "gazelle_binary")

gazelle_binary(
    name = "gazelle_bin",
    languages = ["@gazelle_rules_thrift//:gazelle"],
)
```

## What it generates

- One `thrift_library` per `.thrift` file, named `<base>_thrift` by default. Two files with the
  same base name in one package: the second is skipped, with a log line.
- `deps` from the `include` lines. An include is looked up next to the including file, then
  under each `thrift_include_root`, then as a path from the repository root. One that matches
  no `thrift_library`, or more than one, is logged and left for you to add by hand.
- Without a `thrift_include_root` that contains it, a file's include root is its own directory,
  so the library gets `strip_include_prefix = "."`. This is not the default of the rule, which
  is the repository root: `# gazelle:thrift_include_root .` in the root `BUILD` file gives that.
- A `cc_thrift_hint` called `<library>_cc_hint` when the file has a `cpp_include` that
  `thrift_cpp_include` maps to a C++ library, and `":<library>_cc_hint"` in the library's
  `aspect_hints`.
- A `cc_thrift_hint` called `cc_thrift_include_prefix` with `thrift_cc_include_prefix`, and
  `":cc_thrift_include_prefix"` in the `aspect_hints` of every library of the package.
- One `cc_thrift_library` per `thrift_cc_rule` directive. There are none by default.

## Directives

| Directive | Meaning |
|---|---|
| `thrift_library_name <template>` | Name of the `thrift_library`; must contain `{base}`. Default `{base}_thrift`. |
| `thrift_include_root <dir>` | Repeatable and inherited. A directory that includes are relative to: relative to the package, or from the repository root with a leading `/`. A file takes the first one that contains it. |
| `thrift_tree <dir>` | This package owns every `.thrift` file under `<dir>`, recursively, instead of only its own files. Not inherited. Use it with `# gazelle:exclude <dir>`. |
| `thrift_tree_exclude <pattern>` | Skips files of the tree whose base name matches the glob. Not inherited. |
| `thrift_srcs_dir <dir>` | `srcs` are `<dir>/<base>.thrift`, for files that another rule of the package writes, with `strip_include_prefix = "<dir>"`. |
| `thrift_cpp_include <header> <label>` | A `cpp_include` of `<header>` adds `<label>` to the library's hint. Headers without a directive are ignored. |
| `thrift_cc_include_prefix <path>` | One `cc_thrift_hint` named `cc_thrift_include_prefix` per package, with `include_prefix = <path>`, named in `aspect_hints` of every library there. `{package}` stands for the package path, and the empty segments it leaves in the root package are dropped: `vendor/{package}` gives `vendor` there, and `{package}` alone gives no hint. An empty value turns it off for the package and its subpackages. |
| `thrift_cc_rule <template> [attr=value...]` | One `cc_thrift_library` per library, named by the template, which may use `{base}`. `visibility` and `tags` become one-element lists, `True` and `False` booleans, anything else a string. Repeatable; a package that sets one replaces the inherited ones. |
| `thrift_visibility <label>` | Repeatable and inherited: `visibility` of the `thrift_library`. |
| `thrift_options_comment <generator> <marker>` | A `// <marker>: a,b` (or `=`) line comment in the file; the first one counts. It gives the `generator_options` of `<generator>`. |
| `thrift_default_options <generator> <a,b>` | Options for files without that comment. Needs `thrift_options_comment` for the same generator. |
| `thrift_generator_option <base> <generator> <option>` | Repeatable: appends an option for the file with that base name. |

## Rules it owns

- Gazelle removes a `thrift_library` or `cc_thrift_library` of the package that it did not
  generate in this run, hand-written ones included. Put `# keep` on the line before a rule to
  keep it.
- A `cc_thrift_hint` whose name ends in `_cc_hint`, or that is called `cc_thrift_include_prefix`,
  is Gazelle's: if Gazelle does not generate it, it is removed, even when written by hand. Name
  your own hints any other way.
- In `aspect_hints`, Gazelle adds or removes only its own `<library>_cc_hint` and
  `cc_thrift_include_prefix` and keeps every other entry, in its order: the attribute is shared
  with other aspects.
- An `aspect_hints` that is not a plain list, such as a `select`, is left as it is. When the
  library needs its hints, the log names each label to add by hand: `Add ":<library>_cc_hint" to
  it by hand`, and `Add ":cc_thrift_include_prefix" to it by hand` with `thrift_cc_include_prefix`.
- With `# gazelle:map_kind`, Gazelle finds and updates its rules under the mapped kind. When
  several kinds map to the same wrapper, for example `thrift_library` and `cc_thrift_library`,
  or a kind of another language, Gazelle cannot tell which rules of that kind are its own: it
  does not remove the ones it no longer generates, and does not log them. Remove those by hand.

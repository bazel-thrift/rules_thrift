"""Pure merge logic for the Bzlmod python.bind extension."""

def resolve_bindings(module_entries):
    """Validates and merges python.bind entries across modules.

    Identical configurations for the same repository name are shared across modules.
    Conflicting configurations for the same repository name fail naming both modules,
    and duplicate bindings for the same name within a single module fail.

    Args:
        module_entries: list of (module_name, list_of_tag_structs) pairs where each
            tag struct has name, py_library_bzl, py_library_symbol, runtime,
            pyi_srcs_attr, and type_deps_attr.

    Returns:
        dict mapping repo_name to its validated config struct.
    """
    bindings = {}
    owners = {}
    for mod_name, tags in module_entries:
        seen_in_mod = {}
        for tag in tags:
            if not tag.name:
                fail("Module %s passed an empty name to python.bind." % mod_name)
            if tag.name in seen_in_mod:
                fail("Module %s calls python.bind(name = %r) more than once." % (mod_name, tag.name))
            seen_in_mod[tag.name] = True
            if not tag.py_library_symbol:
                fail("Module %s passed an empty py_library_symbol to python.bind(name = %r)." % (mod_name, tag.name))
            if tag.type_deps_attr and not tag.pyi_srcs_attr:
                fail("Module %s passed an empty pyi_srcs_attr while type_deps_attr = %r in python.bind(name = %r)." % (mod_name, tag.type_deps_attr, tag.name))
            cfg = struct(
                py_library_bzl = tag.py_library_bzl,
                py_library_symbol = tag.py_library_symbol,
                runtime = list(tag.runtime),
                pyi_srcs_attr = tag.pyi_srcs_attr,
                type_deps_attr = tag.type_deps_attr,
            )
            if tag.name in bindings:
                if bindings[tag.name] != cfg:
                    fail(
                        "Modules %s and %s both call python.bind(name = %r) with different configurations (%r vs %r); use distinct name values or identical configurations." % (
                            owners[tag.name],
                            mod_name,
                            tag.name,
                            bindings[tag.name],
                            cfg,
                        ),
                    )
            else:
                bindings[tag.name] = cfg
                owners[tag.name] = mod_name
    return bindings

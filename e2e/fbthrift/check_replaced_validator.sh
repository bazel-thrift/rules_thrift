#!/bin/sh
set -u
bazel_command=${BAZEL:-bazel}
replaced=--extra_toolchains=//validator:permissive_cc_toolchain
suffix=--platform_suffix=rules_thrift_validator_check
download=--remote_download_outputs=all
target=//amb:user_archives

if ! output=$($bazel_command build --build_metadata=GRAPH_WORKSPACE=rules_thrift-e2e-fbthrift "$replaced" "$suffix" "$download" "$target" 2>&1); then
  printf '%s\n%s fails with the permissive validator, so another validator ran\n' "$output" "$target"
  exit 1
fi

if ! actions=$($bazel_command aquery "$replaced" "$suffix" "$download" --output=jsonproto "deps($target)" 2>/dev/null); then
  printf 'aquery of %s failed\n' "$target"
  exit 1
fi
if ! execution_root=$($bazel_command info "$replaced" "$suffix" "$download" execution_root 2>/dev/null); then
  printf 'bazel info execution_root failed\n'
  exit 1
fi

printf '%s' "$actions" | python3 -I -c '
import json, os, sys
execution_root = sys.argv[1]
graph = json.load(sys.stdin)
paths = {}
for fragment in graph.get("pathFragments", []):
    paths[fragment["id"]] = fragment
def path(fragment_id):
    parts = []
    while fragment_id:
        fragment = paths[fragment_id]
        parts.append(fragment["label"])
        fragment_id = fragment.get("parentId", 0)
    return "/".join(reversed(parts))
artifacts = {a["id"]: path(a["pathFragmentId"]) for a in graph.get("artifacts", [])}
checks = [a for a in graph.get("actions", []) if a["mnemonic"] == "ThriftCcValidateIncludePaths"]
default_tool = [a for a in graph.get("actions", []) if any("validate_include_paths" in arg for arg in a.get("arguments", []))]
if not checks:
    sys.exit("no ThriftCcValidateIncludePaths action in the graph")
if default_tool:
    sys.exit("an action still uses the default validator: %s" % default_tool[0]["arguments"][0])
written = 0
for action in checks:
    tool = action["arguments"][0]
    if not tool.endswith("validator/permissive_validator"):
        sys.exit("a ThriftCcValidateIncludePaths action runs %s" % tool)
    for output_id in action["outputIds"]:
        output_path = os.path.join(execution_root, artifacts[output_id])
        if not os.path.exists(output_path):
            continue
        with open(output_path) as output:
            if output.read() != "permissive\n":
                sys.exit("%s was not written by the permissive validator" % artifacts[output_id])
        written += 1
if not written:
    sys.exit("no include path check wrote its output")
print("ok: %d include path checks use the permissive validator, %d ran in the build, and nothing builds the default one" % (len(checks), written))
' "$execution_root"

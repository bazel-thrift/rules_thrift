#!/usr/bin/env bash
set -o errexit -o nounset -o pipefail

tag=$1
version=${tag#v}
prefix="rules_thrift-${version}"
archive="rules_thrift-${tag}.tar.gz"
archive_url="${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY}/releases/download/${tag}/${archive}"

git archive --format=tar --prefix="${prefix}/" "${tag}" | gzip -n > "${archive}"
integrity="sha256-$(openssl dgst -sha256 -binary "${archive}" | openssl base64 -A)"

cat <<NOTES
## Using Bzlmod

Add to your \`MODULE.bazel\` file:

\`\`\`starlark
bazel_dep(name = "rules_thrift", version = "${version}")
\`\`\`

## Gazelle extension

\`gazelle_rules_thrift\` is not in the BCR yet. It is in this archive:

\`\`\`starlark
bazel_dep(name = "gazelle_rules_thrift", dev_dependency = True)

archive_override(
    module_name = "gazelle_rules_thrift",
    integrity = "${integrity}",
    strip_prefix = "${prefix}/gazelle",
    urls = ["${archive_url}"],
)
\`\`\`
NOTES

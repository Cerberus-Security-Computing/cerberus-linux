#!/bin/sh
# Fetch release artifacts from the private CerberusTools GitHub repository and
# stage them for simple-cdd's local package mirror.
#
# Artifacts are baked into the ISO at build time, so installed VMs never need
# GitHub credentials. Every downloaded artifact must match a committed SHA256
# pin; unpinned or changed artifacts fail the build closed.
set -eu
cd "$(dirname "$0")/.."

REPO="${CERBERUSTOOLS_REPO:-Cerberus-Security-Computing/CerberusTools}"
REF="${CERBERUSTOOLS_REF:-main}"
OUT="local-packages"
PINS="profiles/cerberus-tools.sha256"

for tool in curl jq base64 sha256sum awk; do
  command -v "$tool" >/dev/null 2>&1 || { echo "missing required tool: $tool" >&2; exit 1; }
done

[ -n "${GITHUB_TOKEN:-}" ] || {
  echo "GITHUB_TOKEN must be set with read access to ${REPO}" >&2
  exit 1
}
[ -r "$PINS" ] || { echo "missing pin file: ${PINS}" >&2; exit 1; }

api() {
  curl -fsSL \
    -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    "$1"
}

tree_json="$(api "https://api.github.com/repos/${REPO}/git/trees/${REF}?recursive=1")"
[ "$(printf '%s\n' "$tree_json" | jq -r '.truncated')" = "false" ] || {
  echo "ERROR: GitHub returned a truncated tree for ${REPO}@${REF}" >&2
  exit 1
}

paths="$(printf '%s\n' "$tree_json" \
  | jq -r '.tree[] | select(.type == "blob") | .path | select(test("^packages/[^/]+/dist/[^/]+[.]deb$"))' \
  | sort)"
[ -n "$paths" ] || { echo "no .deb artifacts found in ${REPO}@${REF}" >&2; exit 1; }

mkdir -p "$OUT"
# Remove stale artifacts from previous builds so removed upstream packages do
# not linger in the image.
find "$OUT" -maxdepth 1 -type f \( -name '*.deb' -o -name '*.udeb' \) -delete

sums="$OUT/SHA256SUMS"
: > "$sums.new"

for path in $paths; do
  name="$(basename "$path")"
  api "https://api.github.com/repos/${REPO}/contents/${path}?ref=${REF}" \
    | jq -r '.content' | base64 -d > "${OUT}/${name}"
  sha="$(sha256sum "${OUT}/${name}" | cut -d' ' -f1)"
  printf '%s  %s\n' "$sha" "$name" >> "$sums.new"
  echo "fetched ${name} (${sha})"
done

# Fail if any downloaded artifact is unpinned or differs from its pin, or if a
# pinned artifact is no longer present upstream.
awk '
  NR == FNR { if (NF == 2 && $1 !~ /^#/) { pinned[$2] = $1; want[$2] = 1 } next }
  { seen[$2] = 1
    if (!($2 in pinned)) { print "ERROR: unpinned artifact: " $2 > "/dev/stderr"; bad = 1; next }
    if (pinned[$2] != $1) { print "ERROR: checksum mismatch for " $2 > "/dev/stderr"; bad = 1 }
  }
  END {
    for (name in want) if (!(name in seen)) { print "ERROR: pinned artifact missing: " name > "/dev/stderr"; bad = 1 }
    exit bad ? 1 : 0
  }
' "$PINS" "$sums.new"

mv "$sums.new" "$sums"
echo "CerberusTools: staged $(wc -l < "$sums") pinned package(s) in ${OUT}"

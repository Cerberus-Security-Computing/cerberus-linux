#!/usr/bin/env bash
# Produce SHA256 checksums and detached GPG signatures for a Cerberus image.
set -euo pipefail

ISO="${1:?usage: scripts/release.sh <image.iso>}"
KEY="${CERBERUS_SIGNING_KEY:?set CERBERUS_SIGNING_KEY to your GPG key ID}"

[[ -f "${ISO}" ]] || { echo "not found: ${ISO}" >&2; exit 1; }
DIR="$(dirname "${ISO}")"
BASE="$(basename "${ISO}")"

(cd "${DIR}" && sha256sum "${BASE}" > "${BASE}.SHA256SUMS")
gpg --armor --batch --yes --detach-sign --local-user "${KEY}" \
  --output "${ISO}.SHA256SUMS.asc" "${ISO}.SHA256SUMS"
gpg --armor --batch --yes --detach-sign --local-user "${KEY}" \
  --output "${ISO}.asc" "${ISO}"

echo "Published:"
echo "  ${ISO}"
echo "  ${ISO}.asc"
echo "  ${ISO}.SHA256SUMS"
echo "  ${ISO}.SHA256SUMS.asc"
echo "Verify on another host with: gpg --verify ${ISO}.SHA256SUMS.asc && sha256sum -c ${ISO}.SHA256SUMS"

#!/usr/bin/env bash
# Run compliance scans against a running Cerberus VM.
# Scanner packages are installed temporarily and purged afterwards.
set -euo pipefail

HOST="${1:?usage: scripts/verify.sh <host> [ssh-user]}"
SSH_USER="${2:-root}"
TARGET="${SSH_USER}@${HOST}"

remote() {
  ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new "$TARGET" "$@"
}

echo "==> Installing audit scanners on ${HOST}"
remote 'export DEBIAN_FRONTEND=noninteractive; apt-get update -qq && apt-get install -y --no-install-recommends openscap-scanner ssg-base ssg-debian lynis'

echo "==> Running OpenSCAP (CIS Debian Level 2 - Server)"
SCAP_FILE="$(remote 'ls /usr/share/xml/scap/ssg/content/ssg-debian*-xccdf.xml 2>/dev/null | head -n1')"
if [[ -z "${SCAP_FILE}" ]]; then
  echo "No Debian SCAP content found on ${HOST}" >&2
  exit 1
fi
remote "mkdir -p /var/log/cerberus && oscap xccdf eval --profile cis_level2_server --results /var/log/cerberus/oscap-results.xml --report /var/log/cerberus/oscap-report.html '${SCAP_FILE}' || true"

echo "==> Running lynis"
remote 'lynis audit system --quick --no-colors > /var/log/cerberus/lynis.log 2>&1 || true'

echo "==> Removing scanner packages"
remote 'apt-get purge -y openscap-scanner ssg-base ssg-debian ssg-debderived ssg-nondebian ssg-applications lynis >/dev/null 2>&1 || true; apt-get autoremove -y >/dev/null 2>&1 || true'

echo "Reports are in /var/log/cerberus/ on ${HOST}"
echo "Fetch with: scp ${TARGET}:/var/log/cerberus/'*' ./reports/"

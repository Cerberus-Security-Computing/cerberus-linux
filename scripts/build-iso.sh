#!/bin/sh
# Build the Cerberus installer ISO. Extra arguments are passed to build-simple-cdd,
# e.g. sh scripts/build-iso.sh --serial-console --qemu
set -eu
cd "$(dirname "$0")/.."
mkdir -p build images

# Stage pinned security tools from the private CerberusTools repository.
# GITHUB_TOKEN must have read access; artifacts are baked into the ISO so
# installed VMs never need credentials.
sh scripts/fetch-cerberus-tools.sh

# Workaround for the trixie archive: no i386 installer images exist, but simple-cdd
# requests dists/<codename>/main/installer-i386/current/images/SHA256SUMS.
# An empty local stub plus ignore_missing_checksums avoids the 404.
mkdir -p tmp/mirror/dists/trixie/main/installer-i386/current/images
: > tmp/mirror/dists/trixie/main/installer-i386/current/images/SHA256SUMS

extra=""
if [ "$(id -u)" -eq 0 ]; then
  extra="--force-root"
fi

# --locale/--keyboard cover the questions asked before simple-cdd's
# default.preseed (and therefore our profile preseed) is loaded.
# Do NOT pass --profiles here: command-line values override simple-cdd.conf,
# which would drop the optional profiles (cerberus-xfce, cerberus-fastfetch)
# from the ISO.
build-simple-cdd \
  --conf simple-cdd.conf \
  --dist trixie \
  --locale en_US \
  --keyboard us \
  --force-preseed \
  $extra \
  "$@"

# simple-cdd uses a generic filename; give the finished artifact the Cerberus name.
for iso in images/*.iso; do
  [ -e "$iso" ] || continue
  [ "$iso" = "images/cerberus-1.0-amd64.iso" ] || mv -f "$iso" images/cerberus-1.0-amd64.iso
done

# Fail the build if the hardening overlay did not reach the media: without it
# the preseed late_command silently produces an unhardened system.
ISO="images/cerberus-1.0-amd64.iso"
[ -f "$ISO" ] || { echo "no ISO produced at ${ISO}" >&2; exit 1; }
if ! isoinfo -f -i "$ISO" 2>/dev/null | grep -qi '^/SIMPLE_C/OVERLAY/'; then
  echo "ERROR: configuration overlay missing from ${ISO}; hardening would not be applied" >&2
  exit 1
fi
echo "Cerberus: verified configuration overlay is present on the ISO"

#!/bin/sh
# Build the Cerberus installer ISO. Extra arguments are passed to build-simple-cdd,
# e.g. sh scripts/build-iso.sh --serial-console --qemu
set -eu
cd "$(dirname "$0")/.."
mkdir -p build images

extra=""
if [ "$(id -u)" -eq 0 ]; then
  extra="--force-root"
fi

# --locale/--keyboard cover the questions asked before simple-cdd's
# default.preseed (and therefore our profile preseed) is loaded.
exec build-simple-cdd \
  --conf simple-cdd.conf \
  --profiles cerberus \
  --dist trixie \
  --locale en_US \
  --keyboard us \
  --force-preseed \
  $extra \
  "$@"

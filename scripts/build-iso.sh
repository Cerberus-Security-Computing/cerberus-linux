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

exec build-simple-cdd \
  --conf simple-cdd.conf \
  --profiles cerberus \
  --dist trixie \
  $extra \
  "$@"

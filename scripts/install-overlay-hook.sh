#!/bin/sh
# debian-cd DISC_START_HOOK for the Cerberus installer image.
#
# Called by debian-cd as:
#   $DISC_START_HOOK $TDIR $MIRROR $DISKNUM $CDDIR "$ARCHES"
#
# simple-cdd's all_extras only copies individual files into a flat directory,
# so it cannot place the directory-shaped overlay. Put it on the media here;
# the preseed late_command copies /cdrom/simple-cdd/overlay into /target.
set -eu

CDDIR="${4:?DISC_START_HOOK called without CDDIR}"

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${REPO_DIR}/overlay"
DST="${CDDIR}/simple-cdd/overlay"

[ -d "$SRC" ] || { echo "Cerberus: missing overlay directory: $SRC" >&2; exit 1; }

mkdir -p "$DST"
cp -a "$SRC/." "$DST/"
echo "Cerberus: installed configuration overlay into ${DST}"

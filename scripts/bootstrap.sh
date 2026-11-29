#!/bin/sh
# Install build and audit tooling on a Debian host (run with sudo).
set -eu
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
  simple-cdd \
  debian-cd \
  xorriso \
  genisoimage \
  reprepro \
  qemu-utils \
  qemu-system-x86 \
  ansible-core \
  git \
  curl \
  jq \
  gnupg \
  ca-certificates \
  whois
printf '\nCerberus build dependencies installed.\n'

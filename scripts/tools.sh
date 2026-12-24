#!/bin/sh
# Installs what scripts/build.sh needs, in an ubuntu:26.04 container
set -eu
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends apt-utils createrepo-c dpkg-dev gnupg libarchive-tools makepkg minisign pacman-package-manager python3 rpm zstd > /dev/null

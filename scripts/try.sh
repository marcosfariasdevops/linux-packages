#!/bin/sh
# Adds the repository as the page tells people to and installs the apps from it, as root in a bare container of the distro, with
# the built site served at TRY_URL: the files that are tried are the ones that get published, only the address in the .repo and
# .sources files is changed. NO_INSTALL=1 stops after the repository's own checks (for a machine that cannot reach the distro's
# mirrors): the signed metadata is read and the packages are downloaded and checked.
# TRY_URL=<url> sh scripts/try.sh fedora|debian|ubuntu|arch
set -eu
. ./packages.conf
shared="kanata-gui-common usbguard-gui-common usbguard-gui-helper"
# why: USBGuard GUI has no aarch64 packages
only=.
[ "$(uname -m)" = x86_64 ] || { only=^kanata-gui; shared=kanata-gui-common; }
get() { # <file on the site> <destination>
  # why: Debian's and Ubuntu's images have no curl, and apt brings a downloader of its own
  if command -v curl > /dev/null; then curl -fsSo "$2" "$TRY_URL/$1"; else /usr/lib/apt/apt-helper download-file "$TRY_URL/$1" "$2" > /dev/null; fi
  case $1 in *.repo | *.sources) grep -qF "$BASE_URL" "$2" && sed -i "s|$BASE_URL|$TRY_URL|g" "$2" ;; esac
}
get packages.txt /tmp/packages.txt
packages=$(grep "$only" /tmp/packages.txt | tr '\n' ' ')
[ -n "$packages" ] || { echo "the site lists no package" >&2; exit 1; }
# why: package names, split on purpose, all through this script
# shellcheck disable=SC2086
case $1 in
  fedora)
    get "$REPO_NAME.repo" "/etc/yum.repos.d/$REPO_NAME.repo"
    if [ -n "${NO_INSTALL:-}" ]; then
      dnf -y --repo "$REPO_NAME" makecache
      dnf -y --repo "$REPO_NAME" download --destdir /tmp/rpms $packages $shared
      rpm --import "$TRY_URL/key.asc"
      rpmkeys --checksig --define '_pkgverify_level all' /tmp/rpms/*.rpm
    else
      dnf -y install $packages
      rpm -q $packages $shared
    fi ;;
  debian | ubuntu)
    export DEBIAN_FRONTEND=noninteractive
    # shellcheck disable=SC1091
    . /etc/os-release
    install -d /etc/apt/keyrings
    get "key.asc" "/etc/apt/keyrings/$REPO_NAME.asc"
    get "$REPO_NAME-$VERSION_CODENAME.sources" "/etc/apt/sources.list.d/$REPO_NAME.sources"
    apt-get update -o APT::Update::Error-Mode=any
    if [ -n "${NO_INSTALL:-}" ]; then
      cd /tmp && apt-get download $packages $shared
    else
      apt-get install -y $packages
      dpkg-query -W $packages $shared
    fi ;;
  arch)
    pacman-key --init
    get "key.asc" "/tmp/key.asc"
    pacman-key --add /tmp/key.asc
    pacman-key --lsign-key "$(gpg --show-keys --with-colons /tmp/key.asc | awk -F: '$1 == "fpr" { print $10; exit }')"
    if [ -n "${NO_INSTALL:-}" ]; then
      printf '[options]\nArchitecture = auto\nSigLevel = Required DatabaseOptional\n' > /etc/pacman.conf
    fi
    printf '\n[%s]\nSigLevel = Required\nServer = %s/arch/x86_64\n' "$REPO_NAME" "$TRY_URL" >> /etc/pacman.conf
    if [ -n "${NO_INSTALL:-}" ]; then
      pacman -Sy
      pacman -Swdd --noconfirm $packages $shared
    else
      pacman -Syu --noconfirm $packages
      pacman -Q $packages $shared
    fi ;;
  *) echo "unknown distro $1" >&2; exit 1 ;;
esac
echo "$1: ok"

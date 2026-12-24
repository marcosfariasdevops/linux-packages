#!/bin/sh
# Makes the site from the releases scripts/fetch.sh downloaded: verifies them, then builds and signs the dnf, apt and pacman
# repositories and the page. Runs in the ubuntu image of the workflow (scripts/tools.sh installs what it needs).
# The key is SIGNING_KEY, an armored OpenPGP secret key without a passphrase. Without it, and only with --test-key, a key is made
# for the run.
# SIGNING_KEY=<key> [BASE_URL=<url>] [SITE_ID=<id>] sh scripts/build.sh [--test-key] <work> <public>, where <public> is a new directory
set -eu
url=${BASE_URL:-}
. ./packages.conf
[ -z "$url" ] || BASE_URL=$url
test_key=
[ "$1" != --test-key ] || { test_key=1; shift; }
work=$(cd "$1" && pwd)
mkdir "$2"
out=$(cd "$2" && pwd)
root=$PWD

# --- the key, in a keyring of its own that goes away with the script
GNUPGHOME=$(mktemp -d)
export GNUPGHOME
# why: rpmsign warns once per package without it
export GPG_TTY=/dev/null
trap 'gpgconf --kill all 2>/dev/null || true; rm -rf "${GNUPGHOME:?}"' EXIT
if [ -n "${SIGNING_KEY:-}" ]; then
  printf '%s\n' "$SIGNING_KEY" | gpg --batch -q --import
elif [ -n "$test_key" ]; then
  gpg --batch -q --passphrase '' --quick-generate-key "Test packages (not for use)" rsa3072 sign never
else
  echo "SIGNING_KEY is not set: the repository is never published unsigned" >&2
  exit 1
fi
unset SIGNING_KEY
fpr=$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1 == "fpr" { print $10; exit }')
[ -n "$fpr" ] || { echo "SIGNING_KEY holds no secret key" >&2; exit 1; }
gpg --batch --armor --export "$fpr" > "$out/key.asc"
sign() { gpg --batch --yes -q --local-user "$fpr" --digest-algo SHA512 "$@"; }

# --- the packages, verified
for dir in "$work"/*/*/; do
  app=$(basename "$(dirname "$dir")")
  key=
  [ ! -f "keys/$app.pub" ] || key=$root/keys/$app.pub
  sh scripts/verify.sh "${dir%/}" "$key"
done

# --- dnf: rpm/fedora/<release>/<arch>/, each package signed and the metadata signed
for f in "$work"/*/*/*.rpm; do
  release=$(rpm -qp --nosignature --qf '%{RELEASE}' "$f" | sed -n 's/.*\.fc\([0-9][0-9]*\)$/\1/p')
  arch=$(rpm -qp --nosignature --qf '%{ARCH}' "$f")
  [ -n "$release" ] || { echo "$f: no Fedora release in its name" >&2; exit 1; }
  case $arch in noarch) arches="x86_64 aarch64" ;; x86_64 | aarch64) arches=$arch ;; *) echo "$f: unknown architecture $arch" >&2; exit 1 ;; esac
  for a in $arches; do
    mkdir -p "$out/rpm/fedora/$release/$a"
    cp "$f" "$out/rpm/fedora/$release/$a/"
  done
done
find "$out/rpm" -name '*.rpm' -exec rpmsign --addsign --define "_gpg_name $fpr" --define "_openpgp_sign_id $fpr" {} + > /dev/null
for dir in "$out"/rpm/fedora/*/*/; do
  createrepo_c -q "$dir"
  sign --armor --detach-sign --output "$dir/repodata/repomd.xml.asc" "$dir/repodata/repomd.xml"
done
cat > "$out/$REPO_NAME.repo" <<REPO
[$REPO_NAME]
name=Marcos Farias's apps
baseurl=$BASE_URL/rpm/fedora/\$releasever/\$basearch/
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$BASE_URL/key.asc
skip_if_unavailable=1
REPO

# --- apt: one suite per distro release, each with its own pool because the versions are the same in both
apt_suite() { # <the distro in the file names> <codename> <distro's name>
  mkdir -p "$out/apt/pool/$2"
  cp "$work"/*/*/*_"$1"_*.deb "$out/apt/pool/$2/"
  for a in amd64 arm64; do
    index=dists/$2/main/binary-$a
    mkdir -p "$out/apt/$index"
    (cd "$out/apt" && dpkg-scanpackages --multiversion --arch "$a" "pool/$2" 2>/dev/null > "$index/Packages")
    gzip -9nk "$out/apt/$index/Packages"
    # why: GitHub Pages caches each file for some minutes, so a new Release can meet an old Packages; apt asks for these by checksum
    mkdir -p "$out/apt/$index/by-hash/SHA256"
    for f in Packages Packages.gz; do
      cp "$out/apt/$index/$f" "$out/apt/$index/by-hash/SHA256/$(sha256sum "$out/apt/$index/$f" | cut -d ' ' -f 1)"
    done
  done
  (cd "$out/apt" && apt-ftparchive -o "APT::FTPArchive::Release::Origin=$REPO_NAME" -o "APT::FTPArchive::Release::Label=$REPO_NAME" \
    -o "APT::FTPArchive::Release::Suite=$2" -o "APT::FTPArchive::Release::Codename=$2" \
    -o APT::FTPArchive::Release::Acquire-By-Hash=yes -o "APT::FTPArchive::Release::Architectures=amd64 arm64" -o "APT::FTPArchive::Release::Components=main" \
    -o "APT::FTPArchive::Release::Description=Marcos Farias's apps for $3" release "dists/$2" > "$GNUPGHOME/Release")
  mv "$GNUPGHOME/Release" "$out/apt/dists/$2/Release"
  sign --clearsign --output "$out/apt/dists/$2/InRelease" "$out/apt/dists/$2/Release"
  sign --armor --detach-sign --output "$out/apt/dists/$2/Release.gpg" "$out/apt/dists/$2/Release"
  cat > "$out/$REPO_NAME-$2.sources" <<SOURCES
Types: deb
URIs: $BASE_URL/apt
Suites: $2
Components: main
Signed-By: /etc/apt/keyrings/$REPO_NAME.asc
SOURCES
}
apt_suite debian13 trixie "Debian 13"
apt_suite ubuntu26.04 resolute "Ubuntu 26.04"

# --- pacman: every package signed beside its file, the newest release of each app in the database
arch=$out/arch/x86_64
mkdir -p "$arch"
cp "$work"/*/*/*.pkg.tar.zst "$arch/"
for f in "$arch"/*.pkg.tar.zst; do sign --detach-sign --output "$f.sig" "$f"; done
# why: made in the keyring's directory, because repo-add leaves symbolic links, which a static host may not follow
db=$GNUPGHOME/db
mkdir "$db"
for f in "$work"/*/1-*/*.pkg.tar.zst; do printf '%s\0' "$arch/$(basename "$f")"; done |
  xargs -0 repo-add -q --sign --key "$fpr" "$db/$REPO_NAME.db.tar.gz" > /dev/null
for n in db files; do
  cp "$db/$REPO_NAME.$n.tar.gz" "$arch/$REPO_NAME.$n"
  cp "$db/$REPO_NAME.$n.tar.gz.sig" "$arch/$REPO_NAME.$n.sig"
done

# --- the page, and the id the workflow compares to know whether anything changed
pretty=$(printf %s "$fpr" | sed 's/..../& /g; s/ $//')
newest() { awk -v a="$1" '$1 == a { print substr($2, 2); exit }' "$work/releases"; }
# why: the frontends differ between releases (Kanata GUI had no GNOME package at first), so the page lists the newest one's
# and scripts/try.sh installs what packages.txt lists
frontends() { find "$work/$1"/1-* -name '*_debian13_amd64.deb' -exec basename {} \; | sed -n 's/^\(.*-\(kde\|gnome\)\)_.*/\1/p' | sort; }
for app in $APPS; do frontends "$app"; done > "$out/packages.txt"
cells() { frontends "$1" | sed 's|.*|<code>&</code>|' | paste -sd ' '; }
sed -e "s|@KANATA_PACKAGES@|$(cells kanata-gui)|" -e "s|@USBGUARD_PACKAGES@|$(cells usbguard-gui)|" -e "s|@BASE_URL@|$BASE_URL|g" -e "s|@REPO_NAME@|$REPO_NAME|g" -e "s|@FINGERPRINT@|$pretty|g" -e "s|@KEY_ID@|$fpr|g" \
  -e "s|@KANATA_VERSION@|$(newest kanata-gui)|g" -e "s|@USBGUARD_VERSION@|$(newest usbguard-gui)|g" site/index.html > "$out/index.html"
printf '%s\n' "${SITE_ID:-local}" > "$out/site-id"
# why: GitHub Pages limits a site to 1 GB
size=$(du -sm "$out" | cut -f 1)
[ "$size" -lt 900 ] || { echo "the site is ${size} MB, too close to the 1 GB of GitHub Pages: lower KEEP" >&2; exit 1; }
echo "built ${size} MB, signed by $fpr"

#!/bin/sh
# Makes the key that signs the package repository, once, on the owner's computer: stores it as the repository's SIGNING_KEY secret
# and writes a copy to a file to put away safely. Needs gpg and gh, logged in.
# Never run it again after people have added the repository: their computers trust the first key, and refuse packages signed by
# another. If the secret is ever lost, set it from the copy: gh secret set SIGNING_KEY -R <repository> < <copy>
# sh scripts/new-key.sh [<file for the copy>]
set -eu
umask 077
copy=${1:-$HOME/linux-packages-signing-key.asc}
. ./packages.conf
repo=$OWNER/linux-packages
[ ! -e "$copy" ] || { echo "$copy is already there: a key was made before" >&2; exit 1; }
secrets=$(gh secret list -R "$repo") || { echo "gh cannot read $repo: run gh auth login first" >&2; exit 1; }
if printf '%s\n' "$secrets" | grep -q '^SIGNING_KEY[[:space:]]'; then echo "$repo already has a SIGNING_KEY" >&2; exit 1; fi
GNUPGHOME=$(mktemp -d)
export GNUPGHOME
trap 'gpgconf --kill all 2>/dev/null || true; rm -rf "${GNUPGHOME:?}"' EXIT
# why: RSA because every supported dnf, apt and pacman reads it; no passphrase because the workflow signs with nobody there; no
# expiry because an expired key would stop everyone's updates
gpg --batch -q --passphrase '' --quick-generate-key "Marcos Farias (Linux packages) <contact@marcosfarias.dev>" rsa4096 sign never
gpg --batch --armor --export-secret-keys > "$copy"
gh secret set SIGNING_KEY -R "$repo" < "$copy"
echo
echo "Stored as the secret SIGNING_KEY of $repo. Its fingerprint:"
gpg --batch --with-colons --list-keys | awk -F: '$1 == "fpr" { print $10; exit }'
echo "Now move $copy to a password manager or an offline disk, and delete it from here."

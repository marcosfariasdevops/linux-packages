#!/bin/sh
# Checks the files of one release against its SHA256SUMS and gives each its real name back: GitHub stores a file with each character
# outside [A-Za-z0-9._+-] made a dot, so 0.1.0~alpha.3 arrives as 0.1.0.alpha.3. A package SHA256SUMS does not name fails.
# With <minisign-key> the sums themselves must carry that key's signature.
# sh scripts/verify.sh <dir> [<minisign-key>]
set -eu
dir=$1 key=${2:-}
[ -z "$key" ] || minisign -Vqm "$dir/SHA256SUMS" -x "$dir/SHA256SUMS.sig" -p "$key" || { echo "$dir: SHA256SUMS has no valid signature of $key" >&2; exit 1; }
found=0
for f in "$dir"/*.rpm "$dir"/*.deb "$dir"/*.pkg.tar.zst; do
  [ -f "$f" ] || continue
  name=$(basename "$f")
  sum=$(sha256sum "$f" | cut -d ' ' -f 1)
  real=$(awk -v s="$sum" -v n="$name" '$1 == s { r = $2; sub(/^[*]/, "", r); g = r; gsub(/[^A-Za-z0-9._+-]/, ".", g); if (r == n || g == n) { print r; exit } }' "$dir/SHA256SUMS")
  # why: the name comes from a file and goes into a path
  case $real in '' | */* | .*) echo "$dir: $name is not in SHA256SUMS, or its checksum is wrong" >&2; exit 1 ;; esac
  [ "$real" = "$name" ] || mv "$f" "$dir/$real"
  found=$((found + 1))
done
[ "$found" -gt 0 ] || { echo "$dir: no package" >&2; exit 1; }
echo "verified $found packages in $dir${key:+ (signed sums)}"

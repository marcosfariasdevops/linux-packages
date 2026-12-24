#!/bin/sh
# Downloads the releases the site is made of into <work>/<app>/<n>-<tag>/ (n is 1 for the newest) and writes <work>/releases, one
# "<app> <tag>" per line. Needs gh, with GH_TOKEN or a login. With --list it writes only <work>/releases.
# A stable release always wins: while an app has none, its newest pre-releases are taken, and from its first stable release on
# pre-releases are left out, so nobody on a stable version is moved to an alpha.
# sh scripts/fetch.sh [--list] <work>, where <work> is a new directory
set -eu
. ./packages.conf
list=
[ "$1" != --list ] || { list=1; shift; }
work=$1
mkdir "$work"
for app in $APPS; do
  json=$(gh api "repos/$OWNER/$app/releases?per_page=50")
  picked=$(printf %s "$json" | jq -c --argjson keep "$KEEP" '
    map(select(.draft | not) | select(any(.assets[]; .name == "SHA256SUMS")))
    | (map(select(.prerelease | not)) | if length > 0 then . else null end) // .
    | sort_by(.published_at) | reverse | .[:$keep] | .[]')
  # why: an app that has no usable release would silently vanish from everyone's package manager
  [ -n "$picked" ] || { echo "$app has no published release with SHA256SUMS" >&2; exit 1; }
  printf '%s\n' "$picked" > "$work/$app.json"
  n=0
  while IFS= read -r release; do
    n=$((n + 1))
    tag=$(printf %s "$release" | jq -r .tag_name)
    # why: the tag becomes a directory name and is printed on the page
    printf '%s\n' "$tag" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+(-(alpha|beta)\.[0-9]+)?$' || { echo "$app: not a release tag: $tag" >&2; exit 1; }
    echo "$app $tag" >> "$work/releases"
    [ -z "$list" ] || continue
    dir=$work/$app/$n-$tag
    mkdir -p "$dir"
    printf %s "$release" | jq -r '.assets[] | select(.name | test("\\.(rpm|deb|pkg\\.tar\\.zst)$|^SHA256SUMS(\\.sig)?$")) | "\(.id) \(.name)"' > "$work/assets"
    # why: six at a time; xargs fails when any download does
    # shellcheck disable=SC2016
    xargs -P 6 -L 1 sh -c 'gh api -H "Accept: application/octet-stream" "repos/$1/releases/assets/$3" < /dev/null > "$2/$4"' \
      get "$OWNER/$app" "$dir" < "$work/assets"
    echo "fetched $app $tag"
  done < "$work/$app.json"
done

#!/bin/sh
# Tests scripts/verify.sh with a made-up release. Needs minisign.
# sh scripts/verify.test.sh
set -eu
t=$(mktemp -d)
trap 'rm -rf "${t:?}"' EXIT
fails=0
release() { # <name of the case>: a release as GitHub serves it, its sums naming the package with a ~
  d=$t/$1
  mkdir "$d"
  echo package > "$d/app_0.1.0.alpha.1_amd64.deb"
  printf '%s  app_0.1.0~alpha.1_amd64.deb\n' "$(sha256sum < "$d/app_0.1.0.alpha.1_amd64.deb" | cut -d ' ' -f 1)" > "$d/SHA256SUMS"
}
check() { # <pass|fail> <name of the case> [<key>]
  if sh scripts/verify.sh "$t/$2" "${3:-}" > /dev/null 2>&1; then got=pass; else got=fail; fi
  [ "$got" = "$1" ] || { echo "FAIL $2: expected $1, got $got"; fails=$((fails + 1)); }
}
minisign -G -W -p "$t/a.pub" -s "$t/a.key" > /dev/null
minisign -G -W -p "$t/b.pub" -s "$t/b.key" > /dev/null

release good; check pass good
[ -f "$t/good/app_0.1.0~alpha.1_amd64.deb" ] || { echo "FAIL good: the name did not get its ~ back"; fails=$((fails + 1)); }
release changed; echo x >> "$t/changed/app_0.1.0.alpha.1_amd64.deb"; check fail changed
release extra; echo y > "$t/extra/other_1_amd64.deb"; check fail extra
release path; sed -i 's|  |  ../|' "$t/path/SHA256SUMS"; check fail path
release none; rm "${t:?}/none/app_0.1.0.alpha.1_amd64.deb"; check fail none
release unsigned; check fail unsigned "$t/a.pub"
release signed; minisign -S -s "$t/a.key" -x "$t/signed/SHA256SUMS.sig" -m "$t/signed/SHA256SUMS" > /dev/null; check pass signed "$t/a.pub"
release other-key; minisign -S -s "$t/b.key" -x "$t/other-key/SHA256SUMS.sig" -m "$t/other-key/SHA256SUMS" > /dev/null; check fail other-key "$t/a.pub"
[ "$fails" = 0 ] || exit 1
echo "verify.sh: ok"

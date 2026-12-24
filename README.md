# Linux packages

The dnf, apt and pacman repository of [Kanata GUI](https://github.com/marcosfariasdevops/kanata-gui) and [USBGuard GUI](https://github.com/marcosfariasdevops/usbguard-gui), so that both install and update like any other package.

**To install the apps, follow <https://marcosfariasdevops.github.io/linux-packages/>.**

It covers Fedora 45, Debian 13, Ubuntu 26.04 and Arch Linux. Report a problem with an app in that app's repository, and a problem with the package repository here.

## How it works

`.github/workflows/publish.yml` looks every hour whether either app has a new release. When one has, it:

1. downloads the packages of the newest two releases of each app and checks them against the release's `SHA256SUMS`, and Kanata GUI's sums also against its minisign key (`scripts/fetch.sh`, `scripts/verify.sh`);
2. builds and signs the three repositories and the page (`scripts/build.sh`);
3. installs the apps from them in a clean container of every distro (`scripts/try.sh`);
4. puts the site on GitHub Pages, only if all of that passed.

The packages are the ones the apps' own release workflows built. Only the Fedora ones change: they get a signature inside, so their checksum differs from the release's.

While an app has no stable release, people get its newest pre-release. From its first stable release on, they get stable releases only.

To publish without waiting for the hour, run the workflow by hand (Actions, publish, Run workflow). The settings, such as the address and how many releases stay online, are in `packages.conf`.

## The signing key

The key lives in the `SIGNING_KEY` secret of this repository, and the owner keeps a copy elsewhere. `scripts/new-key.sh` made it. Everyone who adds the repository trusts that one key, so replacing it means asking all of them to add the new one.

## When a distro moves on

- **A new Fedora release:** nothing to do here once the apps release packages for it. People on it need no change either.
- **A new Debian or Ubuntu release:** add an `apt_suite` line to `scripts/build.sh`, its steps to `site/index.html` and its image to the workflow.

## Try it on your computer

With `gh`, `docker` and Python:

```sh
sh scripts/fetch.sh work
docker run --rm -v "$PWD:/src" -w /src ubuntu:26.04 sh -euc 'sh scripts/tools.sh; sh scripts/build.sh --test-key work public'
python3 -m http.server 8099 -d public &
docker run --rm --network host -e TRY_URL=http://127.0.0.1:8099 -v "$PWD:/src:ro" -w /src debian:13 sh scripts/try.sh debian
```

## Licence

GPL-3.0-or-later: see [LICENSE](LICENSE).

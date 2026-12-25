# Linux packages

The dnf, apt and pacman repository of my Linux apps, so that they install and update like any other package. It has [Kanata GUI](https://github.com/marcosfariasdevops/kanata-gui) and [USBGuard GUI](https://github.com/marcosfariasdevops/usbguard-gui).

**To install the apps, follow <https://marcosfariasdevops.github.io/linux-packages/>.**

It covers Fedora 45, Debian 13, Ubuntu 26.04 and Arch Linux. Report a problem with an app in that app's repository, and a problem with the package repository here.

## How it works

An app's release starts `.github/workflows/publish.yml` here as soon as it is out. Once a day the workflow also looks by itself whether it missed one. For a new release it:

1. downloads the packages of the newest two releases of each app and checks them against the release's `SHA256SUMS`, and the sums against the app's minisign key when it is in `keys/` (`scripts/fetch.sh`, `scripts/verify.sh`);
2. builds and signs the three repositories (`scripts/build.sh`) and writes the page (`scripts/page.py`);
3. installs the apps from them in a clean container of every distro (`scripts/try.sh`);
4. puts the site on GitHub Pages, only if all of that passed.

The packages are the ones the apps' own release workflows built. Only the Fedora ones change: they get a signature inside, so their checksum differs from the release's.

While an app has no stable release, people get its newest pre-release. From its first stable release on, they get stable releases only.

To publish by hand, use Actions, publish, Run workflow. The settings, such as the address and how many releases stay online, are in `packages.conf`.

## The signing key

The key lives in the `SIGNING_KEY` secret of this repository, and the owner keeps a copy elsewhere. `scripts/new-key.sh` made it. Everyone who adds the repository trusts that one key, so replacing it means asking all of them to add the new one.

## Adding an app

1. Add its repository's name to `APPS` in `packages.conf`.
2. Add `apps/<repository>.json` (its name, a sentence about it, its guide and the two colours of its tile) and its icon, `apps/<repository>.svg`.
3. If its releases sign `SHA256SUMS` with minisign, add the public key as `keys/<repository>.pub`.
4. To have its releases here at once and not within a day, let its release workflow start `publish.yml` as Kanata GUI's does (`scripts/release/package-repo.sh` and the `package-repo` job of `release.yml`). It needs the secret `LINUX_PACKAGES_TOKEN` in the app's repository: a [fine-grained token](https://github.com/settings/personal-access-tokens/new) for `linux-packages` alone with Actions: Read and write. The token expires: the app's release then shows a warning, and the daily look still brings the release.

Its releases need `SHA256SUMS` and the packages, named as Kanata GUI's are (`_debian13_amd64.deb`, `.fc45.x86_64.rpm` and so on). An app with an interface per desktop has a package for each, `<repository>-kde` and `<repository>-gnome`, and the page lets people choose. An app with one interface has the package `<repository>`.

The page is generic: nothing in `site/` names an app. Its design is the Penpot file "Linux packages".

## When a distro moves on

- **A new Fedora release:** nothing to do here once the apps release packages for it. People on it need no change either.
- **A new Debian or Ubuntu release:** add an `apt_suite` line to `scripts/build.sh`, its steps to `DISTROS` in `scripts/page.py` and its image to the workflow.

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

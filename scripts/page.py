#!/usr/bin/env python3
"""Writes the page (index.html) and packages.txt from the apps and the packages of their newest releases.

An app is apps/<repository>.json (name, description, guide, color, ink) with its icon apps/<repository>.svg beside it. Its packages
are read from its newest release: one per interface (<repository>-kde, <repository>-gnome), or a single <repository>.
packages.txt has a line per package, "<package> <architecture>...", which scripts/try.sh installs.

BASE_URL=<url> REPO_NAME=<name> OWNER=<owner> KEY_ID=<fingerprint> APPS="<repository>..." python3 scripts/page.py <work> <public>
"""

import json
import os
import re
import string
import sys
from html import escape
from pathlib import Path

INTERFACES = {"kde": "KDE Plasma", "gnome": "GNOME"}
ARCHITECTURES = {"amd64": ("x86_64", "x86_64"), "arm64": ("aarch64", "ARM")}

work, public = Path(sys.argv[1]), Path(sys.argv[2])
url, repo, owner, key = (os.environ[n] for n in ("BASE_URL", "REPO_NAME", "OWNER", "KEY_ID"))


def apt(codename):
    return [
        f"sudo curl -fsSo /etc/apt/keyrings/{repo}.asc {url}/key.asc",
        f"sudo curl -fsSo /etc/apt/sources.list.d/{repo}.sources {url}/{codename}.sources",
        "sudo apt update",
    ]


# why: the pages of the distros: the tab, the commands that add the repository, a note, how an app is installed, and how the
# repository is removed
APT_REMOVE = f"sudo rm /etc/apt/sources.list.d/{repo}.sources /etc/apt/keyrings/{repo}.asc"
DISTROS = {
    "fedora": {
        "name": "Fedora",
        "add": [f"sudo curl -fsSo /etc/yum.repos.d/{repo}.repo {url}/{repo}.repo"],
        "note": "For Fedora 45. The first time you install an app, dnf shows the key’s fingerprint. "
        "Compare it with the one below before you accept.",
        "install": "sudo dnf install",
        "remove": f"sudo rm /etc/yum.repos.d/{repo}.repo",
    },
    "debian": {
        "name": "Debian",
        "add": apt("debian-13"),
        "note": "For Debian 13.",
        "install": "sudo apt install",
        "remove": APT_REMOVE,
    },
    "ubuntu": {
        "name": "Ubuntu",
        "add": apt("ubuntu-26.04"),
        "note": "For Ubuntu 26.04.",
        "install": "sudo apt install",
        "remove": APT_REMOVE,
    },
    "arch": {
        "name": "Arch",
        "add": [
            f"curl -fsSo /tmp/{repo}.asc {url}/key.asc",
            f"sudo pacman-key --add /tmp/{repo}.asc",
            f"sudo pacman-key --lsign-key {key}",
            f"printf '\\n[{repo}]\\nSigLevel = Required\\nServer = {url}/arch/$arch\\n' | sudo tee -a /etc/pacman.conf",
        ],
        "note": "For Arch Linux on x86_64.",
        "install": "sudo pacman -Syu",
        "remove": f"sudo sed -i '/^\\[{repo}\\]$/,/^Server/d' /etc/pacman.conf",
    },
}


def tabs(label, options, kind):
    """The buttons of a set of tabs. site/index.html's script shows them and turns them on; the first one starts selected."""
    buttons = "".join(
        f'<button type="button" role="tab" aria-selected="{"false" if i else "true"}" data-{kind}="{escape(k)}">{escape(v)}</button>'
        for i, (k, v) in enumerate(options)
    )
    return f'<div class="tabs" role="tablist" aria-label="{escape(label)}" hidden>{buttons}</div>'


def code(lines):
    text = "\n".join(escape(line) for line in lines)
    return f'<div class="code"><pre tabindex="0"><code>{text}</code></pre><button type="button" class="copy" hidden>Copy</button></div>'


def per_distro(make):
    """One block per distro, of which the script leaves the chosen one; without the script each keeps its distro's name."""
    return "".join(f'<div data-for-distro="{k}"><p class="which">{d["name"]}</p>{make(d)}</div>' for k, d in DISTROS.items())


def release(app):
    """The version of an app's newest release and its packages, each with the architectures it is built for."""
    folder = next((work / app).glob("1-*"))
    packages = {}
    for deb in folder.glob("*.deb"):
        name, _, _, arch = deb.stem.split("_")
        if name in {app, *(f"{app}-{i}" for i in INTERFACES)}:
            packages.setdefault(name, set()).update(ARCHITECTURES if arch == "all" else [arch])
    if not packages:
        sys.exit(f"{app}: its newest release has no package {app}, {app}-kde or {app}-gnome")
    return folder.name.removeprefix("1-v"), packages


def tile(app, about, version, packages):
    for field in ("color", "ink"):
        if not re.fullmatch(r"#[0-9a-f]{6}", about[field]):
            sys.exit(f"apps/{app}.json: {field} is not a colour like #1d5443")
    interfaces = [(i, f"{app}-{i}") for i in INTERFACES if f"{app}-{i}" in packages]
    choices = interfaces or [("", app)]
    archs = " and ".join(label for a, (_, label) in ARCHITECTURES.items() if any(a in p for p in packages.values()))
    commands = "".join(
        f'<div data-for-interface="{i}">{per_distro(lambda d, p=package: code([f"{d["install"]} {p}"]))}</div>'
        for i, package in choices
    )
    choose = ""
    if len(interfaces) > 1:
        choose = f'<p class="question">Which desktop do you use?</p>{tabs("Desktop", [(i, INTERFACES[i]) for i, _ in interfaces], "interface")}'
    elif interfaces:
        choose = f'<p class="question">For {INTERFACES[interfaces[0][0]]}</p>'
    return f"""<article class="tile" id="{app}" data-for-app="{app}" style="--tile:{about["color"]};--ink:{about["ink"]}">
<div class="about"><img src="{app}.svg" alt="" width="80" height="80"><h3>{escape(about["name"])}</h3>
<p>{escape(about["description"])}</p><p class="version">Version {escape(version)}, for {archs}</p></div>
<div class="do">{choose}{commands}
<p class="more"><a href="{escape(about["guide"])}">Read the guide</a> <a href="https://github.com/{owner}/{app}">See the code</a></p></div>
</article>"""


names, tiles, lines = [], [], []
for app in os.environ["APPS"].split():
    about = json.loads(Path("apps", f"{app}.json").read_text(encoding="utf-8"))
    version, packages = release(app)
    names.append((app, about["name"]))
    tiles.append(tile(app, about, version, packages))
    lines += [f"{p} {' '.join(ARCHITECTURES[a][0] for a in sorted(archs))}" for p, archs in sorted(packages.items())]
    (public / f"{app}.svg").write_bytes(Path("apps", f"{app}.svg").read_bytes())

page = string.Template(Path("site/index.html").read_text(encoding="utf-8")).substitute(
    distro_tabs=tabs("Distro", [(k, d["name"]) for k, d in DISTROS.items()], "distro"),
    add=per_distro(lambda d: code(d["add"]) + f'<p class="note">{escape(d["note"])}</p>'),
    app_tabs=tabs("App", names, "app"),
    apps="\n".join(tiles),
    fingerprint=" ".join(re.findall("....", key)),
    remove=per_distro(lambda d: f'<p class="mono">{escape(d["remove"])}</p>'),
    source=f"https://github.com/{owner}/linux-packages",
)
(public / "index.html").write_text(page, encoding="utf-8")
(public / "packages.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")

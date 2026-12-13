#!/usr/bin/env python3
"""Writes NOTICE.md for io.gizlet.runtime-godot4 from gizlet.toml, engine/upstream.bzl, and Debian locks."""

import json
import re
import sys
import tomllib
from pathlib import Path


def parse_upstream(path: Path) -> dict[str, str]:
    text = path.read_text(encoding="utf-8")
    out: dict[str, str] = {}
    for key in (
        "GODOT_VERSION",
        "GODOT_ARCHIVE",
        "GODOT_SHA256",
    ):
        match = re.search(rf'^{key}\s*=\s*"([^"]+)"', text, re.M)
        if not match:
            raise ValueError(f"{path}: missing {key}")
        out[key] = match.group(1)
    out["GODOT_URL"] = (
        f"https://github.com/godotengine/godot/releases/download/{out['GODOT_VERSION']}/{out['GODOT_ARCHIVE']}"
    )
    return out


def main() -> None:
    if len(sys.argv) != 4:
        sys.exit(f"usage: {sys.argv[0]} PROJECT_DIR VERSION OUTPUT_MD")

    project = Path(sys.argv[1]).resolve()
    version = sys.argv[2]
    output = Path(sys.argv[3])

    spec = tomllib.loads((project / "gizlet.toml").read_text(encoding="utf-8"))
    up = parse_upstream(project / "engine/upstream.bzl")
    build_lock = json.loads((project / "debian/forky-build/packages.lock.json").read_text(encoding="utf-8"))
    libs_lock = json.loads((project / "debian/runtime-libs/packages.lock.json").read_text(encoding="utf-8"))
    rt1_lock = json.loads((project / "debian/runtime1/packages.lock.json").read_text(encoding="utf-8"))

    pkg = spec["packages"][0]
    mount_names = ", ".join(f"`{name}`" for name in pkg.get("mount_names", []))
    release = f"https://github.com/gizlet/runtime-godot4/releases/tag/v{version}"

    abi_pkgs = [
        p for p in build_lock["packages"]
        if p["name"] in (
            "libc6-dev",
            "libasound2-dev",
            "libdrm-dev",
            "libegl-dev",
            "libgles-dev",
            "libudev-dev",
            "libwayland-dev",
            "libxkbcommon-dev",
            "zlib1g-dev",
        )
    ]

    lines = [
        f"# {spec['name']} ({spec['id']}) {version}: notices",
        "",
        f"This package provides the Gizlet Schema 3 engine runtime `{spec['id']}`",
        f"(mount aliases: {mount_names}), compiled for `aarch64-unknown-linux-gnu` inside",
        f"Debian `{build_lock['suite']}` snapshot `{build_lock['snapshot']}`",
        f"(`https://snapshot.debian.org/archive/debian/{build_lock['snapshot']}/`).",
        "",
        "## Runtime 1 alignment & excluded libraries",
        "",
        "`runtime.sqfs` ships the Godot 4.4.1 ARM64 export template binary (`godot_4.4`),",
        "PortMaster compatibility symlinks, non-Runtime-1 Wayland/X11 client helper",
        "libraries listed below, and copyright notices. It excludes `libc6`,",
        "`ld-linux-aarch64.so.1`, `libstdc++6`, `libgcc_s`, Mesa (`libEGL*`, `libGLES*`,",
        "`libgbm*`, `libdrm*`, `dri/*`), ALSA (`libasound*`), `libudev*`,",
        "`libwayland-client*`, `libX11*`, `libxcb*`, and `libSDL2*`, reusing Gizlet OS",
        "`Runtime 1` at run time. Full license texts are also embedded inside",
        "`runtime.sqfs` under `/usr/share/doc/`.",
        "",
        "## Upstream compiled components",
        "",
        "The template includes `packaging/engine/wayland-startup.patch`, adapted from",
        "[Godot's Wayland thread initialization change](https://github.com/godotengine/godot/commit/ab205a78ce4e93689e96ab5f67c5e89ec59f6ac2).",
        "",
        f"- **Godot Engine** (`{up['GODOT_VERSION']}`): MIT License",
        f"  - Source: `{up['GODOT_URL']}`",
        f"  - SHA-256: `{up['GODOT_SHA256']}`",
        "- **Gizlet packaging & Bazel rules**: MIT License (`https://github.com/gizlet/runtime-godot4`)",
        "",
        "## Bundled Debian client helper libraries (corresponding sources included in `-source.tar`)",
        "",
        "| Package | Version |",
        "| --- | --- |",
    ]
    for p in libs_lock["packages"]:
        lines.append(f"| {p['name']} | {p['version']} |")

    lines += [
        "",
        "## Corresponding source",
        "",
        f"The corresponding source archive is attached to {release} as",
        f"`{spec['id']}-{version}-source.tar`, containing the pinned upstream Godot",
        "source tarball, the pinned Debian source packages for all bundled helper",
        "libraries and ABI headers listed below, and this repository's Bazel rules and",
        "build scripts.",
        "",
        "### Pinned Debian ABI packages (corresponding sources included in `-source.tar`)",
        "",
        "| Package | Version |",
        "| --- | --- |",
    ]
    for p in abi_pkgs:
        lines.append(f"| {p['name']} | {p['version']} |")

    lines += [
        "",
        "### Runtime 1 ABI baseline packages (not bundled in `runtime.sqfs`)",
        "",
        "| Package | Version |",
        "| --- | --- |",
    ]
    for p in rt1_lock["packages"]:
        if p["name"] in (
            "libc6",
            "libasound2t64",
            "libdrm2",
            "libegl1",
            "libegl-mesa0",
            "libgbm1",
            "libgcc-s1",
            "libgles2",
            "libstdc++6",
            "libudev1",
            "libwayland-client0",
            "libx11-6",
            "zlib1g",
        ):
            lines.append(f"| {p['name']} | {p['version']} |")

    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()

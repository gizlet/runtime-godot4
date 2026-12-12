#!/usr/bin/env python3
"""Unit tests for Schema 3 Godot 4 engine runtime manifest, .gzl packaging, locks, and notice generation."""

import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
import zipfile

PROJECT = Path(__file__).resolve().parent.parent


class PackagingTests(unittest.TestCase):
    def test_manifest_omits_entry_and_sets_schema3_mount_names(self) -> None:
        with TemporaryDirectory() as tmp:
            out = Path(tmp) / "manifest.json"
            subprocess.run(
                [sys.executable, str(PROJECT / "scripts/manifest.py"), str(PROJECT / "gizlet.toml"), str(out)],
                check=True,
            )
            manifest = json.loads(out.read_text(encoding="utf-8"))
            self.assertEqual(manifest["schema"], 3)
            self.assertEqual(manifest["kind"], "runtime")
            self.assertEqual(manifest["id"], "io.gizlet.runtime-godot4")
            self.assertEqual(manifest["runtime"], 1)
            self.assertEqual(manifest["target"], "aarch64-unknown-linux-gnu")
            self.assertEqual(manifest["tier"], "lite")
            self.assertEqual(manifest["rootfs"], "runtime.sqfs")
            self.assertEqual(
                manifest["mount_names"],
                ["godot_4.3.squashfs", "godot_4.2.squashfs", "godot_4.4.squashfs"],
            )
            self.assertNotIn("entry", manifest)
            self.assertNotIn("runtimes", manifest)
            self.assertNotIn("license", manifest)
            self.assertNotIn("links", manifest)

    def test_pack_creates_valid_schema3_gzl_without_entry(self) -> None:
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            stage = root / "stage"
            dist = root / "dist"
            stage.mkdir()
            subprocess.run(
                [sys.executable, str(PROJECT / "scripts/manifest.py"), str(PROJECT / "gizlet.toml"), str(stage / "manifest.json")],
                check=True,
            )
            (stage / "runtime.sqfs").write_bytes(b"hsqs" + b"\x00" * 64)
            (stage / "LICENSE").write_text("MIT\n", encoding="utf-8")
            subprocess.run(
                [sys.executable, str(PROJECT / "scripts/pack.py"), str(stage), str(dist)],
                check=True,
            )
            gzls = list(dist.glob("*.gzl"))
            self.assertEqual(len(gzls), 1)
            with zipfile.ZipFile(gzls[0]) as archive:
                names = set(archive.namelist())
                self.assertIn("manifest.json", names)
                self.assertIn("runtime.sqfs", names)
                self.assertIn("CHECKSUMS", names)
                manifest = json.loads(archive.read("manifest.json"))
                self.assertEqual(manifest["schema"], 3)
                self.assertNotIn("entry", manifest)

    def test_notice_includes_pinned_versions_bundled_libs_and_exclusions(self) -> None:
        with TemporaryDirectory() as tmp:
            out = Path(tmp) / "NOTICE.md"
            subprocess.run(
                [sys.executable, str(PROJECT / "scripts/notice.py"), str(PROJECT), "4.4.1-dev.1", str(out)],
                check=True,
            )
            text = out.read_text(encoding="utf-8")
            self.assertIn("4.4.1-stable", text)
            self.assertIn("20261208T000000Z", text)
            self.assertIn("libwayland-cursor0", text)
            self.assertIn("libxkbcommon0", text)
            self.assertIn("io.gizlet.runtime-godot4-4.4.1-dev.1-source.tar", text)

    def test_debian_locks_aligned_and_disjoint_from_runtime1(self) -> None:
        build_lock = json.loads((PROJECT / "debian/forky-build/packages.lock.json").read_text(encoding="utf-8"))
        libs_lock = json.loads((PROJECT / "debian/runtime-libs/packages.lock.json").read_text(encoding="utf-8"))
        rt1_lock = json.loads((PROJECT / "debian/runtime1/packages.lock.json").read_text(encoding="utf-8"))

        for lock in (build_lock, libs_lock, rt1_lock):
            self.assertEqual(lock["snapshot"], "20261208T000000Z")
            self.assertEqual(lock["suite"], "forky")
            self.assertEqual(lock["architecture"], "arm64")

        libs_names = {p["name"] for p in libs_lock["packages"]}
        rt1_names = {p["name"] for p in rt1_lock["packages"]}
        self.assertEqual(libs_names & rt1_names, set())
        self.assertTrue(all(p.get("standalone") for p in libs_lock["packages"]))


if __name__ == "__main__":
    unittest.main()

"""Run with python -B tools/release/test_package.py. Uses no real game or player files."""
import argparse
import hashlib
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import build
import package


class PackagingTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="JH build ")
        self.addCleanup(tmp.cleanup)
        self.source = Path(tmp.name) / "clean"
        self.out = Path(tmp.name) / "dist"
        # Minimal headers for packaging only. The actual game runs separately
        # in build.py before that script invokes the packager.
        self.source.mkdir()
        exe = bytearray(160)
        exe[:2] = b"MZ"
        exe[60] = 64
        exe[64:70] = b"PE\0\0\x64\x86"
        exe[156] = 2
        for name, data in {
            "Junkyard Heat.exe": exe,
            "Junkyard Heat.pck": b"GDPCabc",
            "READ ME.txt": b"Instructions",
            "NOTICES.txt": b"Credits",
            "D3D12/D3D12Core.dll": b"Optional runtime",
        }.items():
            path = self.source / name
            path.parent.mkdir(exist_ok=True)
            path.write_bytes(data)

    def test_portable_is_stable_and_complete(self):
        def build():
            package.package(self.source, self.out, "1.2.3", True)
            return (self.out / "SHA256SUMS.txt").read_bytes()

        first = build()
        for file in self.source.iterdir():
            os.utime(file, (1_000_000_000, 1_000_000_000))
        self.assertEqual(first, build())
        archive = self.out / "Junkyard-Heat-1.2.3-win64.zip"
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        self.assertEqual(first, f"{digest}  {archive.name}\n".encode())
        with zipfile.ZipFile(archive) as z:
            self.assertEqual(len(z.namelist()), 5)
            for name in package.payload(self.source):
                self.assertEqual(z.read(f"Junkyard Heat/{name}"), (self.source / name).read_bytes())

    def test_guard_rails(self):
        for invalid in ["1.2", "1.2.3.4", "../1.2.3", "1.65536.0", "1.2.3\n", "01.2.3"]:
            with self.assertRaises(argparse.ArgumentTypeError):
                package.version_number(invalid)
        self.assertEqual("0.9.0", package.version_number("0.9.0"))
        for name in [".env", "settings.cfg", "Junkyard Heat.console.exe", "D3D12/test.log"]:
            extra = self.source / name
            extra.write_bytes(b"test")
            with self.assertRaises(ValueError):
                package.package(self.source, self.out, "1.2.3", True)
            extra.unlink()
        self.assertFalse(self.out.exists())
        (self.source / "NOTICES.txt").unlink()
        with self.assertRaises(ValueError):
            package.payload(self.source)

    def test_export_keeps_only_runtime_texture_presets(self):
        root = Path(self.out.parent) / "repo"
        for name in ("addons/SpacetimeDB", "assets/livery", "config", "scenes", "scripts", "spacetime_bindings"):
            (root / name).mkdir(parents=True)
        for name in ("project.godot", "main.gd", "main.gd.uid", "main.tscn", "export_presets.cfg",
                     "assets/livery/hero.png", "assets/livery/old.png.import", "assets/other.png.import"):
            (root / name).touch()
        textures = ("assets/livery/hero.png", "assets/textures/frontier_flora.png",
                    "assets/frontier/asphalt_04_diff_1k.jpg", "assets/frontier/jal_light.png",
                    "assets/drivers/hero.webp", "assets/challengers/amal.webp", "assets/branding/grid_faces.png")
        for texture in textures:
            (root / texture).parent.mkdir(parents=True, exist_ok=True)
            (root / texture).touch()
            (root / (texture + ".import")).write_text("mipmaps/generate=true")
        (root / "assets/frontier/talus.obj.import").touch()
        with patch.object(build, "ROOT", root):
            build.stage(self.out, Path("template.exe"), None)
        for texture in textures:
            self.assertEqual((self.out / (texture + ".import")).read_text(), "mipmaps/generate=true")
        self.assertFalse((self.out / "assets/frontier/talus.obj.import").exists())
        self.assertFalse((self.out / "assets/livery/old.png.import").exists())
        self.assertFalse((self.out / "assets/other.png.import").exists())

    def test_installer_when_nsis_is_available(self):
        try:
            package.makensis()
        except ValueError as exc:
            self.skipTest(str(exc))
        package.package(self.source, self.out, "0.9.0", False)
        installer = self.out / "Junkyard-Heat-0.9.0-Setup.exe"
        self.assertEqual(installer.read_bytes()[:2], b"MZ")
        checksums = (self.out / "SHA256SUMS.txt").read_text().splitlines()
        self.assertEqual(len(checksums), 2)
        for record in checksums:
            digest, filename = record.split("  ")
            self.assertEqual(digest, hashlib.sha256((self.out / filename).read_bytes()).hexdigest())


if __name__ == "__main__":
    unittest.main()

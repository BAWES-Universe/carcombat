"""Run with python tools/release/content_audit_test.py. No external dependencies."""
import os
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

import content_audit as audit


class CastTest(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.project = Path(folder.name)
        self.assets = self.project / "assets"
        # Small, distinct fixtures avoid copying a full Godot export for every case.
        for name in audit.PRINTS + audit.VOICES + audit.TONES:
            target = self.assets / name
            target.parent.mkdir(exist_ok=True, parents=True)
            target.write_bytes(name.encode())
        for name in ("assets/CREDITS.md", "assets/fonts/BLACK_OPS_ONE_OFL.txt", "addons/SpacetimeDB/LICENSE"):
            target = self.project / name
            target.parent.mkdir(exist_ok=True, parents=True)
            target.write_bytes((audit.ROOT / name).read_bytes())
        env = patch.dict(os.environ)
        env.start()
        self.addCleanup(env.stop)
        os.environ.pop("JH_STEAM_CAST", None)
        os.environ.pop("JH_RIGHTS_REVIEW", None)

    def test_source(self):
        self.assertEqual(len(audit.audit(public=True)), 64)
        with self.assertRaisesRegex(ValueError, "staging copy"):
            audit.prepare(audit.ROOT)

    def test_default_field(self):
        source = audit._inventory(self.assets, audit.PRINTS + audit.VOICES)[0]
        digest = audit.prepare(self.project, public=True)
        self.assertNotEqual(digest, source)
        self.assertEqual(digest, audit._inventory(self.assets, audit.PRINTS + audit.TONES)[0])
        for name in audit.PRINTS:
            self.assertEqual((self.assets / name).read_bytes(), (audit.HELMETS / Path(name).name).read_bytes())
        self.assertFalse(any((self.assets / "audio/drivers").iterdir()))
        credits = (self.assets / "CREDITS.md").read_text(encoding="utf-8")
        self.assertIn("### Steam field cast", credits)
        self.assertIn("Poly Haven", credits)
        self.assertNotIn("ElevenLabs", credits)

    def test_public_studio_requires_exact_review(self):
        os.environ["JH_STEAM_CAST"] = "studio"
        digest = audit.prepare(self.project)
        with self.assertRaisesRegex(ValueError, "rights review"):
            audit.prepare(self.project, public=True)
        os.environ["JH_RIGHTS_REVIEW"] = digest
        self.assertEqual(audit.prepare(self.project, public=True), digest)
        (self.assets / audit.VOICES[0]).write_bytes(b"new recording")
        with self.assertRaisesRegex(ValueError, "rights review"):
            audit.prepare(self.project, public=True)

    def test_untracked_media(self):
        (self.project / "preview.bin").write_bytes((self.assets / audit.PRINTS[0]).read_bytes())
        with self.assertRaisesRegex(ValueError, "Studio media left"):
            audit.prepare(self.project)

    def test_rename_and_stale_import(self):
        p = self.assets / audit.PRINTS[0]
        p.with_suffix(".png.import").touch()
        with self.assertRaisesRegex(ValueError, "inventory"):
            audit.prepare(self.project)
        p.with_suffix(".png.import").unlink()
        p.rename(p.with_suffix(".jpg"))
        with self.assertRaisesRegex(ValueError, "inventory"):
            audit.prepare(self.project)

    def test_unknown_cast_or_stale_cache(self):
        os.environ["JH_STEAM_CAST"] = "studoi"
        with self.assertRaisesRegex(ValueError, "JH_STEAM_CAST"):
            audit.prepare(self.project)
        (self.project / ".godot").mkdir()
        with self.assertRaisesRegex(ValueError, "staging copy"):
            audit.prepare(self.project)

    def test_exported_pack(self):
        # Small v3 pack with the same remaps as a Godot Windows release.
        pack = self.project / "sample.pck"
        files = {"project.binary": b"steam,steam_field_cast"}
        for name in audit.PRINTS + audit.TONES:
            remap = ".godot/imported/" + Path(name).name
            files["assets/" + name + ".import"] = f'path="res://{remap}"'.encode()
            files[remap] = struct.pack("<4sIII", b"GST2", 1, 400, 400) if name in audit.PRINTS else b"tone"

        def write_pack():
            data = b""
            index = struct.pack("<I", len(files))
            for path, raw in files.items():
                key = path.encode() + b"\0"
                index += struct.pack("<I", len(key)) + key + struct.pack("<QQ20x", len(data), len(raw))
                data += raw
            header = struct.pack("<4sIIIIIQQ", b"GDPC", 3, 4, 6, 3, 2, 112, 112 + len(data))
            pack.write_bytes(header.ljust(112, b"\0") + data + index)

        write_pack()
        audit.verify_pack(pack, "field")
        with self.assertRaisesRegex(ValueError, "cast feature"):
            audit.verify_pack(pack, "studio")
        files[".godot/imported/hero.png"] = struct.pack("<4sIII", b"GST2", 1, 768, 768)
        write_pack()
        with self.assertRaisesRegex(ValueError, "texture"):
            audit.verify_pack(pack, "field")
        files["assets/audio/drivers/hero_pick.ogg.import"] = b"unexpected"
        write_pack()
        with self.assertRaisesRegex(ValueError, "recordings"):
            audit.verify_pack(pack, "field")


if __name__ == "__main__":
    unittest.main()

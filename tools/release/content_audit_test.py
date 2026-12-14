"""Run with python tools/release/content_audit_test.py. No external dependencies."""
import csv
import hashlib
import os
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

import content_audit as audit
import rights


class CastTest(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.project = Path(folder.name)
        self.assets = self.project / "assets"
        # Distinct fixtures avoid copying the whole game per test.
        for name in audit.TEXTURES + audit.VOICES + audit.TONES:
            target = self.assets / name
            target.parent.mkdir(exist_ok=True, parents=True)
            target.write_bytes(name.encode())
            if name in audit.TEXTURES:
                target.with_suffix(target.suffix + ".import").write_text(
                    f'importer="texture"\nsource_file="res://assets/{name}"\n'
                    f'path="res://{audit._import_path(name)}"\nmipmaps/generate=true\n'
                    'compress/mode=1\ncompress/lossy_quality=0.96\n'
                    f'process/size_limit={0 if name == audit.ATLAS else 768}\n')
        for name in audit.LICENSES:
            target = self.project / name
            target.parent.mkdir(exist_ok=True, parents=True)
            target.write_bytes((audit.ROOT / name).read_bytes())
        env = patch.dict(os.environ)
        env.start()
        self.addCleanup(env.stop)
        os.environ.pop("JH_STEAM_CAST", None)
        os.environ.pop("JH_RIGHTS_REVIEW", None)

    def test_source(self):
        self.assertEqual((len(audit.PRINTS), len(audit.VOICES)), (32, 56))
        self.assertEqual(len(audit.audit()), 64)
        with self.assertRaisesRegex(ValueError, "rights review"):
            audit.audit(public=True)
        with self.assertRaisesRegex(ValueError, "staging copy"):
            audit.prepare(audit.ROOT)

    def test_lossless_print_sources(self):
        # Avoid a second lossy encode when Godot builds the mip chain.
        # VP8L dimensions are stored as two 14-bit fields, minus one.
        for name in audit.PRINTS:
            with self.subTest(name=name), (audit.ROOT / "assets" / name).open("rb") as source:
                header = source.read(25)
                self.assertEqual(header[:4], b"RIFF")
                self.assertEqual(header[8:16], b"WEBPVP8L")
                self.assertEqual(header[20], 0x2F)
                fields, = struct.unpack_from("<I", header, 21)
                self.assertEqual((fields & 0x3fff, (fields >> 14) & 0x3fff), (767, 767))
                self.assertTrue(fields & (1 << 28), "transparency")

    def test_shared_cast_without_substitution(self):
        source = audit._inventory(self.assets, audit.TEXTURES + audit.VOICES)[0]
        self.assertEqual(audit.prepare(self.project), source)
        for name in audit.TEXTURES + audit.VOICES:
            self.assertEqual((self.assets / name).read_bytes(), name.encode())
            self.assertIn("owner review", rights.origin("assets/" + name)[1])
        credits = (self.assets / "CREDITS.md").read_bytes()
        self.assertEqual(credits, (audit.ROOT / "assets/CREDITS.md").read_bytes())
        for source in (b"Poly Haven", b"OpenAI", b"ElevenLabs"):
            self.assertIn(source, credits)

    def test_public_release_requires_exact_review_including_guests(self):
        digest = audit.prepare(self.project)
        with self.assertRaisesRegex(ValueError, "rights review"):
            audit.prepare(self.project, public=True)
        os.environ["JH_RIGHTS_REVIEW"] = digest
        self.assertEqual(audit.prepare(self.project, public=True), digest)
        for name in (audit.VOICES[0], audit.VOICES[-1], audit.PRINTS[-1], audit.ATLAS):
            with self.subTest(name=name):
                target = self.assets / name
                target.write_bytes(b"new work")
                with self.assertRaisesRegex(ValueError, "rights review"):
                    audit.prepare(self.project, public=True)
                target.write_bytes(name.encode())

    def test_private_worksheet_never_authorizes_or_overwrites(self):
        with TemporaryDirectory() as outside, patch.object(audit, "ROOT", self.project):
            output = Path(outside) / "evidence.csv"
            fingerprint = audit.audit()
            with self.assertRaisesRegex(ValueError, "outside"):
                audit.write_worksheet(self.project / "review.csv", fingerprint)
            audit.write_worksheet(output, fingerprint)
            with output.open(encoding="utf-8", newline="") as stream:
                rows = list(csv.DictReader(stream))
            self.assertEqual(len(rows), len(audit.TEXTURES + audit.VOICES))
            for row in rows:
                self.assertEqual(row["cast_sha256"], fingerprint)
                self.assertEqual(row["sha256"], hashlib.sha256((self.project / row["file"]).read_bytes()).hexdigest())
                self.assertEqual(row["decision"], "pending")
                self.assertEqual(row["reviewer"], "")
            with self.assertRaises(FileExistsError):
                audit.write_worksheet(output, fingerprint)
            with self.assertRaisesRegex(ValueError, "rights review"):
                audit.audit(public=True)

    def test_untracked_media_and_duplicate_assets(self):
        outside = self.project / "preview.bin"
        outside.write_bytes((self.assets / audit.PRINTS[0]).read_bytes())
        with self.assertRaisesRegex(ValueError, "outside inventory"):
            audit.prepare(self.project)
        outside.unlink()
        (self.assets / audit.VOICES[-1]).write_bytes((self.assets / audit.VOICES[0]).read_bytes())
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            audit.prepare(self.project)

    def test_rename_and_stale_import(self):
        voice = self.assets / audit.VOICES[-1]
        voice.with_suffix(".ogg.import").touch()
        with self.assertRaisesRegex(ValueError, "inventory"):
            audit.prepare(self.project)
        voice.with_suffix(".ogg.import").unlink()
        voice.rename(voice.with_suffix(".wav"))
        with self.assertRaisesRegex(ValueError, "inventory"):
            audit.prepare(self.project)

    def test_missing_portrait_import_or_license(self):
        preset = self.assets / (audit.PRINTS[-1] + ".import")
        text = preset.read_text()
        for original, replacement in [("size_limit=768", "size_limit=0"), ("generate=true", "generate=false"),
                                      ("source_file", "old_file"), ("compress/mode=1", "compress/mode=0"),
                                      ("lossy_quality=0.96", "lossy_quality=0.5")]:
            with self.subTest(original=original), self.assertRaisesRegex(ValueError, "preset"):
                preset.write_text(text.replace(original, replacement))
                audit.prepare(self.project)
        (self.assets / "CREDITS.md").unlink()
        with self.assertRaisesRegex(ValueError, "license"):
            audit.prepare(self.project)

    def test_unknown_cast_or_stale_cache(self):
        for name in ("field", "studoi"):
            with patch.dict(os.environ, JH_STEAM_CAST=name), self.assertRaisesRegex(ValueError, "JH_STEAM_CAST"):
                audit.prepare(self.project)
        (self.project / ".godot").mkdir()
        with self.assertRaisesRegex(ValueError, "staging copy"):
            audit.prepare(self.project)

    def test_exported_pack(self):
        # Small v3 pack with the same remaps as a Godot Windows release.
        pack = self.project / "sample.pck"
        files = {"project.binary": b"steam,steam_playtest"}
        (self.project / ".godot/imported").mkdir(parents=True)
        for name in audit.TEXTURES + audit.VOICES + audit.TONES:
            remap = audit._import_path(name)
            files["assets/" + name + ".import"] = f'path="res://{remap}"'.encode()
            if name in audit.TEXTURES:
                size = (2048, 1024) if name == audit.ATLAS else (768, 768)
                files[remap] = struct.pack("<4sIII", b"GST2", 1, *size)
            else:
                files[remap] = b"RSRCAudioStreamOggVorbis" if name in audit.VOICES else b"RSRCAudioStreamWAV"
            (self.project / remap).write_bytes(files[remap])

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
        audit.verify_pack(pack, self.project)
        changes = (
            ("project.binary", b"steam,steam_field_cast", "cast feature"),
            (audit._import_path(audit.PRINTS[-1]), struct.pack("<4sIII", b"GST2", 1, 400, 400), "texture"),
            (audit._import_path(audit.PRINTS[0]), struct.pack("<4sIII", b"GST2", 1, 887, 887), "texture"),
            (audit._import_path(audit.ATLAS), struct.pack("<4sIII", b"GST2", 1, 512, 512), "texture"),
            ("assets/audio/drivers/bonus.ogg.import", b"unexpected", "inventory"),
            ("assets/challengers/amal.webp.import", files["assets/drivers/hero.webp.import"], "import path"),
            (audit._import_path(audit.VOICES[-1]), b"RSRCAudioStreamWAV", "recording"),
            (audit._import_path(audit.VOICES[0]), b"RSRCAudioStreamOggVorbisother", "fresh import"),
        )
        for path, bad, complaint in changes:
            with self.subTest(path=path), patch.dict(files, {path: bad}):
                write_pack()
                with self.assertRaisesRegex(ValueError, complaint):
                    audit.verify_pack(pack, self.project)
        del files["assets/" + audit.VOICES[-1] + ".import"]
        write_pack()
        with self.assertRaisesRegex(ValueError, "inventory"):
            audit.verify_pack(pack, self.project)


if __name__ == "__main__":
    unittest.main()

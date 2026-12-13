"""Steam depot invariants. Python stdlib only, no client, network or account."""
import argparse
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import steam


def plan(channel="local", app_id=None, depot_id=None, database=None):
    return steam.settings(argparse.Namespace(channel=channel, app_id=app_id, depot_id=depot_id, database=database))


class SteamTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.content = self.root / "content"
        self.content.mkdir()
        self.tree = self.root / "stage"
        libs = self.tree / steam.EXT / "win64"
        libs.mkdir(parents=True)
        for name in steam.CONTENTS:
            (self.content / name).write_bytes(name.encode())
        for name in steam.WIN:
            (libs / name).write_bytes(name.encode())

    def test_480_has_no_steam_pipe_path(self):
        local = plan()
        self.assertEqual(local["app_id"], 480)
        self.assertFalse(steam.scripts(local))
        with self.assertRaises(ValueError):
            steam.seal(self.content, self.tree, local)
        sid = self.content / "steam_appid.txt"
        sid.write_bytes(b"480\n")
        self.assertIn(sid.name, steam.seal(self.content, self.tree, local))
        sid.write_bytes(b"9999\n")
        with self.assertRaises(ValueError):
            steam.seal(self.content, self.tree, local)

    def test_reject_invalid_ids(self):
        for args in (("local", 123, 9), ("local", 480, 9), ("demo", 480, 2), ("demo", 4, 480),
                     ("playtest", 22, 22), ("early-access", -1, 2), ("playtest", 2**32, 1),
                     ("demo", None, None), ("demo", 67, 65, 'bad"\n')):
            with self.subTest(args=args), self.assertRaises(ValueError):
                plan(*args)

    def test_manifest_and_output(self):
        self.assertTrue(plan()["database"])
        self.assertEqual(plan(database="jh-staging")["database"], "jh-staging")
        for location in [steam.build.ROOT, steam.build.ROOT / "assets/steam", steam.build.OUT / ".."]:
            with self.assertRaises(ValueError):
                steam.output_path(location)
        self.assertEqual(steam.output_path(steam.build.OUT), steam.build.OUT)
        self.assertEqual(steam.output_path(self.root), self.root.resolve())

    def test_vdf_targets_explicit_files_without_setlive(self):
        for channel in steam.CHANNELS[1:]:
            config = plan(channel, 2001, 2002)
            files = steam.seal(self.content, self.tree, config)
            vdfs = steam.scripts(config)
            for name, mode in [("preview.vdf", "1"), ("upload.vdf", "0")]:
                text = vdfs[name]
                self.assertIn('"AppID" "2001"', text)
                self.assertIn('"2002" "depot.vdf"', text)
                self.assertIn(f'"Preview" "{mode}"', text)
                self.assertNotIn("setlive", text.lower())
            depot = vdfs["depot.vdf"]
            self.assertNotIn("*", depot)
            self.assertNotIn("steam_appid", depot)
            self.assertIn('"DepotID" "2002"', depot)
            self.assertEqual(depot.count('"FileMapping"'), len(files))
            for filename in files:
                self.assertIn(f'"LocalPath" "{filename}"', depot)

    def test_seal_fails_closed(self):
        config = plan("playtest", 4567, 4568)
        for bad in ("steam_appid.txt", "godotsteam.zip", "console.exe", "secrets.env", "settings.cfg"):
            extra = self.content / bad
            extra.write_bytes(b"unexpected")
            with self.assertRaises(ValueError):
                steam.seal(self.content, self.tree, config)
            extra.unlink()
        lib = self.content / "steam_api64.dll"
        lib.write_bytes(b"changed")
        with self.assertRaises(ValueError):
            steam.seal(self.content, self.tree, config)
        lib.unlink()
        with self.assertRaises(ValueError):
            steam.seal(self.content, self.tree, config)

    def test_corrupt_cached_extension_is_never_loaded(self):
        (self.root / steam.EXT_FILE).write_bytes(b"changed")
        with self.assertRaises(ValueError):
            steam.extension(self.root)

    def test_isolated_project_stamps(self):
        z = self.root / "test.zip"
        with zipfile.ZipFile(z, "w") as output:
            for name in ["godotsteam.gdextension", "license.md", "editor/updater.gd",
                         "win64/libgodotsteam.windows.template_debug.x86_64.dll",
                         "linux64/libgodotsteam.linux.template_debug.x86_64.so",
                         *("win64/" + n for n in steam.WIN), *("linux64/" + n for n in steam.LINUX)]:
                output.writestr(steam.EXT + name, name.encode())
        for cast in ("studio", "field"):
            with patch.dict(os.environ, JH_STEAM_CAST=cast):
                config = plan("playtest", 2001, 2002)
            preset = self.tree / "export_presets.cfg"
            project = self.tree / "project.godot"
            preset.write_text((steam.build.ROOT / preset.name).read_text())
            project.write_text((steam.build.ROOT / project.name).read_text())
            steam.configure(self.tree, config, z)
            self.assertIn("initialization/app_data/app_id=2001", project.read_text())
            self.assertIn('custom_features="steam,steam_playtest', preset.read_text())
            self.assertEqual("steam_field_cast" in preset.read_text(), cast == "field")
            self.assertFalse((self.tree / steam.EXT / "editor").exists())


if __name__ == "__main__":
    unittest.main()

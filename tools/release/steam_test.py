"""Steam depot invariants. Python stdlib only, no client, network or account."""
import argparse
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile
from types import SimpleNamespace

import steam


def plan(channel="local", app_id=None, depot_id=None, database=None):
    return steam.settings(argparse.Namespace(channel=channel, app_id=app_id, depot_id=depot_id,
                                              database=database, issuer=None if channel in ("local", "demo") else "https://auth.example.org"))


class SteamTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        clean = {k: dict(app_id=None, depot_id=None, database="staging", issuer="") for k in steam.CHANNELS[1:]}
        clean["early-access"].update(app_id=2001, depot_id=2002)
        config = patch.object(steam, "targets", return_value=clean)
        config.start()
        self.addCleanup(config.stop)
        self.config = config
        self.content = self.root / "content"
        self.content.mkdir()
        self.tree = self.root / "stage"
        libs = self.tree / steam.EXT / "win64"
        libs.mkdir(parents=True)
        for name in steam.CONTENTS:
            (self.content / name).write_bytes(name.encode())
        for name in steam.WIN:
            (libs / name).write_bytes(name.encode())

    def test_config_only_and_wrong_issuer(self):
        self.config.stop()
        source = steam.build.ROOT / "steam/apps.json"
        # Keep tests independent of any future real IDs or owner hostname.
        rows = {k: dict(app_id=None, depot_id=None, database="staging", issuer="")
                for k in json.loads(source.read_text())}
        rows["early-access"].update(app_id=4401, depot_id=4402, issuer="https://demo.test")
        config = self.root / "apps.json"
        def read():
            config.write_text(json.dumps(rows))
            return steam.settings(argparse.Namespace(channel="early-access", apps=config))
        self.assertEqual((read()["app_id"], read()["depot_id"], read()["issuer"]), (4401, 4402, "https://demo.test"))
        rows["playtest"]["app_id"] = 4401
        with self.assertRaises(ValueError):
            read()
        rows["playtest"]["app_id"] = None
        for invalid in ("", "http://demo.test", "https://user@host.test", "https://demo.test/", "https://127.0.0.1",
                        "https://demo.test?secret=1", "https://demo.test\n[application]"):
            rows["early-access"]["issuer"] = invalid
            with self.assertRaises(ValueError):
                read()
        self.assertFalse(plan()["issuer"])

    def test_demo_is_offline_with_one_store_link(self):
        preview = steam.settings(SimpleNamespace(channel="local", demo_preview=True))
        self.assertTrue(preview["demo"])
        self.assertEqual((preview["app_id"], preview["parent_app_id"], preview["issuer"]), (480, 0, ""))
        self.assertFalse(steam.scripts(preview))
        release = plan("demo", 3001, 3002)
        self.assertEqual((release["parent_app_id"], release["issuer"]), (2001, ""))
        with self.assertRaises(ValueError):
            plan("demo", 2001, 3002)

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
            app = {"demo": 2101, "early-access": 2001, "playtest": 2201}[channel]
            config = plan(channel, app, app + 1)
            files = steam.seal(self.content, self.tree, config)
            vdfs = steam.scripts(config)
            for name, mode in [("preview.vdf", "1"), ("upload.vdf", "0")]:
                text = vdfs[name]
                self.assertIn(f'"AppID" "{app}"', text)
                self.assertIn(f'"{app+1}" "depot.vdf"', text)
                self.assertIn(f'"Preview" "{mode}"', text)
                self.assertNotIn("setlive", text.lower())
            depot = vdfs["depot.vdf"]
            self.assertNotIn("*", depot)
            self.assertNotIn("steam_appid", depot)
            self.assertIn(f'"DepotID" "{app+1}"', depot)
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

    def test_public_channels_reject_unapproved_cast_before_downloading(self):
        for channel, app in (("demo", 2101), ("playtest", 2201), ("early-access", 2001)):
            with self.subTest(channel=channel), patch.object(steam.rights, "check", return_value="fixture"), \
                    patch.dict(os.environ, JH_RIGHTS_REVIEW=""), patch.object(steam, "extension") as fetch:
                with self.assertRaisesRegex(ValueError, "rights review"):
                    steam.compile_game(SimpleNamespace(), plan(channel, app, app + 1))
                fetch.assert_not_called()
        with patch.dict(os.environ, JH_STEAM_CAST="field"), self.assertRaisesRegex(ValueError, "JH_STEAM_CAST"):
            plan()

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
        for config in (plan("playtest", 2201, 2202), plan("demo", 2101, 2102), plan()):
            self.assertEqual(config["cast"], "studio")
            preset = self.tree / "export_presets.cfg"
            project = self.tree / "project.godot"
            preset.write_text((steam.build.ROOT / preset.name).read_text())
            project.write_text((steam.build.ROOT / project.name).read_text())
            steam.configure(self.tree, config, z)
            self.assertIn(f'initialization/app_data/app_id={config["app_id"]}', project.read_text())
            self.assertIn(f'custom_features="steam,steam_{config["channel"]}', preset.read_text())
            self.assertNotIn("steam_field_cast", preset.read_text())
            self.assertFalse((self.tree / steam.EXT / "editor").exists())


if __name__ == "__main__":
    unittest.main()

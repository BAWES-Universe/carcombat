"""Build a Steam Windows x64 depot in isolation. Never signs in, uploads, or sets a branch live."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

import build
import content_audit
import rights
from package import sha256

HERE = Path(__file__).resolve().parent
EXT_VERSION = "4.24"
EXT_FILE = f"godotsteam-{EXT_VERSION}-gdextension-plugin-4.4.zip"
EXT_URL = f"https://codeberg.org/godotsteam/godotsteam/releases/download/v{EXT_VERSION}-gde/{EXT_FILE}"
EXT_SHA256 = "d4358888959a03f4df0c71aafbcdca8f34b8cb9d4522aa5c8454f0e9e3debbf7"
EXT = "addons/godotsteam/"
LIBRARY = "libgodotsteam.windows.template_release.x86_64.dll"
WIN = [LIBRARY, "steam_api64.dll"]
LINUX = ["libgodotsteam.linux.template_release.x86_64.so", "libsteam_api.so"]
CONTENTS = ["Junkyard Heat.exe", "Junkyard Heat.pck", "NOTICES.txt", *WIN]
CHANNELS = ["local", "playtest", "demo", "early-access"]


def extension(cache):
    path = cache / EXT_FILE
    if not path.exists():
        print(f"Fetching GodotSteam {EXT_VERSION} from Codeberg", flush=True)
        partial = path.with_suffix(".part")
        with urllib.request.urlopen(EXT_URL, timeout=120) as source, partial.open("wb") as out:
            shutil.copyfileobj(source, out)
        if sha256(partial) != EXT_SHA256:
            raise ValueError(f"Unexpected GodotSteam archive. Verify {EXT_URL}")
        partial.replace(path)
    if sha256(path) != EXT_SHA256:
        raise ValueError(f"Bad GodotSteam checksum for {path}")
    return path


def targets(path):
    records = json.loads(path.read_text(encoding="utf-8-sig"))
    required = {"app_id", "depot_id", "database", "issuer"}
    if (type(records) is not dict or records.keys() != set(CHANNELS[1:])
            or not all(type(row) is dict and row.keys() == required for row in records.values())):
        raise ValueError("Use the public target format from steam/apps.json")
    used = set()
    for row in records.values():
        for value in (row["app_id"], row["depot_id"]):
            if value is None:
                continue
            if type(value) is not int or not 0 < value < 2**32 or value == 480 or value in used:
                raise ValueError("Use distinct Valve-assigned app and depot IDs")
            used.add(value)
    return records


def settings(args):
    preview = getattr(args, "demo_preview", False)
    if preview and args.channel != "local":
        raise ValueError("--demo-preview only works with App ID 480 and no depot")
    apps = targets(getattr(args, "apps", build.ROOT / "steam/apps.json"))
    record = apps.get(args.channel, {})
    demo = args.channel == "demo" or preview
    parent = 0
    if args.channel == "demo":
        parent = apps["early-access"]["app_id"]
        if not parent:
            raise ValueError("Set the base game's App ID once in steam/apps.json before creating a demo")
    for key in ("app_id", "depot_id", "database", "issuer"):
        cli = getattr(args, key, None)
        if key in ("app_id", "depot_id") and record.get(key) is not None and cli not in (None, record[key]):
            raise ValueError(f"{key} conflicts with the configured Steam channel")
        setattr(args, key, record.get(key) if cli is None else cli)
    if record:
        for other, row in apps.items():
            if other != args.channel and any(value in (args.app_id, args.depot_id)
                                              for value in (row["app_id"], row["depot_id"]) if value is not None):
                raise ValueError(f"Target IDs are already assigned to {other}")
    if args.channel not in ("local", "demo"):
        # The issuer ends up in the exported client. It is an origin, never a secret or a URL with a path.
        label = r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?"
        if (not isinstance(args.issuer, str) or len(args.issuer) > 128
                or not re.fullmatch(rf"https://(?:{label}\.)+[a-z]{{2,63}}", args.issuer)):
            raise ValueError("Owned Steam builds require an HTTPS account issuer origin in steam/apps.json")
    elif args.issuer:
        raise ValueError("The demo and Spacewar never authenticate with a production account issuer")
    if args.channel == "local":
        if args.app_id not in (None, 480) or args.depot_id is not None:
            raise ValueError("Local builds use App ID 480 without a depot")
        args.app_id = 480
    else:
        if not all(n and 0 < n < 2**32 and n != 480 for n in (args.app_id, args.depot_id)):
            raise ValueError("Provide the actual --app-id and --depot-id for the selected app")
        if parent in (args.app_id, args.depot_id) or args.app_id == args.depot_id:
            raise ValueError("Use the assigned depot ID, separate from the app ID")
    database = args.database
    if database is None:
        info = (build.ROOT / "scripts/release_info.gd").read_text(encoding="utf-8")
        match = re.search(r'^const DATABASE := "([^"]+)"$', info, re.M)
        if not match:
            raise ValueError("Could not find the release Maincloud database")
        database = match[1]
    if not isinstance(database, str) or len(database) > 64 or not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", database):
        raise ValueError("Invalid Maincloud database name")
    content_audit.check_cast()
    return {
        "channel": args.channel, "version": build.project_version(), "cast": content_audit.CAST,
        "app_id": args.app_id, "depot_id": args.depot_id, "database": database,
        "demo": demo, "parent_app_id": parent, "issuer": args.issuer or "",
        "engine": build.ENGINE, "godotsteam": EXT_VERSION, "extension_sha256": EXT_SHA256,
    }


def scripts(plan):
    """Explicit file mappings. Never map the parent folder or a developer checkout."""
    if plan["channel"] == "local":
        return {}
    app, depot = plan["app_id"], plan["depot_id"]
    label = f'Junkyard Heat {plan["version"]} {plan["channel"]} {plan["cast"]}'
    maps = "".join(f'    "FileMapping"\n    {{\n        "LocalPath" "{name}"\n'
                   '        "DepotPath" "."\n    }\n' for name in CONTENTS)
    result = {"depot.vdf": f'"DepotBuild"\n{{\n    "DepotID" "{depot}"\n{maps}}}\n'}
    for preview, name in [(1, "preview.vdf"), (0, "upload.vdf")]:
        result[name] = f'''"AppBuild"
{{
    "AppID" "{app}"
    "Desc" "{label}"
    "Preview" "{preview}"
    "ContentRoot" "../content"
    "BuildOutput" "../output"
    "Depots"
    {{
        "{depot}" "depot.vdf"
    }}
}}
'''
    return result


def configure(project, plan, archive):
    # Only native x64 libraries and the descriptor. Skip the editor plugin,
    # updater and all other platforms. This tree is temporary.
    names = ["godotsteam.gdextension", "license.md",
             "win64/libgodotsteam.windows.template_debug.x86_64.dll",
             "linux64/libgodotsteam.linux.template_debug.x86_64.so",
             *("win64/" + n for n in WIN), *("linux64/" + n for n in LINUX)]
    with zipfile.ZipFile(archive) as z:
        for name in names:
            z.extract(EXT + name, project)
    features = ["steam", "steam_" + plan["channel"].replace("-", "_")]
    if plan["demo"] and "steam_demo" not in features:
        features.append("steam_demo")
    preset = project / "export_presets.cfg"
    original = preset.read_text(encoding="utf-8")
    # Stamp only the Windows preset. Other presets, such as macOS, stay feature-free
    # so public non-Steam downloads never carry the Steam channel.
    sections = re.split(r"(?m)^(?=\[)", original)
    windows = [i for i, s in enumerate(sections)
               if s.startswith("[preset.") and '.options]' not in s.split("\n", 1)[0]
               and 'platform="Windows Desktop"' in s]
    if len(windows) != 1 or sections[windows[0]].count('custom_features=""') != 1:
        raise ValueError("Expected one Windows preset without custom features")
    sections[windows[0]] = sections[windows[0]].replace(
        'custom_features=""', 'custom_features="' + ",".join(features) + '"')
    preset.write_text("".join(sections), encoding="utf-8")
    config = project / "project.godot"
    if "[steam]" in config.read_text(encoding="utf-8"):
        raise ValueError("Keep Steam settings isolated to the Steam build")
    if plan["demo"]:
        original = config.read_text(encoding="utf-8")
        config.write_text(original.replace("[application]", '[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="Junkyard Heat Demo"'), encoding="utf-8")
    with config.open("a", encoding="utf-8") as f:
        f.write(f"""
[steam]

initialization/app_data/app_id={plan['app_id']}
accounts/issuer="{plan['issuer']}"
parent_app_id={plan['parent_app_id']}
initialization/processes/initialize_on_startup=false
initialization/processes/embed_callbacks=false
""")


def seal(content, project, plan):
    allowed = CONTENTS + (["steam_appid.txt"] if plan["channel"] == "local" else [])
    files = {p.name for p in content.iterdir()}
    if files != set(allowed):
        raise ValueError("Unexpected or missing depot files: " + str(files.symmetric_difference(allowed)))
    for p in content.iterdir():
        info = p.lstat()
        if (not stat.S_ISREG(info.st_mode) or not info.st_size
                or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT):
            raise ValueError(f"Unexpected link or empty file {p.name}")
    for lib in WIN:
        if sha256(content / lib) != sha256(project / EXT / "win64" / lib):
            raise ValueError(f"Exported library differs from the verified package: {lib}")
    if "steam_appid.txt" in allowed and (content / "steam_appid.txt").read_bytes().strip() != b"480":
        raise ValueError("Unexpected local App ID")
    return {name: sha256(content / name) for name in sorted(files)}


def output_path(path):
    dest = path.resolve()
    if dest.is_relative_to(build.ROOT) and not dest.is_relative_to(build.OUT):
        raise ValueError("Choose an --out under build/ or outside the checkout")
    return dest


def compile_game(args, plan):
    public = plan["channel"] != "local"
    plan["media_review"] = rights.check()
    # Stop before downloading tools if the publisher has not approved this cast.
    plan["rights_inventory"] = content_audit.audit(public=public)

    dest = output_path(args.out)
    cache = args.cache.resolve()
    cache.mkdir(parents=True, exist_ok=True)
    dest.mkdir(parents=True, exist_ok=True)
    if dest.is_relative_to(build.OUT):
        (build.OUT / ".gdignore").touch()
    title = f'{plan["channel"]}-{plan["app_id"]}-{plan["version"]}'
    if plan["demo"] and plan["channel"] == "local":
        title += "-demo"
    target = dest / title
    if target.exists():
        raise ValueError(f"Output exists. Archive {target} or pass --out with a new directory.")
    archive = extension(cache)
    suffix = "win64.exe" if sys.platform == "win32" else "linux.x86_64"
    editor = build.fetch(cache, suffix + ".zip")
    templates = build.fetch(cache, "export_templates.tpz")
    logs = dest / "logs"
    logs.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="steam-", dir=dest) as temp:
        work = Path(temp)
        engine = build.extract(editor, f"Godot_v{build.ENGINE}_{suffix}", work / ("godot.exe" if os.name == "nt" else "godot"))
        template = build.extract(templates, "templates/windows_release_x86_64.exe", work / "template.exe")
        (work / "_sc_").touch()
        bundle, project = work / "depot", work / "game"
        content = bundle / "content"
        content.mkdir(parents=True)
        build.stage(project, template, plan["database"])
        if content_audit.prepare(project, public=public) != plan["rights_inventory"]:
            raise ValueError("Staged cast differs from source inventory")
        configure(project, plan, archive)
        env = dict(os.environ, XDG_CONFIG_HOME=str(work / "config"), XDG_DATA_HOME=str(work / "data"),
                   XDG_CACHE_HOME=str(work / "cache"), GODOT_SILENCE_ROOT_WARNING="1")
        cmd = [engine, "--headless", "--path", project]
        build.run(cmd + ["--import"], work, logs / "import.log", env)
        build.run(cmd + ["--export-release", "Windows", content / "Junkyard Heat.exe"], work, logs / "export.log", env)
        build.verify(content, plan["version"])
        content_audit.verify_pack(content / "Junkyard Heat.pck", project)
        notices = content / "NOTICES.txt"
        build.run(cmd + ["-s", HERE / "notices.gd", "--", notices], work, logs / "notices.log", env)
        with notices.open("a", encoding="utf-8") as out:
            for name in (*content_audit.LICENSES, EXT + "license.md"):
                out.write("\n\n" + (project / name).read_text(encoding="utf-8"))
            out.write("\n\nSteam and Steamworks are trademarks of Valve Corporation. "
                      "Steamworks redistributables are subject to Valve's terms.\n")
        if plan["channel"] == "local":
            (content / "steam_appid.txt").write_bytes(b"480\n")
        # The SteamHub boot script deliberately skips initialization headless.
        # Check lazy loads and API bindings separately, from the exact PCK.
        platform = "win64" if os.name == "nt" else "linux64"
        for lib in (project / EXT / platform).iterdir():
            shutil.copy2(lib, work / lib.name)
        build.run([engine, "--headless", "--main-pack", content / "Junkyard Heat.pck",
                   "--script", HERE / "steam_probe.gd", "--", str(plan["app_id"]), plan["issuer"] or "-",
                   str(plan["parent_app_id"]), "demo" if plan["demo"] else "full"],
                  work, logs / "probe.log", env)
        # Boot the actual PCK with a release engine. No Steam login needed.
        runtime = content / "Junkyard Heat.exe"
        if os.name != "nt":
            runtime = build.extract(templates, "templates/linux_release.x86_64", work / "Junkyard Heat")
            shutil.copy2(content / "Junkyard Heat.pck", work / "Junkyard Heat.pck")
        runtime_log = logs / "runtime.log"
        runtime_log.unlink(missing_ok=True)
        build.run([runtime, "--headless", "--quit-after", "12", "--log-file", runtime_log],
                  content, logs / "smoke.log", env)
        runtime_text = runtime_log.read_text(encoding="utf-8", errors="replace")
        if "WORLD_READY" not in runtime_text or "SCRIPT ERROR" in runtime_text:
            raise RuntimeError(f"No clean release boot. Inspect {runtime_log}")
        plan["sha256"] = seal(content, project, plan)
        for name, source in scripts(plan).items():
            (bundle / "scripts").mkdir(exist_ok=True)
            (bundle / "scripts" / name).write_text(source, encoding="utf-8")
        (bundle / "build.json").write_text(json.dumps(plan, indent=2) + "\n", encoding="utf-8")
        bundle.rename(target)
    print(f"Staged {target}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--channel", choices=CHANNELS, default="local")
    parser.add_argument("--demo-preview", action="store_true", help="Offline demo on 480 with isolated local saves")
    parser.add_argument("--apps", type=Path, default=build.ROOT / "steam/apps.json")
    parser.add_argument("--issuer", help="HTTPS origin for a private staging service")
    parser.add_argument("--app-id", type=int)
    parser.add_argument("--depot-id", type=int)
    parser.add_argument("--database", help="Override Maincloud database for this export")
    parser.add_argument("--cache", type=Path, default=build.ROOT / ".release-cache" / build.ENGINE)
    parser.add_argument("--out", type=Path, default=build.OUT / "steam")
    parser.add_argument("--plan", action="store_true", help="Show proposed VDFs without downloading or building")
    parser.add_argument("--plan-json", action="store_true", help="Print only the validated public config for the account service")
    args = parser.parse_args()
    try:
        plan = settings(args)
        if args.plan_json:
            print(json.dumps(plan, indent=2))
        elif args.plan:
            print(json.dumps(plan, indent=2))
            for name, body in scripts(plan).items():
                print(name, body, sep="\n")
        else:
            compile_game(args, plan)
    except (ValueError, RuntimeError, OSError, zipfile.BadZipFile, subprocess.TimeoutExpired) as e:
        parser.error(str(e))


if __name__ == "__main__":
    main()

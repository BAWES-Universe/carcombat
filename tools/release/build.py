"""Create a clean Windows release from the working tree. Python 3.10+, no modules to install."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "build"
HERE = Path(__file__).resolve().parent
ENGINE = "4.6.3-stable"
BASE = f"https://github.com/godotengine/godot-builds/releases/download/{ENGINE}/Godot_v{ENGINE}_"
# https://github.com/godotengine/godot-builds/releases/download/4.6.3-stable/SHA512-SUMS.txt
DIGESTS = {
    "export_templates.tpz": "da606b61c10157844f8300172df374472665f95015495cb1a7cd132c40ede404faa96cc1016a4b9662db9909ddea69632c4948b2cd11163438dad4808881fb68",
    "win64.exe.zip": "d44ea7ef5bab754cacd49d581b6062836b2eea12a82e1d183aebfad9cd8c7db2bd82513337bd657d6d2d5c04d46239c0570b029faf1343e81e8a2fa7b85dd83b",
    "linux.x86_64.zip": "a035258da32b77f966a5376f9fa29c30a6adde826a85ba918e1605bd1fc9823eba7d85f1dd5e748956bd2ba72827c0025ffa11bb82aec91128c407a2e723c99c",
}


def digest(path):
    h = hashlib.sha512()
    with path.open("rb") as src:
        for block in iter(lambda: src.read(2**20), b""):
            h.update(block)
    return h.hexdigest()


def fetch(cache, name):
    path = cache / name
    if not path.exists():
        print(f"Downloading official Godot {ENGINE} {name}", flush=True)
        partial = path.with_suffix(".part")
        with urllib.request.urlopen(BASE + name, timeout=120) as response, partial.open("wb") as out:
            shutil.copyfileobj(response, out, 2**20)
        if digest(partial) != DIGESTS[name]:
            raise RuntimeError(f"Bad download checksum for {name}")
        partial.replace(path)
    elif digest(path) != DIGESTS[name]:
        raise RuntimeError(f"Checksum mismatch. Remove {path} and retry.")
    return path


def extract(archive, entry, dest):
    with zipfile.ZipFile(archive) as zf, zf.open(entry) as src, dest.open("wb") as out:
        shutil.copyfileobj(src, out, 2**20)
    dest.chmod(0o755)
    return dest


def run(args, cwd, logfile, env):
    print(f"Starting {logfile.name}", flush=True)
    with logfile.open("w", encoding="utf-8") as out:
        result = subprocess.run(args, cwd=cwd, env=env, stdout=out, stderr=subprocess.STDOUT, timeout=900)
    lines = logfile.read_text(encoding="utf-8", errors="replace").splitlines()
    errors = [s for s in lines if any(t in s for t in ("SCRIPT ERROR:", "SHADER ERROR:", "ERROR:", "Parse Error:"))
              and "resources still in use at exit" not in s]
    if result.returncode or errors:
        print("\n".join(errors[:12] + lines[-14:]))
        raise RuntimeError(f"{logfile.name} failed, inspect {logfile}")


def project_version():
    project = (ROOT / "project.godot").read_text(encoding="utf-8")
    value = re.search(r'^config/version="(\d+\.\d+\.\d+)"$', project, re.M)
    if not value or any(int(x) > 65535 for x in value[1].split(".")):
        raise ValueError("Expected config/version X.Y.Z in project.godot")
    return value[1]


def stage(project, template, database):
    # Do not export a developer's home, local auth, editor state, server or evidence assets.
    project.mkdir()
    for name in ("addons/SpacetimeDB", "assets", "config", "scenes", "scripts", "spacetime_bindings"):
        shutil.copytree(ROOT / name, project / name, ignore=shutil.ignore_patterns(
            "*.import", ".godot", ".git", "codegen_debug", "*.log", "*.cfg", "*.env", "*.key", "*.pem"))
    # Wraps and the frontier materials are bound at runtime. The editor
    # cannot infer their 3D usage during a clean export. Keep their mipmaps
    # while still excluding local import files from all other assets.
    runtime_textures = list((project / "assets/livery").glob("*.png"))
    runtime_textures.extend((project / "assets/textures").glob("frontier_flora.png"))
    runtime_textures.extend(f for f in (project / "assets/frontier").glob("*") if f.suffix in (".jpg", ".png"))
    for texture in runtime_textures:
        preset = (ROOT / texture.relative_to(project)).with_suffix(texture.suffix + ".import")
        if preset.is_file():
            shutil.copy2(preset, texture.with_suffix(texture.suffix + ".import"))
    for name in ("project.godot", "main.gd", "main.gd.uid", "main.tscn"):
        shutil.copy2(ROOT / name, project / name)
    preset = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
    preset = preset.replace('custom_template/release=""', f'custom_template/release="{template.as_posix()}"')
    (project / "export_presets.cfg").write_text(preset, encoding="utf-8")
    if database:
        if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", database):
            raise ValueError("Invalid Maincloud database name")
        info = project / "scripts/release_info.gd"
        info.write_text(re.sub(r'^const DATABASE := ".*"$', f'const DATABASE := "{database}"',
                               info.read_text(encoding="utf-8"), count=1, flags=re.M), encoding="utf-8")


def verify(payload, version):
    exe = (payload / "Junkyard Heat.exe").read_bytes()
    start = struct.unpack_from("<I", exe, 60)[0]
    if exe[start:start + 6] != b"PE\0\0\x64\x86" or struct.unpack_from("<H", exe, start + 92)[0] != 2:
        raise RuntimeError("Expected an x64 Windows GUI executable")
    for field in ("Junkyard Heat", version):
        if field.encode("utf-16-le") not in exe:
            raise RuntimeError(f"Missing PE metadata {field!r}")
    with (payload / "Junkyard Heat.pck").open("rb") as pck:
        if pck.read(4) != b"GDPC" or pck.seek(0, 2) < 10_000_000:
            raise RuntimeError("Export failed to include game content")


def build(args):
    version = project_version()
    if args.tag and args.tag != f"v{version}":
        raise ValueError(f"Expected tag v{version}, got {args.tag}")
    cache = Path(args.cache).resolve()
    cache.mkdir(exist_ok=True, parents=True)
    OUT.mkdir(exist_ok=True)
    (OUT / ".gdignore").touch()
    suffix = "win64.exe" if os.name == "nt" else "linux.x86_64"
    with tempfile.TemporaryDirectory(prefix="jh-", dir=OUT) as tmp:
        work = Path(tmp)
        toolzip = fetch(cache, suffix + ".zip")
        engine = extract(toolzip, f"Godot_v{ENGINE}_{suffix}", work / ("godot.exe" if os.name == "nt" else "godot"))
        # Self-contained editor settings, including on PCs that already have Godot installed.
        (work / "_sc_").touch()
        tpz = fetch(cache, "export_templates.tpz")
        template = extract(tpz, "templates/windows_release_x86_64.exe", work / "template.exe")
        project, payload = work / "game", work / "windows"
        payload.mkdir()
        stage(project, template, args.database)
        field = getattr(args, "field", False)
        if field:
            import content_audit
            import rights
            if os.environ.get("JH_STEAM_CAST", "field") != "field":
                raise ValueError("Remove JH_STEAM_CAST to create a field preview")
            rights.check()
            content_audit.prepare(project, public=True)
            preset = project / "export_presets.cfg"
            text = preset.read_text(encoding="utf-8").replace('custom_features=""', 'custom_features="steam_field_cast"')
            preset.write_text(text, encoding="utf-8")
        env = dict(os.environ, XDG_CONFIG_HOME=str(work / "config"), XDG_DATA_HOME=str(work / "data"),
                   XDG_CACHE_HOME=str(work / "cache"), GODOT_SILENCE_ROOT_WARNING="1")
        cmd = [engine, "--headless", "--path", project]
        run(cmd + ["--import"], work, OUT / "import.log", env)
        run(cmd + ["--export-release", "Windows", payload / "Junkyard Heat.exe"], work, OUT / "export.log", env)
        verify(payload, version)
        if field:
            content_audit.verify_pack(payload / "Junkyard Heat.pck", "field")
        file = payload / "NOTICES.txt"
        run(cmd + ["-s", HERE / "notices.gd", "--", file], work, OUT / "notices.log", env)
        with file.open("a", encoding="utf-8") as dest:
            for name in ("assets/CREDITS.md", "assets/fonts/BLACK_OPS_ONE_OFL.txt", "addons/SpacetimeDB/LICENSE"):
                dest.write("\n\n" + (project / name).read_text(encoding="utf-8"))
        readme = (HERE / "player.txt").read_text(encoding="utf-8").replace("@VERSION@", version)
        (payload / "READ ME.txt").write_text(readme, encoding="utf-8")
        # A release runtime, outside the source project, must load the actual shipped pack.
        if os.name == "nt":
            smoke = [payload / "Junkyard Heat.exe"]
        else:
            runner = extract(tpz, "templates/linux_release.x86_64", work / "Junkyard Heat")
            shutil.copy2(payload / "Junkyard Heat.pck", work / "Junkyard Heat.pck")
            smoke = [runner]
        runtime_log = OUT / "runtime.log"
        runtime_log.unlink(missing_ok=True)
        run(smoke + ["--headless", "--quit-after", "12", "--log-file", runtime_log],
            payload, OUT / "smoke.log", env)
        log_text = runtime_log.read_text(encoding="utf-8", errors="replace")
        if "WORLD_READY" not in log_text or "SCRIPT ERROR" in log_text:
            raise RuntimeError(f"No clean release boot. Inspect {runtime_log}")
        package = [sys.executable, HERE / "package.py", "--input", payload, "--out", OUT / "dist", "--version", version]
        if args.portable_only:
            package.append("--portable-only")
        subprocess.run(package, check=True)
        print(f"Junkyard Heat {version} ready in {OUT / 'dist'}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", default=ROOT / ".release-cache" / ENGINE)
    parser.add_argument("--field", action="store_true", help="Match Steam field artwork and captions in an independent portable build")
    parser.add_argument("--tag", help="Require this release tag to match project.godot")
    parser.add_argument("--database", help="Bake in a Maincloud database override for this build only")
    parser.add_argument("--portable-only", action="store_true", help="Skip NSIS")
    build(parser.parse_args())

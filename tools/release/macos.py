"""Create a clean universal macOS release from the working tree. Python 3.10+, no modules to install.

Reuses the Windows release staging, rights check and cast audit in build.py, so both
downloads ship the same clean game content. The app is ad-hoc signed by Godot's
built-in signer, because there is no Apple Developer account yet.
"""
import argparse
import hashlib
import os
from pathlib import Path
import plistlib
import shutil
import stat
import struct
import sys
import tempfile
import zipfile

import build
import content_audit
import rights

ROOT = build.ROOT
OUT = build.OUT
HERE = build.HERE
TITLE = "Junkyard Heat"
APP = f"{TITLE}.app"
BUNDLE_ID = "com.bawesuniverse.junkyardheat"
CPU_X86_64 = 0x01000007
CPU_ARM64 = 0x0100000C
CS_ADHOC = 0x2
CHUNK = 1024 * 1024

READ_ME = """JUNKYARD HEAT    /    macOS (Apple Silicon and Intel)    /    @VERSION@

FIRST LAUNCH
1. Double-click the downloaded ZIP to unzip it.
2. Drag "Junkyard Heat.app" into your Applications folder.
3. Double-click "Junkyard Heat.app". macOS says it cannot verify the app,
   because this download is not signed with an Apple Developer ID yet.
4. Open System Settings > Privacy & Security, scroll down and click
   "Open Anyway" next to the Junkyard Heat message. Confirm with "Open Anyway".
   You only need to do this once.

If macOS says the app "is damaged", open Terminal and run:
   xattr -dr com.apple.quarantine "/Applications/Junkyard Heat.app"
then open the app again.

PLAYING
@CONTROLS@
"""

CONTROLS_FROM = "Open Junkyard Heat.exe. Keep the .pck file next to it.\n"


def macho_slices(data):
    """Yield (cpu type, signature flags, signature identifier) for each architecture."""
    if struct.unpack_from(">I", data, 0)[0] == 0xCAFEBABE:
        count = struct.unpack_from(">I", data, 4)[0]
        parts = [struct.unpack_from(">IIIII", data, 8 + 20 * i)[2:4] for i in range(count)]
    else:
        parts = [(0, len(data))]
    for offset, size in parts:
        s = data[offset:offset + size]
        cpu = struct.unpack_from("<I", s, 4)[0]
        ncmds = struct.unpack_from("<I", s, 16)[0]
        pos, signature = 32, None
        for _ in range(ncmds):
            cmd, length = struct.unpack_from("<II", s, pos)
            if cmd == 0x1D:  # LC_CODE_SIGNATURE
                signature = struct.unpack_from("<II", s, pos + 8)
            pos += length
        if not signature or not signature[1]:
            yield cpu, None, None
            continue
        blob = s[signature[0]:signature[0] + signature[1]]
        count = struct.unpack_from(">I", blob, 8)[0]
        flags = ident = None
        for i in range(count):
            slot, at = struct.unpack_from(">II", blob, 12 + 8 * i)
            if slot == 0 and struct.unpack_from(">I", blob, at)[0] == 0xFADE0C02:
                flags = struct.unpack_from(">I", blob, at + 12)[0]
                start = at + struct.unpack_from(">I", blob, at + 20)[0]
                ident = blob[start:blob.index(b"\0", start)].decode("utf-8", "replace")
        yield cpu, flags, ident


def verify(app, version):
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    for key, expected in (("CFBundleIdentifier", BUNDLE_ID), ("CFBundleName", TITLE),
                          ("CFBundleShortVersionString", version), ("CFBundleExecutable", TITLE)):
        if info.get(key) != expected:
            raise RuntimeError(f"Unexpected {key}: {info.get(key)!r}")
    binary = app / "Contents/MacOS" / info["CFBundleExecutable"]
    if not binary.stat().st_mode & stat.S_IXUSR:
        raise RuntimeError("The macOS executable is not marked executable")
    found = {}
    for cpu, flags, ident in macho_slices(binary.read_bytes()):
        if flags is None:
            raise RuntimeError(f"Unsigned Mach-O slice {cpu:#x}; Apple Silicon refuses unsigned code")
        if not flags & CS_ADHOC:
            raise RuntimeError(f"Expected an ad-hoc signature on slice {cpu:#x}, flags {flags:#x}")
        if ident != BUNDLE_ID:
            raise RuntimeError(f"Unexpected signature identifier {ident!r}")
        found[cpu] = flags
    if set(found) != {CPU_X86_64, CPU_ARM64}:
        raise RuntimeError(f"Expected a universal x86_64 + arm64 binary, found {[hex(c) for c in found]}")
    icon = app / "Contents/Resources/icon.icns"
    if icon.read_bytes()[:4] != b"icns" or icon.stat().st_size < 100_000:
        raise RuntimeError("Missing or default app icon")
    pack = app / "Contents/Resources" / f"{TITLE}.pck"
    with pack.open("rb") as stream:
        if stream.read(4) != b"GDPC" or stream.seek(0, 2) < 10_000_000:
            raise RuntimeError("Export failed to include game content")
    for path in app.rglob("*"):
        name = path.relative_to(app).as_posix().lower()
        if path.is_symlink() or any(bad in name for bad in ("steam_api", "libsteam", "godotsteam", "/online/")):
            raise RuntimeError(f"Unexpected content in the app: {name}")
    return pack


def notices(project, engine, work, env, target):
    build.run([engine, "--headless", "--path", project, "-s", HERE / "notices.gd", "--", target],
              work, OUT / "macos-notices.log", env)
    with target.open("a", encoding="utf-8") as dest:
        for name in content_audit.LICENSES:
            dest.write("\n\n" + (project / name).read_text(encoding="utf-8"))


def package(app, extras, target):
    """Zip the .app with Unix permissions and symlinks preserved, deterministically ordered."""
    entries = [(app, APP)]
    for path in sorted(app.rglob("*")):
        entries.append((path, f"{APP}/{path.relative_to(app).as_posix()}"))
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as archive:
        for path, name in entries:
            info = zipfile.ZipInfo.from_file(path, name)
            info.compress_type = zipfile.ZIP_DEFLATED
            if path.is_symlink():
                archive.writestr(info, os.readlink(path))
            elif path.is_dir():
                archive.writestr(info, b"")
            else:
                with path.open("rb") as src, archive.open(info, "w") as dst:
                    shutil.copyfileobj(src, dst, CHUNK)
        for path, name in extras:
            info = zipfile.ZipInfo.from_file(path, name)
            info.compress_type = zipfile.ZIP_DEFLATED
            archive.write(path, name)


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(CHUNK), b""):
            digest.update(block)
    return digest.hexdigest()


def build_macos(args):
    version = build.project_version()
    if args.tag and args.tag != f"v{version}":
        raise ValueError(f"Expected tag v{version}, got {args.tag}")
    rights.check()
    fingerprint = content_audit.audit()
    cache = Path(args.cache).resolve()
    cache.mkdir(exist_ok=True, parents=True)
    OUT.mkdir(exist_ok=True)
    (OUT / ".gdignore").touch()
    suffix = "macos" if sys.platform == "darwin" else "linux.x86_64"
    with tempfile.TemporaryDirectory(prefix="jh-mac-", dir=OUT) as tmp:
        work = Path(tmp)
        if suffix == "macos":
            raise RuntimeError("Run the macOS export from Linux; the pinned macOS editor is not wired here")
        toolzip = build.fetch(cache, suffix + ".zip")
        engine = build.extract(toolzip, f"Godot_v{build.ENGINE}_{suffix}", work / "godot")
        (work / "_sc_").touch()
        tpz = build.fetch(cache, "export_templates.tpz")
        template = build.extract(tpz, "templates/macos.zip", work / "macos.zip")
        project, payload = work / "game", work / "macos"
        payload.mkdir()
        build.stage(project, template, args.database)
        if content_audit.prepare(project) != fingerprint:
            raise ValueError("Staged cast differs from source inventory")
        print("Cast inventory SHA-256:", fingerprint)
        env = dict(os.environ, XDG_CONFIG_HOME=str(work / "config"), XDG_DATA_HOME=str(work / "data"),
                   XDG_CACHE_HOME=str(work / "cache"), GODOT_SILENCE_ROOT_WARNING="1")
        cmd = [engine, "--headless", "--path", project]
        build.run(cmd + ["--import"], work, OUT / "macos-import.log", env)
        exported = payload / f"{TITLE}.zip"
        build.run(cmd + ["--export-release", "macOS", exported], work, OUT / "macos-export.log", env)
        with zipfile.ZipFile(exported) as archive:
            archive.extractall(payload)
            # Python drops Unix modes on extract; restore them from the archive.
            for entry in archive.infolist():
                mode = entry.external_attr >> 16
                if mode and not (payload / entry.filename).is_symlink():
                    os.chmod(payload / entry.filename, mode)
        exported.unlink()
        app = payload / APP
        pack = verify(app, version)
        content_audit.verify_pack(pack, project)
        notices(project, engine, work, env, payload / "NOTICES.txt")
        readme = READ_ME.replace("@VERSION@", version).replace(
            "@CONTROLS@", (HERE / "player.txt").read_text(encoding="utf-8").split(CONTROLS_FROM, 1)[1])
        (payload / "READ ME FIRST.txt").write_text(readme, encoding="utf-8")

        # The Mac executable cannot run here. Boot the same game pack with the
        # official Linux release template instead, as the Windows build does on Linux.
        runner = build.extract(tpz, "templates/linux_release.x86_64", work / TITLE)
        shutil.copy2(pack, work / f"{TITLE}.pck")
        runtime_log = OUT / "macos-runtime.log"
        runtime_log.unlink(missing_ok=True)
        build.run([runner, "--headless", "--quit-after", "12", "--log-file", runtime_log],
                  work, OUT / "macos-smoke.log", env)
        log_text = runtime_log.read_text(encoding="utf-8", errors="replace")
        if "WORLD_READY" not in log_text or "SCRIPT ERROR" in log_text:
            raise RuntimeError(f"No clean release boot. Inspect {runtime_log}")

        dist = OUT / "dist-macos"
        dist.mkdir(exist_ok=True)
        archive = dist / f"Junkyard-Heat-{version}-macos.zip"
        partial = dist / (archive.name + ".part")
        package(app, [(payload / "READ ME FIRST.txt", "READ ME FIRST.txt"),
                      (payload / "NOTICES.txt", "NOTICES.txt")], partial)
        partial.replace(archive)
        (dist / "SHA256SUMS-macos.txt").write_text(f"{sha256(archive)}  {archive.name}\n", encoding="ascii")
        print(archive)
        print(f"Junkyard Heat {version} for macOS ready in {dist}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", default=ROOT / ".release-cache" / build.ENGINE)
    parser.add_argument("--tag", help="Require this release tag to match project.godot")
    parser.add_argument("--database", help="Bake in a Maincloud database override for this build only")
    build_macos(parser.parse_args())

"""Package a clean Windows x64 Godot export. Python 3.9+ and NSIS 3."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import stat
import struct
import subprocess
import tempfile
import zipfile

HERE = Path(__file__).resolve().parent
ICON = HERE.parents[1] / "assets/branding/junkyard_heat.ico"
TITLE = "Junkyard Heat"
REQUIRED = {f"{TITLE}.exe", f"{TITLE}.pck", "READ ME.txt", "NOTICES.txt"}
# The same explicit list determines what is shipped and what may be removed.
ALLOWED = REQUIRED | {
    "libEGL.dll", "libGLESv2.dll", "D3D12/D3D12Core.dll", "D3D12/d3d12SDKLayers.dll",
}
CHUNK = 1024 * 1024


def version_number(value):
    if (not re.fullmatch(r"(?:0|[1-9][0-9]{0,4})(?:\.(?:0|[1-9][0-9]{0,4})){2}", value)
            or max(map(int, value.split("."))) > 65535):
        raise argparse.ArgumentTypeError("Expected X.Y.Z with components between 0 and 65535")
    return value


def payload(folder):
    """Fail closed on secrets, links, editor logs, console wrappers or stray outputs."""
    files = []
    for path in sorted(folder.rglob("*")):
        name = path.relative_to(folder).as_posix()
        info = path.lstat()
        if path.is_symlink() or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT:
            raise ValueError(f"Refusing linked content: {name}")
        if name == "D3D12" and path.is_dir():
            continue
        if name not in ALLOWED or not path.is_file() or not info.st_size:
            raise ValueError(f"Unexpected or empty file in export: {name}")
        files.append(name)
    missing = REQUIRED.difference(files)
    if missing:
        raise ValueError("Missing export files: " + ", ".join(sorted(missing)))

    # Reject a debug console launcher, 32-bit template or accidental Linux build.
    with (folder / f"{TITLE}.exe").open("rb") as stream:
        head = stream.read(64)
        if len(head) != 64 or head[:2] != b"MZ":
            raise ValueError("Missing Windows executable header")
        stream.seek(struct.unpack_from("<I", head, 60)[0])
        pe = stream.read(94)
        if len(pe) != 94 or pe[:6] != b"PE\0\0\x64\x86" or pe[92:94] != b"\x02\0":
            raise ValueError("Expected a 64-bit Windows GUI executable")
    with (folder / f"{TITLE}.pck").open("rb") as stream:
        if stream.read(4) != b"GDPC":
            raise ValueError("Missing Godot PCK header")
    return files


def portable(folder, files, target):
    # ZipInfo's fixed 1980 date and explicit Windows attributes avoid embedding
    # checkout timestamps, host OS and umask into a portable archive.
    with zipfile.ZipFile(target, "w") as archive:
        for name in files:
            entry = zipfile.ZipInfo(f"{TITLE}/{name}")
            entry.create_system = 0
            entry.external_attr = 0x20
            entry.compress_type = zipfile.ZIP_DEFLATED
            entry.file_size = (folder / name).stat().st_size
            with (folder / name).open("rb") as src, archive.open(entry, "w") as dst:
                shutil.copyfileobj(src, dst, CHUNK)


def makensis():
    compiler = shutil.which(os.environ.get("MAKENSIS", "makensis"))
    if compiler:
        return compiler
    for key in ("ProgramFiles(x86)", "ProgramFiles"):
        if key in os.environ:
            candidate = Path(os.environ[key]) / "NSIS/makensis.exe"
            if candidate.is_file():
                return str(candidate)
    raise ValueError("Install NSIS 3, set MAKENSIS to makensis.exe, or use --portable-only")


def installer(folder, files, target, version):
    compiler = makensis()
    work = target.parent
    for name in ("windows.nsi", "wizard.bmp"):
        shutil.copyfile(HERE / name, work / name)
    shutil.copyfile(ICON, work / "app.ico")
    # Only the audited file names below enter NSIS source. User-supplied
    # absolute paths can contain spaces, dollar signs and non-ASCII characters.
    commands = []
    for name in sorted(ALLOWED):
        filename = name.replace("/", "\\")
        commands.append('Delete "${dir}\\' + filename + '"')
    commands.append('RMDir "${dir}\\D3D12"')
    (work / "owned.nsh").write_text("\n".join(commands) + "\n", encoding="ascii")
    size = sum((folder / name).stat().st_size for name in files)
    flag = "/" if os.name == "nt" else "-"
    subprocess.run(
        [compiler, f"{flag}V3", f"{flag}WX", f"{flag}DVERSION={version}",
         f"{flag}DSIZE_KB={(size + 1023) // 1024}", "windows.nsi"],
        cwd=work, check=True, env={**os.environ, "SOURCE_DATE_EPOCH": "315532800"},
    )


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(CHUNK), b""):
            digest.update(block)
    return digest.hexdigest()


def package(source, out, version, portable_only):
    files = payload(source)
    if source == out or source in out.parents:
        raise ValueError("Output must be outside the export directory")
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out) as temp:
        work = Path(temp)
        # Build both artifacts from a single snapshot. NSIS never scans the
        # workspace, and a failed compiler run publishes no partial archive.
        snapshot = work / "payload"
        for name in files:
            (snapshot / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source / name, snapshot / name)
        stem = f"Junkyard-Heat-{version}"
        results = [work / f"{stem}-win64.zip"]
        if not portable_only:
            results.append(work / f"{stem}-Setup.exe")
            installer(snapshot, files, results[-1], version)
        portable(snapshot, files, results[0])
        manifest = work / "SHA256SUMS.txt"
        manifest.write_bytes("".join(f"{sha256(p)}  {p.name}\n" for p in results).encode("ascii"))
        for path in results + [manifest]:
            path.replace(out / path.name)
            print(out / path.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, required=True, help="Directory with the game and notices")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--version", type=version_number, required=True)
    parser.add_argument("--portable-only", action="store_true", help="Skip the NSIS installer")
    args = parser.parse_args()
    try:
        package(args.input.resolve(), args.out.resolve(), args.version, args.portable_only)
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))

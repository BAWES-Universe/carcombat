"""Check the one cast used by Steam, desktop and captures. See docs/STEAM_RIGHTS.md."""
import argparse
import csv
import hashlib
import mmap
import os
from pathlib import Path
import re
import struct

import rights

ROOT = Path(__file__).resolve().parents[2]
CAST = "studio"
LEADS = ("desert", "hero", "police", "raider", "scrap", "toxic")
# Independent release allowlist. A new driver needs both artwork and a voice entry.
GUESTS = (
    "ali", "amal", "anoud", "dalal", "dana", "fahad", "fajer", "hamad", "jassim",
    "khaled", "latifa", "lulwa", "mariam", "mona", "nasser", "nawaf", "omar", "reem",
    "saad", "saleh", "sara", "shahad", "talal", "turki", "wafa", "yousif",
)
PRINTS = (tuple(f"drivers/{driver}.webp" for driver in LEADS) +
          tuple(f"challengers/{driver}.webp" for driver in GUESTS))
ATLAS = "branding/grid_faces.png"
TEXTURES = PRINTS + (ATLAS,)
VOICES = (tuple(f"audio/drivers/{driver}_{cue}.ogg" for driver in LEADS
                for cue in ("ko", "pick", "skill", "start", "win")) +
          tuple(f"audio/drivers/{driver}_skill.ogg" for driver in GUESTS))
TONES = tuple(f"audio/cabin_{driver}.wav" for driver in LEADS)
DIRECTORIES = ("drivers", "challengers", "audio/drivers", "field_cast")
LICENSES = ("assets/CREDITS.md", "assets/fonts/BLACK_OPS_ONE_OFL.txt", "addons/SpacetimeDB/LICENSE")


def check_cast():
    # A stale field configuration previously meant no licensed speech. Never
    # silently include it on a machine where the operator selected that option.
    if os.environ.get("JH_STEAM_CAST", CAST) != CAST:
        raise ValueError("Remove JH_STEAM_CAST. All builds now include illustrated portraits and recorded speech.")


def _inventory(assets, paths):
    digest = hashlib.sha256()
    individual = {}
    for name in sorted(paths):
        data = (assets / name).read_bytes()
        if not data:
            raise ValueError(f"Empty cast asset: {name}")
        raw = hashlib.sha256(data).digest()
        if raw in individual:
            raise ValueError(f"Duplicate cast asset: {name}")
        individual[raw] = name
        digest.update(name.encode() + b"\0" + raw)
    return digest.hexdigest(), individual


def _check(project, public, staged=False):
    check_cast()
    assets = project / "assets"
    for name in LICENSES:
        if not (project / name).is_file() or not (project / name).stat().st_size:
            raise ValueError(f"Missing license or credits: {name}")
    found = {path.relative_to(assets).as_posix()
             for directory in DIRECTORIES for path in (assets / directory).rglob("*")
             if path.is_file() and (staged or path.suffix != ".import")}
    expected = set(PRINTS + VOICES)
    if staged:
        # The only cast import files copied into the clean project are the
        # portraits' runtime mipmap and resolution presets.
        expected.update(p + ".import" for p in PRINTS)
    if found != expected:
        raise ValueError(f"Unexpected cast inventory: {sorted(found ^ expected)}")
    fingerprint, recorded = _inventory(assets, TEXTURES + VOICES)
    _inventory(assets, TONES)
    if public and os.environ.get("JH_RIGHTS_REVIEW") != fingerprint:
        raise ValueError("The illustrated and voiced cast needs a matching rights review. See docs/STEAM_RIGHTS.md")
    for name in TEXTURES:
        preset = (assets / (name + ".import")).read_text(encoding="utf-8")
        required = {'importer="texture"', f'source_file="res://assets/{name}"',
                    f'path="res://{_import_path(name)}"', 'mipmaps/generate=true',
                    'compress/mode=1', 'compress/lossy_quality=0.96',
                    'process/size_limit=0' if name == ATLAS else 'process/size_limit=768'}
        if not required.issubset(preset.splitlines()):
            raise ValueError(f"Unexpected portrait import preset: {name}")
    if staged:
        # Reject copies under another path, including files outside assets/.
        original = {assets / name for name in TEXTURES + VOICES}
        for path in project.rglob("*"):
            if path in original:
                continue
            if path.is_file() and hashlib.sha256(path.read_bytes()).digest() in recorded:
                raise ValueError(f"Duplicate cast asset outside inventory: {path.relative_to(project)}")
    return fingerprint


def audit(public=False):
    """Check the source tree without modifying it. Return the cast review fingerprint."""
    return _check(ROOT, public)


def write_worksheet(path, fingerprint):
    """Create blank evidence rows for private review. Never consume them as approval."""
    path = path.resolve()
    if path.is_relative_to(ROOT):
        raise ValueError("Keep the private worksheet outside the checkout")
    current, files = _inventory(ROOT / "assets", TEXTURES + VOICES)
    if current != fingerprint:
        raise ValueError("Cast changed during audit")
    with path.open("x", encoding="utf-8", newline="") as output:
        rows = csv.writer(output)
        rows.writerow(["file", "sha256", "source", "terms", "cast_sha256", "decision",
                       "evidence_reference", "scope", "reviewer", "review_date", "notes"])
        for raw, name in files.items():
            source, terms, _ = rights.origin("assets/" + name)
            rows.writerow(["assets/" + name, raw.hex(), source, terms, fingerprint, "pending",
                           "", "", "", "", ""])


def prepare(project, public=False):
    """Check the staged files themselves before import. No media substitution."""
    project = Path(project).resolve()
    if project == ROOT or (project / ".git").exists() or (project / ".godot").exists():
        raise ValueError("Expected a clean, unimported staging copy")
    if any(p.is_symlink() for p in project.rglob("*")):
        raise ValueError("Staging copy contains a symbolic link")
    return _check(project, public, staged=True)


def _import_path(name):
    # Godot 4.6 uses the MD5 of the resource path in the imported filename.
    suffix = {".ogg": "oggvorbisstr", ".wav": "sample", ".png": "ctex", ".webp": "ctex"}[Path(name).suffix]
    key = hashlib.md5(("res://assets/" + name).encode(), usedforsecurity=False).hexdigest()
    return f".godot/imported/{Path(name).name}-{key}.{suffix}"


def verify_pack(path, project):
    """Resolve every cast resource in the pinned Godot 4.6 unencrypted PCK v3 directory."""
    with path.open("rb") as file, mmap.mmap(file.fileno(), 0, access=mmap.ACCESS_READ) as pack:
        try:
            magic, version, major, minor, _, flags, base, cursor = struct.unpack_from("<4sIIIIIQQ", pack)
            if (magic, version, major, minor, flags) != (b"GDPC", 3, 4, 6, 2):
                raise ValueError("Unexpected PCK format. Recheck the cast audit for this Godot version.")
            count, = struct.unpack_from("<I", pack, cursor)
            cursor += 4
            entries = {}
            for _ in range(count):
                size, = struct.unpack_from("<I", pack, cursor)
                cursor += 4
                name = pack[cursor:cursor + size].rstrip(b"\0").decode()
                cursor += size
                start, length = struct.unpack_from("<QQ", pack, cursor)
                cursor += 36  # offset, length, MD5, flags
                if name in entries or base + start + length > len(pack):
                    raise ValueError(f"Invalid or duplicate pack entry: {name}")
                entries[name] = (base + start, length)

            def read(name):
                offset, size = entries[name]
                return pack[offset:offset + size]

            if b"steam_field_cast" in read("project.binary"):
                raise ValueError("Stale field cast feature in project")
            directories = tuple("assets/" + d + "/" for d in DIRECTORIES)
            available = {p for p in entries if p.startswith(directories)}
            expected = {"assets/" + p + ".import" for p in PRINTS + VOICES}
            if available != expected:
                raise ValueError(f"Unexpected packed cast inventory: {sorted(available ^ expected)}")
            for name in TEXTURES + VOICES + TONES:
                remap = read("assets/" + name + ".import")
                key = _import_path(name)
                if re.findall(rb'(?m)^path="res://([^"]+)"', remap) != [key.encode()]:
                    raise ValueError(f"Unexpected import path: {name}")
                data = read(key)
                if name in TEXTURES:
                    tag, _, width, height = struct.unpack_from("<4sIII", data)
                    valid = (width, height) == (2048, 1024) if name == ATLAS else width == height == 768
                    if tag != b"GST2" or not valid:
                        raise ValueError(f"Unexpected cast texture in pack: {name}")
                else:
                    audio_type = b"AudioStreamOggVorbis" if name in VOICES else b"AudioStreamWAV"
                    if not data.startswith(b"RSRC") or audio_type not in data[:64]:
                        raise ValueError(f"Unexpected cast recording in pack: {name}")
                if data != (project / key).read_bytes():
                    raise ValueError(f"Packed cast differs from the fresh import: {name}")
        except (KeyError, struct.error) as exc:
            raise ValueError(f"Incomplete cast in PCK: {exc}") from exc


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--public", action="store_true", help="require prior publisher sign-off for this cast")
    parser.add_argument("--worksheet", type=Path, help="new private review CSV outside the checkout")
    args = parser.parse_args()
    try:
        rights.check()
        fingerprint = audit(args.public)
        if args.worksheet:
            write_worksheet(args.worksheet, fingerprint)
        print(f"Cast inventory: {len(PRINTS)} portraits, one HUD atlas and {len(VOICES)} recordings")
        print("Cast inventory SHA-256:", fingerprint)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))

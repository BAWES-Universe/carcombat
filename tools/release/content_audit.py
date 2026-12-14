"""Steam cast inventory and pre-import substitution. See docs/STEAM_RIGHTS.md."""
import argparse
import hashlib
import mmap
import os
from pathlib import Path
import re
import shutil
import struct

ROOT = Path(__file__).resolve().parents[2]
FIELD = ROOT / "assets/field_cast"
# SHA-256 over the six PNGs in filename order from tools/branding/challengers.py.
FIELD_SHA256 = "13fafaa58e21ebceef87b920859eb99bd00a0330a68c7503972d73414c0a030d"
IDS = ("desert", "hero", "police", "raider", "scrap", "toxic")
PRINTS = tuple(f"drivers/{driver}.png" for driver in IDS)
VOICES = tuple(f"audio/drivers/{driver}_{cue}.ogg" for driver in IDS
               for cue in ("ko", "pick", "skill", "start", "win"))
TONES = tuple(f"audio/cabin_{driver}.wav" for driver in IDS)
FIELD_NOTICE = """### Steam field cast

Six original CC0 First Light portraits replace the studio portraits.
Each driver uses their synthesized CC0 cabin signature with the game's text captions.
This edition omits the studio speech recordings.

"""


def _inventory(assets, paths):
    # Explicit relative paths and raw file digests make the review portable across hosts.
    digest = hashlib.sha256()
    individual = set()
    for name in paths:
        data = (assets / name).read_bytes()
        if not data:
            raise ValueError(f"Empty asset: {name}")
        raw = hashlib.sha256(data).digest()
        individual.add(raw)
        digest.update(name.encode() + b"\0" + raw)
    return digest.hexdigest(), individual


def _check(project, public, staged=False):
    cast = os.environ.get("JH_STEAM_CAST", "field")
    if cast not in ("field", "studio"):
        raise ValueError("JH_STEAM_CAST must be field or studio")
    assets = project / "assets"
    for name in ("assets/CREDITS.md", "assets/fonts/BLACK_OPS_ONE_OFL.txt", "addons/SpacetimeDB/LICENSE"):
        if not (project / name).is_file():
            raise ValueError(f"Missing license or credits: {name}")
    found = {path.relative_to(assets).as_posix()
             for directory in ("drivers", "audio/drivers") for path in (assets / directory).rglob("*")
             if path.is_file() and (staged or path.suffix != ".import")}
    expected = set(PRINTS + VOICES)
    if found != expected:
        raise ValueError(f"Unexpected cast inventory: {sorted(found ^ expected)}")
    studio, restricted = _inventory(assets, PRINTS + VOICES)
    if cast == "studio" and public and os.environ.get("JH_RIGHTS_REVIEW") != studio:
        raise ValueError("Studio content needs a matching rights review. See docs/STEAM_RIGHTS.md")
    if cast == "field":
        prints = b"".join((FIELD / Path(name).name).read_bytes() for name in PRINTS)
        if hashlib.sha256(prints).hexdigest() != FIELD_SHA256:
            raise ValueError("Field cast changed. Review its provenance before release.")
        _inventory(assets, TONES)
    return cast, studio, restricted


def audit(public=False):
    """Check the source tree without modifying it. Return the studio review fingerprint."""
    return _check(ROOT, public)[1]


def prepare(project, public=False):
    """Only on build.stage's clean copy. Return the inventory hash of the packaged cast."""
    project = Path(project).resolve()
    if project == ROOT or (project / ".git").exists() or (project / ".godot").exists():
        raise ValueError("Expected a clean, unimported staging copy")
    if any(p.is_symlink() for p in project.rglob("*")):
        raise ValueError("Staging copy contains a symbolic link")
    cast, studio, restricted = _check(project, public, staged=True)
    # These are source plates, also present under drivers/ on field.
    # They never need a second import in a Steam package.
    field = project / "assets/field_cast"
    if field.exists():
        shutil.rmtree(field)
    if cast == "studio":
        return studio
    assets = project / "assets"
    credits = assets / "CREDITS.md"
    text = credits.read_text(encoding="utf-8")
    start = text.index("### Studio cast\n")
    end = text.index("## Night Shift ", start)
    # Unlink first, so a hard-linked staging copy cannot overwrite its source.
    for name in VOICES + PRINTS:
        (assets / name).unlink()
    for name in PRINTS:
        shutil.copyfile(FIELD / Path(name).name, assets / name)
    credits.unlink()
    credits.write_text(text[:start] + FIELD_NOTICE + text[end:], encoding="utf-8")
    # Also reject identical copies under another path, including files outside assets/.
    for path in project.rglob("*"):
        if path.is_file() and hashlib.sha256(path.read_bytes()).digest() in restricted:
            raise ValueError(f"Studio media left in field build: {path.relative_to(project)}")
    return _inventory(assets, PRINTS + TONES)[0]


def verify_pack(path, cast):
    """Read the pinned Godot 4.6 unencrypted PCK v3 directory after export."""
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
                entries[name] = (base + start, length)

            def prefix(name):
                offset, size = entries[name]
                return pack[offset:offset + min(4096, size)]

            if (b"steam_field_cast" in prefix("project.binary")) != (cast == "field"):
                raise ValueError("Steam cast feature does not match the selected edition")
            available = {p for p in entries if p.startswith("assets/audio/drivers/")}
            expected = {"assets/" + p + ".import" for p in VOICES} if cast == "studio" else set()
            if available != expected:
                raise ValueError("Packaged recordings do not match the selected cast")
            for name in PRINTS + TONES:
                # Liveries share the same basenames. Resolve the actual portrait's remap.
                remap = re.search(rb'path="res://([^"]+)"', prefix("assets/" + name + ".import"))
                if not remap:
                    raise ValueError("Missing import path for " + name)
                data = prefix(remap[1].decode())
                if name in PRINTS:
                    tag, _, width, height = struct.unpack_from("<4sIII", data)
                    if tag != b"GST2" or ((width, height) == (400, 400)) != (cast == "field"):
                        raise ValueError("Unexpected cast texture in pack: " + name)
        except (KeyError, struct.error) as exc:
            raise ValueError(f"Incomplete cast in PCK: {exc}") from exc


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--public", action="store_true", help="enforce the public studio release gate")
    try:
        fingerprint = audit(parser.parse_args().public)
        print("Selected Steam cast:", os.environ.get("JH_STEAM_CAST", "field"))
        print("Studio inventory SHA-256:", fingerprint)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))

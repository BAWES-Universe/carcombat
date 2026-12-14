"""Audit source assets before a Steam export. Use --record only after reviewing the listed files."""
import argparse
import csv
import hashlib
from io import StringIO
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BOOK = ROOT / "steam/media.csv"
COLUMNS = ("file", "source", "terms", "use", "sha256")
CC0 = "CC0-1.0"
WORK = "Junkyard Heat / assets/CREDITS.md"
EXTENSIONS = {".wav", ".ogg", ".mp3", ".ttf", ".otf", ".woff", ".png", ".bmp", ".jpg", ".jpeg",
              ".svg", ".webp", ".gif", ".ico", ".hdr", ".exr", ".glb", ".gltf", ".obj", ".mp4", ".ogv"}


def origin(path):
    if path.startswith("steam/art/"):
        return ("OpenAI generation from project renders / docs/STEAM_ART.md", "OpenAI terms / AI disclosure", "store only")
    if path.startswith("addons/SpacetimeDB/"):
        return ("Godot SpacetimeDB SDK / addons/SpacetimeDB/LICENSE", "MIT", "SDK")
    if not path.startswith("assets/"):
        raise ValueError("Add provenance for " + path)
    _, group, *parts = path.split("/")
    item = parts[0]
    if group in ("drivers", "challengers") or path == "assets/branding/grid_faces.png":
        return ("OpenAI illustrations / docs/STEAM_RIGHTS.md", "OpenAI terms / owner review / AI disclosure", "both")
    if group == "audio" and item == "drivers":
        return ("ElevenLabs / docs/STEAM_RIGHTS.md", "commercial plan and voice terms / owner review / AI disclosure", "both")
    if group == "fonts" and item == "black_ops_one.ttf":
        return ("Black Ops One / assets/fonts/BLACK_OPS_ONE_OFL.txt", "OFL-1.1", "both")
    if group == "fonts" and item.startswith("kenney_"):
        return ("kenney.nl/assets/kenney-fonts", CC0, "both")
    poly = ""
    if group == "hdri":
        poly = item.removesuffix(".hdr").removesuffix("_2k")
    elif group == "models" and item != "car_hero":
        poly = item
    elif group == "textures" and item != "frontier_flora.png":
        poly = {"rust_iron": "rusty_corrugated_iron", "concrete": "chipped_concrete", "sand": "coast_sand_01"}[item]
    elif group == "frontier" and item.endswith((".obj", ".jpg")):
        poly = item.split("_diff_")[0].split("_nor_")[0].removesuffix(".obj")
    if poly:
        return ("polyhaven.com/a/" + poly, CC0, "both")
    if group in ("branding", "frontier", "models", "maps", "textures", "night", "play", "livery", "ui", "audio", "fonts"):
        return (WORK, CC0, "both")
    raise ValueError("Add provenance for " + path)


def files(root):
    for directory in ("assets", "config", "scenes", "scripts", "spacetime_bindings", "addons/SpacetimeDB", "steam/art"):
        for path in (root / directory).rglob("*"):
            if path.is_symlink():
                raise ValueError("Symlink in build inputs " + str(path))
            if not path.is_file() or path.suffix in (".import", ".uid", ".md", ".txt") or path.name.startswith("."):
                continue
            if directory in ("assets", "steam/art") or path.suffix.lower() in EXTENSIONS:
                yield path


def inventory(root):
    result = StringIO()
    writer = csv.writer(result, lineterminator="\n")
    writer.writerow(COLUMNS)
    # WindowsPath sorting ignores case and autocrlf can change text assets
    # on checkout. Keep the same ledger on Windows CI and Linux.
    for file in sorted(files(root), key=lambda p: p.parts):
        name = file.relative_to(root).as_posix()
        data = file.read_bytes()
        if file.suffix.lower() in (".svg", ".obj", ".gltf", ".tres", ".gdshader"):
            data = data.replace(b"\r\n", b"\n")
        writer.writerow([name, *origin(name), hashlib.sha256(data).hexdigest()])
    return result.getvalue()


def check():
    expected = BOOK.read_text(encoding="utf-8")
    actual = inventory(ROOT)
    if actual != expected:
        changes = set(expected.splitlines()) ^ set(actual.splitlines())
        raise ValueError("Media review required before staging: " + ", ".join(sorted({p.split(",")[0] for p in changes})[:10]))
    return hashlib.sha256(actual.encode()).hexdigest()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--record", action="store_true", help="Replace local inventory. Inspect every changed row and its terms.")
    options = parser.parse_args()
    if options.record:
        BOOK.write_bytes(inventory(ROOT).encode())
    print("Reviewed media SHA-256", check())

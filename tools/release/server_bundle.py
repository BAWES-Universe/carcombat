"""Bundle a prebuilt, locked SpacetimeDB module for the owner. Never log in or publish."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile
import zipfile

from build import HERE, OUT, ROOT, project_version

MODULE = ROOT / "server/carcombat"
TARGET = "wasm32-unknown-unknown"
WASM = MODULE / "target" / TARGET / "release/carcombat.wasm"


def notices():
    """Use only the crates already cached by cargo build --locked, without running build scripts."""
    metadata = json.loads(subprocess.check_output([
        "cargo", "metadata", "--format-version", "1", "--offline", "--locked",
        "--filter-platform", TARGET,
    ], cwd=MODULE))
    texts = {}
    for crate in sorted(metadata["packages"], key=lambda p: (p["name"], p["version"])):
        if not crate["source"]:
            continue
        name = f"{crate['name']} {crate['version']}"
        folder = Path(crate["manifest_path"]).parent
        licenses = [p for p in sorted(folder.iterdir()) if p.is_file()
                    and p.name.upper().startswith(("LICENSE", "NOTICE", "COPYING"))]
        # convert_case 0.4 is a host-side dependency of the derive_more macro.
        # Its crates.io package has no license file and no code in the Wasm.
        if not licenses and name != "convert_case 0.4.0":
            raise ValueError(f"Check missing license files for {name}")
        for path in licenses:
            text = path.read_text(encoding="utf-8").strip()
            texts.setdefault(text, []).append(name)
    if not texts:
        raise ValueError("No locked dependency notices found")
    sections = ["Junkyard Heat - server module dependency notices"]
    for text, packages in texts.items():
        sections.append(", ".join(packages) + "\n\n" + text)
    return "\n\n".join(sections) + "\n"


def bundle():
    version = project_version()
    if not WASM.is_file() or WASM.is_symlink():
        raise ValueError(f"Run cargo build --locked --release --target {TARGET} in server/carcombat first")
    data = WASM.read_bytes()
    if not data.startswith(b"\0asm\x01\0\0\0") or not all(marker in data for marker in (
            b"__describe_module__", b"__call_reducer__", b"create_match", b"join_match")):
        raise ValueError("Expected a Junkyard Heat SpacetimeDB Wasm module")
    files = {"carcombat.wasm": data}
    for name, text in {
        "READ ME.txt": (HERE / "server.txt").read_text(encoding="ascii"),
        "Publish Maincloud.cmd": (HERE / "publish_maincloud.cmd").read_text(encoding="ascii"),
        "NOTICES.txt": notices(),
    }.items():
        files[name] = text.replace("@VERSION@", version).replace("\n", "\r\n").encode("utf-8")
    output = OUT / "dist"
    output.mkdir(parents=True, exist_ok=True)
    target = output / f"Junkyard-Heat-{version}-Maincloud.zip"
    with tempfile.TemporaryDirectory(dir=output) as directory:
        archive = Path(directory) / target.name
        with zipfile.ZipFile(archive, "w") as package:
            for name, content in files.items():
                entry = zipfile.ZipInfo(name)
                entry.create_system = 0
                entry.external_attr = 0x20
                package.writestr(entry, content, compress_type=zipfile.ZIP_DEFLATED)
        archive.replace(target)
    print(target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.parse_args()
    try:
        bundle()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.error(str(error))

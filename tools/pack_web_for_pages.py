#!/usr/bin/env python3
"""Pack a Godot web export so every file fits on Cloudflare Pages.

Pages rejects any uploaded file larger than 25 MiB. Godot 4's web engine
wasm is larger than that, so this replaces index.wasm with index.wasm.gz
and points index.html at tools/godot_wasm_loader.js, which decompresses it
in the browser.
"""

from __future__ import annotations

import gzip
import shutil
import sys
from pathlib import Path

PAGES_FILE_LIMIT = 25 * 1024 * 1024
LOADER_NAME = "godot_wasm_loader.js"
SCRIPT_TAG = f'<script src="{LOADER_NAME}"></script>'
ENGINE_TAG = '<script src="index.js"></script>'


def pack(directory: Path, limit: int = PAGES_FILE_LIMIT) -> None:
    directory = directory.resolve()
    wasm = directory / "index.wasm"
    html = directory / "index.html"
    for name in ("index.html", "index.js", "index.wasm", "index.pck"):
        if not (directory / name).is_file():
            raise SystemExit(f"Web export is missing {name} in {directory}")

    gz_path = directory / "index.wasm.gz"
    gz_path.write_bytes(gzip.compress(wasm.read_bytes(), compresslevel=9, mtime=0))
    wasm.unlink()

    loader_src = Path(__file__).with_name(LOADER_NAME)
    shutil.copyfile(loader_src, directory / LOADER_NAME)

    text = html.read_text(encoding="utf-8")
    if SCRIPT_TAG not in text:
        if ENGINE_TAG not in text:
            raise SystemExit(f"{html} has no {ENGINE_TAG} tag to attach the wasm loader to")
        text = text.replace(ENGINE_TAG, f"{SCRIPT_TAG}\n\t\t{ENGINE_TAG}", 1)
        html.write_text(text, encoding="utf-8")

    offenders = [
        f"{path.name} is {path.stat().st_size / (1024 * 1024):.1f} MiB"
        for path in directory.iterdir()
        if path.is_file() and path.stat().st_size > limit
    ]
    if offenders:
        raise SystemExit(
            "Cloudflare Pages only accepts files up to "
            f"{limit / (1024 * 1024):.0f} MiB. Still too large: {', '.join(offenders)}"
        )


def main(argv: list[str]) -> None:
    if len(argv) != 2:
        raise SystemExit(f"usage: {argv[0]} <web-export-directory>")
    pack(Path(argv[1]))


if __name__ == "__main__":
    main(sys.argv)

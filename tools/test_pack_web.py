#!/usr/bin/env python3
"""Checks the Pages packer without running Godot."""

from __future__ import annotations

import gzip
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import pack_web_for_pages as packer


HTML = """<!DOCTYPE html>
<html>
<body>
		<script src="index.js"></script>
</body>
</html>
"""


class PackWebForPagesTest(unittest.TestCase):
    def test_replaces_wasm_with_gzip_and_loader(self) -> None:
        wasm = b"\x00asm" + b"town-builder-engine" * 50
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            (directory / "index.html").write_text(HTML, encoding="utf-8")
            (directory / "index.js").write_text("/* engine */\n", encoding="utf-8")
            (directory / "index.pck").write_bytes(b"pck")
            (directory / "index.wasm").write_bytes(wasm)

            packer.pack(directory)

            self.assertFalse((directory / "index.wasm").exists())
            gz = (directory / "index.wasm.gz").read_bytes()
            self.assertEqual(gzip.decompress(gz), wasm)
            html = (directory / "index.html").read_text(encoding="utf-8")
            loader_at = html.index('<script src="godot_wasm_loader.js"></script>')
            engine_at = html.index('<script src="index.js"></script>')
            self.assertLess(loader_at, engine_at)
            self.assertTrue((directory / "godot_wasm_loader.js").is_file())

    def test_rejects_a_file_over_the_pages_limit(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            (directory / "index.html").write_text(HTML, encoding="utf-8")
            (directory / "index.js").write_text("/* engine */\n", encoding="utf-8")
            (directory / "index.pck").write_bytes(b"pck")
            (directory / "index.wasm").write_bytes(b"\x00asmxxxx")
            with self.assertRaises(SystemExit):
                packer.pack(directory, limit=8)

    def test_loader_script_parses(self) -> None:
        script = Path(__file__).with_name("godot_wasm_loader.js")
        subprocess.run(["node", "--check", str(script)], check=True)


if __name__ == "__main__":
    unittest.main()

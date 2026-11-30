#!/usr/bin/env bash
# Export the single-threaded Web build used by CI and Cloudflare Pages.
# Thread support stays off so the build runs on a static host without
# Cross-Origin-Opener-Policy or Cross-Origin-Embedder-Policy headers.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

godot_bin="${GODOT:-godot}"
out="${1:-$root/build/web}"

mkdir -p "$out"
echo "Exporting Web preset to ${out}/index.html"
"$godot_bin" --headless --path "$root" --export-release "Web" "$out/index.html"

test -f "$out/index.html"
test -f "$out/index.wasm"
test -f "$out/index.pck"
test -f "$out/index.js"

if grep -q "variant/thread_support=true" "$root/export_presets.cfg"; then
  echo "export_presets.cfg enables thread support. Keep variant/thread_support=false."
  exit 1
fi

if ! grep -q "const GODOT_THREADS_ENABLED = false;" "$out/index.html"; then
  echo "The web export enabled threads. Static hosting needs the single-threaded build."
  exit 1
fi

if ! grep -q "window.lumbriaResumeAudio" "$out/index.html"; then
  echo "index.html lacks the AudioContext resume helper (html/head_include). The web build would stay silent."
  exit 1
fi

# Pages rejects index.wasm (about 38 MiB). Pack it as gzip under 25 MiB.
python3 "$root/tools/pack_web_for_pages.py" "$out"

echo "Web export is ready in ${out}"

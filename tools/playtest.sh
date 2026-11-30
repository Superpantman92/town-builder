#!/usr/bin/env bash
# Headless AI-vs-AI playtest. Imports the project (so global classes resolve
# in --script mode) and runs tools/playtest.gd at full simulation speed.
#
#   ./tools/playtest.sh --map riverlands --seed 1000 --seeds 6 --minutes 45
#
# The JSON report goes to user://playtest/ (printed at the end). GODOT can
# point at a specific binary, like tools/run_tests.sh.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

godot_bin="${GODOT:-godot}"

# user:// must be writable in sandboxes and CI homes.
if [[ -z "${XDG_DATA_HOME:-}" || ! -w "${XDG_DATA_HOME}" ]]; then
	export XDG_DATA_HOME="$root/.test_user"
	mkdir -p "$XDG_DATA_HOME"
fi

echo "Importing project with ${godot_bin}"
"$godot_bin" --headless --path "$root" --import

exec "$godot_bin" --headless --path "$root" --script res://tools/playtest.gd -- "$@"

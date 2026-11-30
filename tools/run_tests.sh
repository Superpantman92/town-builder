#!/usr/bin/env bash
# Import the project and run GUT headless.
# Exits 0 when every discovered test passes, and non-zero otherwise.
# Also fails when GUT exits cleanly without running a test, which happens
# if the test directory or file prefix is wrong.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

godot_bin="${GODOT:-godot}"

# Godot's user:// data dir is not writable under some sandboxes (or CI homes).
# Tests that persist settings / fixture files need a writable user data home.
if [[ -z "${XDG_DATA_HOME:-}" || ! -w "${XDG_DATA_HOME}" ]]; then
	export XDG_DATA_HOME="$root/.test_user"
	mkdir -p "$XDG_DATA_HOME"
fi

echo "Importing project with ${godot_bin}"
"$godot_bin" --headless --path "$root" --import

log="$(mktemp)"
trap 'rm -f "$log"' EXIT

set +e
"$godot_bin" --headless --path "$root" -s addons/gut/gut_cmdln.gd -gexit >"$log" 2>&1
status=$?
set -e

cat "$log"

if [[ "$status" -ne 0 ]]; then
  echo "GUT exited with status ${status}."
  exit "$status"
fi

if ! grep -q "All tests passed" "$log"; then
  echo "GUT did not report that all tests passed."
  exit 1
fi

ran="$(grep -E '^Tests[[:space:]]+[0-9]+' "$log" | head -n 1 | awk '{print $2}')"
if [[ -z "${ran}" || "${ran}" -lt 1 ]]; then
  echo "GUT ran zero tests."
  exit 1
fi

echo "GUT passed ${ran} test(s)."

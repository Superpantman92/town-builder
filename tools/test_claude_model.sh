#!/usr/bin/env bash
# Checks the @claude model override without calling Claude.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
choose="$root/tools/claude_model.sh"

expect() {
  local want="$1"
  local text="$2"
  local got
  got="$("$choose" "$text")"
  if [[ "$got" != "$want" ]]; then
    echo "expected ${want} for [${text}], got ${got}" >&2
    exit 1
  fi
}

expect "claude-sonnet-5" "@claude add a tree"
expect "claude-sonnet-5" "@claude model: sonnet"
expect "claude-opus-5-5" "@claude please implement this
model: opus"
expect "claude-opus-5-5" "model:opus"
expect "claude-opus-5-5" "Model: Opus"
expect "claude-sonnet-5" "model: opus-experimental"
expect "claude-sonnet-5" "remodel: opus"

echo "claude model selection ok"

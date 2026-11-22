#!/usr/bin/env bash
# Checks /codex model and reasoning parsing without calling Codex.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
choose="$root/tools/codex_settings.sh"

expect() {
  local want="$1"
  local text="$2"
  local got
  got="$("$choose" "$text")"
  if [[ "$got" != "$want" ]]; then
    printf 'expected [%s] for [%s], got [%s]\n' "$want" "$text" "$got" >&2
    exit 1
  fi
}

expect $'model=gpt-6.2-sol\nreasoning=medium' "/codex add a tree"
expect $'model=gpt-6.2-sol\nreasoning=medium' "/codex model: gpt-5.3-codex"
expect $'model=gpt-6.2-sol\nreasoning=medium' "Recommended model: gpt-5-codex"
expect $'model=gpt-5.3-codex\nreasoning=medium' $'/codex implement the issue\nmodel: gpt-5.3-codex'
expect $'model=gpt-6.2-sol\nreasoning=high' $'/codex\nreasoning: high'
expect $'model=gpt-6.2-sol\nreasoning=low' "reasoning:low"
expect $'model=gpt-6.2-sol\nreasoning=high' $'model: gpt-6.2-sol\nreasoning: high'
expect $'model=gpt-6.2-sol\nreasoning=medium' "model: -m gpt-5-codex"
expect $'model=gpt-6.2-sol\nreasoning=medium' "reasoning: highest"

echo "codex settings selection ok"

#!/usr/bin/env bash
# Print the Claude model id for a trigger message.
# Sonnet is the default. A line or phrase "model: opus" selects Opus.

set -euo pipefail

text="${1:-}"
if printf '%s\n' "$text" | grep -Eiq '(^|[^[:alnum:]_])model:[[:space:]]*opus([^[:alnum:]_-]|$)'; then
  printf '%s\n' "claude-opus-5-5"
else
  printf '%s\n' "claude-sonnet-5"
fi

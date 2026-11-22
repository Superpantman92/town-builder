#!/usr/bin/env bash
# Print the Codex model and reasoning effort for a trigger message.
# Defaults: gpt-6.2-sol, medium.
# A line that starts with "model: <slug>" overrides the model.
# "Recommended model: ..." does not. "reasoning: high|low|medium" overrides effort.
# The model slug is restricted so a comment cannot change the command.

set -euo pipefail

text="${1:-}"
model="gpt-6.2-sol"
reasoning="medium"

parsed="$(printf '%s\n' "$text" | grep -Eio '^[[:space:]]*model:[[:space:]]*[A-Za-z0-9][A-Za-z0-9._-]{0,63}' | head -n 1 || true)"
if [[ -n "$parsed" ]]; then
  model="$(printf '%s\n' "$parsed" | sed -E 's/.*[Mm][Oo][Dd][Ee][Ll]:[[:space:]]*//')"
fi

if printf '%s\n' "$text" | grep -Eiq '(^|[^[:alnum:]_])reasoning:[[:space:]]*high([^[:alnum:]_]|$)'; then
  reasoning="high"
elif printf '%s\n' "$text" | grep -Eiq '(^|[^[:alnum:]_])reasoning:[[:space:]]*low([^[:alnum:]_]|$)'; then
  reasoning="low"
elif printf '%s\n' "$text" | grep -Eiq '(^|[^[:alnum:]_])reasoning:[[:space:]]*medium([^[:alnum:]_]|$)'; then
  reasoning="medium"
fi

printf 'model=%s\n' "$model"
printf 'reasoning=%s\n' "$reasoning"

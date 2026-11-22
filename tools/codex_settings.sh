#!/usr/bin/env bash
# Print the Codex model and reasoning effort for a trigger message.
# Defaults: gpt-5-codex, medium.
# "model: <slug>" and "reasoning: high|low|medium" override those defaults.
# The model slug is restricted so a comment cannot change the command.

set -euo pipefail

text="${1:-}"
model="gpt-5-codex"
reasoning="medium"

parsed="$(printf '%s\n' "$text" | grep -Eio '(^|[^[:alnum:]_])model:[[:space:]]*[A-Za-z0-9][A-Za-z0-9._-]{0,63}' | head -n 1 || true)"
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

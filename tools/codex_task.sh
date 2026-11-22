#!/usr/bin/env bash
# Run one owner-triggered Codex task and publish the result.
# ChatGPT subscription auth comes from CODEX_AUTH_JSON. This script never
# sets OPENAI_API_KEY or CODEX_API_KEY.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

: "${GH_TOKEN:?GH_TOKEN is required}"
: "${CODEX_AUTH_JSON:?CODEX_AUTH_JSON is not set. Add the ChatGPT auth.json secret.}"
: "${EVENT_NAME:?}"
: "${ISSUE_NUMBER:?}"

message_path="${CODEX_MESSAGE_PATH:-$(mktemp)}"
prompt_path="$(mktemp)"
trap 'rm -f "$prompt_path"' EXIT

export CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"
mkdir -p "$CODEX_HOME"
chmod 700 "$CODEX_HOME"
printf '%s\n' "$CODEX_AUTH_JSON" > "$CODEX_HOME/auth.json"
chmod 600 "$CODEX_HOME/auth.json"
printf '%s\n' 'cli_auth_credentials_store = "file"' > "$CODEX_HOME/config.toml"
chmod 600 "$CODEX_HOME/config.toml"

unset OPENAI_API_KEY CODEX_API_KEY || true

if ! jq -e '.auth_mode == "chatgpt" and ((.tokens.refresh_token // "") | length) > 0' "$CODEX_HOME/auth.json" >/dev/null; then
  echo "CODEX_AUTH_JSON must be a ChatGPT login file (auth_mode chatgpt, with a refresh token)." >&2
  exit 1
fi

settings="$(./tools/codex_settings.sh "${TRIGGER_TEXT:-}")"
model="$(printf '%s\n' "$settings" | sed -n 's/^model=//p')"
reasoning="$(printf '%s\n' "$settings" | sed -n 's/^reasoning=//p')"
echo "Codex model=${model} reasoning=${reasoning}"

mode="issue"
head_ref=""
head_repo=""
if [[ "$EVENT_NAME" == "pull_request_review_comment" ]]; then
  mode="pr"
elif [[ "$EVENT_NAME" == "issue_comment" ]]; then
  is_pr="$(gh api "repos/${GITHUB_REPOSITORY}/issues/${ISSUE_NUMBER}" --jq 'if .pull_request then "true" else "false" end')"
  if [[ "$is_pr" == "true" ]]; then
    mode="pr"
  fi
fi
if [[ "$mode" == "pr" ]]; then
  head_ref="$(gh pr view "$ISSUE_NUMBER" --json headRefName --jq '.headRefName')"
  head_repo="$(gh pr view "$ISSUE_NUMBER" --json headRepository,headRepositoryOwner --jq '.headRepositoryOwner.login + "/" + .headRepository.name')"
  if [[ "$head_repo" != "$GITHUB_REPOSITORY" ]]; then
    echo "Refusing to edit ${head_repo}. Codex only updates pull requests in ${GITHUB_REPOSITORY}." >&2
    exit 1
  fi
fi

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

if [[ "$mode" == "pr" ]]; then
  git fetch --no-tags origin "refs/heads/${head_ref}:refs/remotes/origin/${head_ref}"
  git checkout -B "$head_ref" "origin/$head_ref"
  work_branch="$head_ref"
else
  work_branch="codex/issue-${ISSUE_NUMBER}"
  git fetch --no-tags origin "refs/heads/main:refs/remotes/origin/main"
  if git fetch --no-tags origin "refs/heads/${work_branch}:refs/remotes/origin/${work_branch}"; then
    git checkout -B "$work_branch" "origin/$work_branch"
  else
    git checkout -B "$work_branch" origin/main
  fi
fi

export PROMPT_PATH="$prompt_path"
export CODEX_MODE="$mode"
export WORK_BRANCH="$work_branch"
python3 - << 'PY'
import os
from pathlib import Path

mode = os.environ["CODEX_MODE"]
number = os.environ["ISSUE_NUMBER"]
branch = os.environ["WORK_BRANCH"]
title = os.environ.get("ISSUE_TITLE", "")
body = os.environ.get("ISSUE_BODY", "")
trigger = os.environ.get("TRIGGER_TEXT", "")
path = os.environ.get("COMMENT_PATH", "")
line = os.environ.get("COMMENT_LINE", "")
lines = [
    "You are Codex working in the Town Builder repository.",
    "Follow AGENTS.md and CLAUDE.md. AGENTS.md is the source of truth.",
    "Use the Godot binary already on PATH. Run ./tools/run_tests.sh before you finish, and do not leave the tree with failing tests.",
    "Commit your changes with a clear message. Do not push, do not open a pull request, and do not dispatch CI. The workflow does that with the GitHub token.",
    "Do not read, print, or commit ~/.codex/auth.json. Do not use an OpenAI API key.",
    f"You are on branch {branch}.",
]
if mode == "issue":
    lines.append(f"Implement GitHub issue #{number}.")
else:
    lines.append(f"Update pull request #{number} on its existing branch.")
    if path:
        lines.append(f"The triggering review comment is on {path}" + (f" line {line}" if line else "") + ".")
lines.extend([
    "",
    f"Title: {title}",
    "",
    "Body:",
    body,
    "",
    "Trigger message:",
    trigger,
])
Path(os.environ["PROMPT_PATH"]).write_text("\n".join(lines) + "\n", encoding="utf-8")
PY

before="$(git rev-parse HEAD)"
set +e
codex exec \
  --dangerously-bypass-approvals-and-sandbox \
  --color never \
  -m "$model" \
  -c "model_reasoning_effort=${reasoning}" \
  --output-last-message "$message_path" \
  - < "$prompt_path"
codex_status=$?
set -e

if [[ -n "$(git status --porcelain)" ]]; then
  git add -A
  git commit -m "Apply Codex changes for #${ISSUE_NUMBER}"
fi

after="$(git rev-parse HEAD)"
pushed="false"
if [[ "$before" != "$after" ]]; then
  git push --set-upstream origin "HEAD:${work_branch}"
  pushed="true"
fi

if [[ "$mode" == "issue" && "$pushed" == "true" ]]; then
  existing="$(gh pr list --head "$work_branch" --state open --json number --jq '.[0].number')"
  if [[ -z "$existing" ]]; then
    title="${ISSUE_TITLE:-issue ${ISSUE_NUMBER}}"
    summary="Codex implemented this issue on \`${work_branch}\`."
    if [[ -s "$message_path" ]]; then
      summary="$(cat "$message_path")"
    fi
    set +e
    pr_output="$(gh pr create \
      --base main \
      --head "$work_branch" \
      --title "Codex: ${title:0:240}" \
      --body "$(printf 'Closes #%s\n\n%s\n' "$ISSUE_NUMBER" "$summary")" 2>&1)"
    pr_status=$?
    set -e
    if [[ "$pr_status" -ne 0 ]]; then
      compare_url="https://github.com/${GITHUB_REPOSITORY}/compare/main...${work_branch}?expand=1"
      echo "gh pr create failed. The branch is on the remote."
      printf '%s\n' "$pr_output" | sed -E 's/(token|authorization)[^[:space:]]*/[redacted]/Ig'
      note="$(printf 'GitHub Actions could not open the pull request. Open it from this compare link:\n\n%s\n' "$compare_url")"
      printf '\n%s\n' "$note" >> "$message_path"
      gh issue comment "$ISSUE_NUMBER" --body "$note" || echo "Could not post the compare link. ${compare_url}"
    fi
  fi
fi

if [[ "$pushed" == "true" ]]; then
  # A pull request opened or updated with GITHUB_TOKEN does not start CI.
  gh workflow run ci.yml --ref "$work_branch"
fi

if [[ ! -s "$message_path" ]]; then
  printf 'Codex finished with status %s and did not write a summary.\n' "$codex_status" > "$message_path"
fi

if [[ "$codex_status" -ne 0 ]]; then
  echo "codex exec exited ${codex_status}." >&2
  exit "$codex_status"
fi

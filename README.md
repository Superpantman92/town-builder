# Town Builder

A third-person small-town management sim with a Schedule 1 feel: hands-on and visceral, with big buttons, levers and satisfying sounds. You are the town leader, and you physically run the economy until it can be automated. Art is slightly cartoonish, like Schedule 1, Age of Empires or Civilization, with Overwatch-level polish as the aspiration.

The current design, roadmap and working conventions are in [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md). Technical architecture is summarised in [docs/TECH_DESIGN.md](docs/TECH_DESIGN.md). Agents working in this repo should follow [AGENTS.md](AGENTS.md).

## Requirements

- [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/) standard (GDScript). The version is pinned in `.godot-version`.
- Git.

## Open the project

1. Install Godot 4.7.2 and put the `godot` binary on your `PATH`, or set `GODOT` to it.
2. Open this folder in the Godot project manager, or run:

```bash
godot --path . --editor
```

The main scene is `scenes/main.tscn`. Press Play to see the island.

## Iron and the refinery

Mine the three blue-veined rocks clustered west of the town hall, inside the palisade, with Click or E. Mining strips the veins and leaves the rock in place. The veins reappear when the ore regrows. The hall's build board offers the refinery for 12 spendable planks and 8 spendable slabs. Place it inside the palisade and finish the construction site before loading ore.

Load ore into the hopper, then pull the **SMELT** lever or use **WORKER** to assign someone from the hall roster. The worker walks to the furnace and runs batches as long as there is ore and fuel. Each five-second batch costs one spendable plank and puts one ingot on the cooling bench. The hopper closes during a batch. Carry the finished ingot to the hall chute to unlock and increase spendable iron.

The refinery scene's `SmelterWorkPoint` marks where the assigned worker operates the furnace. The `OreHopper` and `BenchOutput` nodes are the handoff points for future ore feeding and ingot hauling.

## Rival towns and the bank

Brackenmoor and Fernhollow specialise in planks, Highcairn and Stonebridge in slabs, and Wyndlemere and Corrowick in iron ingots. At the Bank of Lumbria, the price board shows the latest rival order alongside the current stock and quotes. Each rival hall shows the town's population and how its treasury changed since the previous day.

Tune the economy with **Rival Settings** and **Rival Trade Seed** on Main. The default production per resident per day is 5 planks for timber towns, 4 slabs for quarry towns, or 3 ingots for mining towns, plus a quarter unit of each other good. Towns start with 4 residents and add one per day if they hold at least 40 gold per current resident, up to 16. The hall yard shows one walker per two residents, capped at eight.

From day 2, rivals visit the bank every 20–40 seconds while it is open. They keep two units of their main good, sell surplus at 80% of base price or higher, and top up other goods to two units if the price is at most 120% of base. Each order contains one to five units, subject to local stock, bank inventory, and available gold.

## Tests

[GUT](https://github.com/bitwes/Gut) 9.7.1 is vendored in `addons/gut`. From the repo root:

```bash
./tools/run_tests.sh
```

That imports the project headless and runs every `test_*.gd` script under `tests/`. The command fails if a test fails or if no test ran.

## Layout

- `scenes/` and `scripts/` — game scenes and GDScript
- `assets/` — art, audio, fonts
- `tests/` — GUT tests
- `tools/` — `run_tests.sh` and `export_web.sh`
- `addons/gut/` — test runner, left unmodified

## Continuous integration

`.github/workflows/ci.yml` runs on pull requests and on pushes to `main`:

1. Install Godot 4.7.2 and the matching export templates.
2. Import the project and run the tests.
3. Export a **single-threaded** web build to `build/web` and upload it as the `web` artifact.

Single-threaded is deliberate. A threaded web export needs `Cross-Origin-Opener-Policy` and `Cross-Origin-Embedder-Policy` headers, which plain static hosts do not send. This build does not need those headers. `./tools/export_web.sh` is the same export locally.

Cloudflare Pages accepts files up to 25 MiB. The Godot engine wasm is larger than that, so the export step gzip-compresses `index.wasm` and the page decompresses it in the browser before the engine starts. The published folder does not contain the uncompressed wasm.

## Deploy to Cloudflare Pages

The deploy job publishes the web artifact with Wrangler to the Cloudflare Pages project named `town-builder`. It runs only when **both** repository secrets exist. Until they do, the job prints a notice and succeeds, so CI stays green. Nothing is deployed and no preview comment is posted.

Add the secrets under **Settings → Secrets and variables → Actions → New repository secret**:

| Secret | Value |
| --- | --- |
| `CLOUDFLARE_API_TOKEN` | API token with **Account → Cloudflare Pages → Edit** on the account that should host the game. Create it at [Cloudflare API Tokens](https://dash.cloudflare.com/profile/api-tokens): Custom token, that permission, then include your account under Account Resources. That permission lets the workflow create the Pages project. |
| `CLOUDFLARE_ACCOUNT_ID` | The account ID from the Cloudflare dashboard (Workers & Pages, or any zone overview, right-hand side). |

What runs once those secrets exist:

| Event | Deploy |
| --- | --- |
| Push to `main` | Production deployment. The Pages production branch is `main`, so the live site updates. |
| Pull request from this repository | Preview deployment of the pull request branch. The workflow posts one comment on the PR with the preview URL, and updates that same comment on later pushes. |
| Pull request from a fork | Deploy is skipped. |

On the first deploy, the workflow runs `wrangler pages project create town-builder --production-branch main` when that project is not already in the account. Later deploys see that the name exists and continue. You can create it yourself instead: Pages project name `town-builder`, production branch `main`, and **Direct Upload** rather than a Git connection. A Git connection would build the repository a second time and fight this workflow.

The production site is [https://town-builder-7vg.pages.dev/](https://town-builder-7vg.pages.dev/). That hostname is the one Pages assigned to the `town-builder` project. Preview deploys are branch aliases of the same project, and the pull request comment links the exact URL Wrangler returns. Attach a custom domain from the Pages project when you want one.

No `_headers` file is required for this build. Leave `variant/thread_support` set to `false` in `export_presets.cfg`.

## Ask Claude

Superpantman92 can write `@claude` and a request in a new issue, an issue comment, a pull request review, or a pull request line comment. GitHub Actions then runs Claude Code. The workflow uses the repository secret `CLAUDE_CODE_OAUTH_TOKEN`, which is the owner's Claude subscription. It does not use an Anthropic API key, and a comment from anyone else does not start a run.

Sonnet is the default model. Put `model: opus` in the same message to use Opus. Only one Claude job runs at a time. A run stops after 100 turns or 45 minutes. Godot is installed first. Claude follows `AGENTS.md` and `CLAUDE.md`, runs the tests, commits and pushes early, and opens a pull request that closes the issue.

```text
@claude add a wood pile on the island, with a test
model: opus
```

## Ask Codex

Superpantman92 can write `/codex` and a request in a new issue, an issue comment, or a pull request line comment. Use `/codex`, not `@codex`. The `@codex` mention is claimed by the ChatGPT Codex Connector, which this repository does not use. GitHub Actions then runs the Codex CLI with the repository secret `CODEX_AUTH_JSON`. That secret is the ChatGPT sign-in file from `codex login`. The workflow does not use an OpenAI API key, and a comment from anyone else does not start a run.

The default model is GPT-6.2 Sol (`gpt-6.2-sol`) with reasoning `medium`. Put the override on its own line, starting with `model:` or `reasoning:`. A mention such as "Recommended model: …" does not change the model. `reasoning: high` or `reasoning: low` changes the effort. Only one Codex job runs at a time, and it stops after 30 minutes. Codex follows `AGENTS.md` and `CLAUDE.md`. On an issue it pushes `codex/issue-<number>` and opens a pull request that closes the issue. The repository setting **Allow GitHub Actions to create and approve pull requests** has to be on for that. If it is off, the job comments on the issue with a compare link instead of failing. On a pull request comment it updates that branch. The workflow then starts CI, because a pull request opened by the GitHub token does not start it on its own.

```text
/codex add a wood pile on the island, with a test
model: gpt-6.2-sol
reasoning: high
```

### Refresh `CODEX_AUTH_JSON`

The secret is the raw JSON from the ChatGPT login file, not an API key. On Windows that file is `%USERPROFILE%\.codex\auth.json`.

1. Install the Codex CLI (`npm install -g @openai/codex`) if `codex` is not already on your PATH. The Codex desktop app shares a login with the CLI only when credentials are stored in that file.
2. Create `%USERPROFILE%\.codex\config.toml` if needed and set `cli_auth_credentials_store = "file"`. Without that, Windows often keeps the login in Credential Manager and `auth.json` is missing even when the desktop app is signed in.
3. In a terminal, run `codex login` and choose ChatGPT, not an API key. If the desktop app is already signed in and `auth.json` already contains `"auth_mode": "chatgpt"` and a `refresh_token`, you can skip this step.
4. Open the file, confirm those two fields, and paste the whole file into the `CODEX_AUTH_JSON` Actions secret. Do not paste the file into chat or commit it.

Codex refreshes the access token while a job runs and writes the new tokens back to `auth.json` on the runner. GitHub-hosted runners are wiped after the job, so that refreshed file is not kept. The refresh token in the secret is reused next time. If a run starts failing with 401, or you sign in again on your PC (which can rotate the refresh token), replace the secret with the new file. Do not use the same `auth.json` in CI and on your PC at the same time. This repository is private; do not copy this secret into a public repository.

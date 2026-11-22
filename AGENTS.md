# Town Builder

Instructions for coding agents (Codex, Cursor, Claude Code, and others). Read this before changing the project.

## Vision

Town Builder is a 3D low-poly town builder and resource-collection game. The player is a town leader: gather resources, raise buildings, and expand a settlement. The feel to aim for is Valheim's sense of place with Age of Empires' town growth. Art is stylised low-poly with roughly Overwatch-level readability and detail.

The repo currently contains the foundation only: a settlement island, light, sky, and camera. Gameplay systems come in later tasks. Keep that island runnable while you add them.

## Engine

- Godot **4.7.2** stable, GDScript. The version is pinned in `.godot-version` and used by CI.
- Stay on GDScript. Do not add C# or switch engines.
- The project uses the **GL Compatibility** renderer so the editor, headless tests, and the web export all draw the same way. Godot's web export cannot run Forward+ or Mobile.

## Layout

| Path | Purpose |
| --- | --- |
| `scenes/` | Godot scenes. `scenes/main.tscn` is the main scene. |
| `scripts/` | GDScript attached to those scenes, plus later gameplay scripts. |
| `assets/` | Art, audio, and fonts. Empty aside from a placeholder until art lands. |
| `tests/` | GUT tests. Files must be named `test_*.gd`. |
| `addons/gut/` | Vendored GUT 9.7.1 (MIT, see `addons/gut/LICENSE.md`). Do not hand-edit it. Upgrade on purpose and record the version here. |
| `tools/` | Shell helpers for headless tests and the web export. |
| `build/` | Local export output. Gitignored. |
| `.godot-version` | Godot version CI installs. |
| `export_presets.cfg` | Web export preset. Commit it. |

Godot's import cache lives in `.godot/` and is gitignored. Commit `*.import` and `*.uid` files Godot writes next to resources.

## Coding style

- GDScript with static types on variables, parameters, and return values.
- Indent GDScript with tabs, matching the Godot editor and `.editorconfig`.
- `snake_case` for files, functions, and variables. `PascalCase` for `class_name`.
- Keep one responsibility per script. Prefer built-in nodes and resources until a pattern actually repeats.
- Use signals when systems need to talk. Avoid reaching across the tree with long hardcoded paths once a signal or a small autoload is clearer.
- Scenes and scripts stay in `scenes/` and `scripts/`. Tests stay in `tests/` and are not wired into the shipping scene.

## Tests

Every feature ships with tests where there is something meaningful to assert: rules, resource amounts, scene wiring, save data. A one-off visual tweak with nothing to assert does not need a test.

Run the suite headless from the repo root. `godot` on `PATH` must be 4.7.2 (or set `GODOT` to the binary):

```bash
./tools/run_tests.sh
```

The script imports the project, runs GUT, and fails if GUT exits non-zero, if it does not report that all tests passed, or if it ran zero tests. A wrong directory or prefix makes GUT exit 0 with nothing executed, so the extra check stays.

GUT reads `.gutconfig.json`. Add new tests as `res://tests/test_<feature>.gd` extending `GutTest`.

## Web export and CI

The shipping build is a **single-threaded** HTML5 export (`variant/thread_support=false`). That build runs on a static host, including Cloudflare Pages, without `Cross-Origin-Opener-Policy` or `Cross-Origin-Embedder-Policy` headers. Leave thread support off.

Cloudflare Pages rejects any file larger than 25 MiB. Godot's `index.wasm` is about 38 MiB, so `./tools/export_web.sh` runs `tools/pack_web_for_pages.py`, which replaces it with `index.wasm.gz`. `tools/godot_wasm_loader.js` is copied into the export and decompresses that file in the browser when the engine requests `index.wasm`. Keep that loader in front of `index.js`. Do not upload the uncompressed wasm.

```bash
./tools/export_web.sh
```

writes `build/web/`. The script checks that `index.html` contains `GODOT_THREADS_ENABLED = false` and that every published file is within the Pages size limit. `python3 tools/test_pack_web.py` covers the packer without launching Godot.

GitHub Actions (`.github/workflows/ci.yml`) runs on every pull request and every push to `main`:

1. Install the Godot version in `.godot-version`, including export templates.
2. Import the project and run `./tools/run_tests.sh`.
3. Export the web build and upload it as the `web` artifact.

The deploy job then publishes `build/web` to the Cloudflare Pages project `town-builder` when both `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` are set. It creates that project with Wrangler if it is missing. A push to `main` is the production deployment. A pull request from this repository is a preview deployment, and the workflow updates a single PR comment with the preview URL. Fork pull requests skip deploy. When either secret is missing, the job logs a notice and succeeds. Keep CI green. Do not merge a red workflow, and do not weaken a check to make it pass.

## Claude Code

Superpantman92 can start Claude Code by writing `@claude` in a new issue, an issue comment, a pull request review, or a pull request review comment. `.github/workflows/claude.yml` runs `anthropics/claude-code-action` with the `CLAUDE_CODE_OAUTH_TOKEN` repository secret (the Claude subscription). It does not use an Anthropic API key, and it ignores every other author. One run is in progress at a time. The job stops after 30 minutes or 30 turns. The model is Sonnet unless the same message contains `model: opus`.

When that workflow starts you, follow this file and `CLAUDE.md`. Godot is on PATH. Run `./tools/run_tests.sh` before you finish. Commit and push early and often. When you implement an issue, open a pull request whose body contains `Closes #<issue number>`. The job allows 100 turns and stops after 45 minutes.

## Codex

Superpantman92 can start Codex by writing `/codex` (not `@codex`) in a new issue, an issue comment, or a pull request review comment. `.github/workflows/codex.yml` installs the Codex CLI and signs it in with the `CODEX_AUTH_JSON` repository secret, which is the ChatGPT `auth.json` from `codex login`. It does not use an OpenAI API key. Comments from anyone else are ignored. One Codex run is in progress at a time, and the job stops after 30 minutes.

The default model is `gpt-6.2-sol` with reasoning `medium`. A line that starts with `model: <slug>` overrides the model. `reasoning: high` or `reasoning: low` overrides the effort. On an issue, Codex works on `codex/issue-<number>`, runs `./tools/run_tests.sh`, and the workflow opens a pull request that says `Closes #<number>`. If GitHub Actions is not allowed to open pull requests, the workflow comments on the issue with a compare link and still succeeds. On a pull request comment, it updates that pull request's branch. Because the pull request is opened with the GitHub token, the workflow then starts CI with `workflow_dispatch` so the preview deploy still runs.

When that workflow starts you, follow this file and `CLAUDE.md`. Commit the work and leave pushing and the pull request to the workflow. Do not read or print `~/.codex/auth.json`.

## Changing the Godot version

Update `.godot-version`, install matching export templates, re-import, and re-run the tests and the web export. GUT 9.7.1 tracks Godot 4.7.x. Check the GUT README before moving off 4.7.

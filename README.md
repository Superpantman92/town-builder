# Lumbria: Crowns & Roads

A real-time medieval town-management and army game in the browser, with a Travian feel and Catan vibes. You run one town against three AI rivals (the Baron, the Warlord and the Merchant) on a road map with two neutral forts and the Lumbria Exchange in the centre. Grow your fields and workshops, upgrade buildings, then march armies along the roads. Hold 3 of 4 towns to win.

The design is in [docs/GDD.md](docs/GDD.md). Agents follow [AGENTS.md](AGENTS.md). The previous game lives on branch `archive/town-builder-v1`.

## Status

Phase 1 of 4: world map, roads, data-driven buildings and units, the real-time economy, building upgrades with a build queue, the HUD and the Town panel. Military, battles, AI and diplomacy come next.

## Controls

| Input | Action |
| --- | --- |
| WASD / arrows, right-drag, screen edge | Pan the map |
| Mouse wheel | Zoom |
| H or Space | Focus your town |
| T, or click your town | Open the Town panel |
| Click a rival town | Show its name and owner |
| 1 / 2 / 4 buttons | Game speed |

## Run

Install [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/) (pinned in `.godot-version`) and run:

```bash
godot --path . --editor
```

The main scene is `scenes/main.tscn`.

## Test

```bash
./tools/run_tests.sh
```

Runs every `tests/test_*.gd` with the vendored GUT 9.7.1, headless. It fails if a test fails or none ran.

## Web build and CI

`./tools/export_web.sh` writes a single-threaded HTML5 build to `build/web/`, with the wasm gzip-packed for Cloudflare Pages. CI (`.github/workflows/ci.yml`) runs the tests and the web export on every pull request and push to `main`, and deploys to the Pages project `town-builder` ([live site](https://town-builder-7vg.pages.dev/)) when the Cloudflare secrets are set.

Superpantman92 can start Claude Code with `@claude` (add `model: opus` for Opus) or Codex with `/codex` in issues and pull requests. See AGENTS.md for details.

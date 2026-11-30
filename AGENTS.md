# Lumbria: Crowns & Roads

Instructions for coding agents (Codex, Cursor, Claude Code, and others). Read this before changing the project.

## Vision

Lumbria: Crowns & Roads is a real-time, Travian-like medieval town-management and army game with a Catan feel. It runs single player in the browser: the player's town against three AI rival towns (the Baron, the Warlord, the Merchant) on one road map with two neutral forts and the central Lumbria Exchange. Grow the economy inside and outside the walls, train armies, march them along real roads, raid, capture, trade and ally. Hold 3 of 4 towns to win.

The design source of truth is [docs/GDD.md](docs/GDD.md). Use its names and numbers. When you add or tune a number, write it into the GDD.

Work is split into phases. Phase 1 (this foundation) is the world map, road graph, data-driven definitions, economy simulation, building upgrades, and the HUD and Town panel. Phase 2 adds military and marching, phase 3 TABS-style battles, phase 4 intel, AI, trade, alliances, win flow and menu.

Architecture rules:

- Game rules live in pure-logic, scene-independent classes under `scripts/sim/` (`Town`, `Economy`, `RoadGraph`). They must stay unit-testable without a scene tree, so the AI can drive them later.
- Balance data lives in JSON under `data/` and is loaded by the `Defs` autoload (`scripts/core/defs.gd`). Do not hardcode costs or stats in scripts.
- The `Game` autoload (`scripts/sim/game_state.gd`) owns the towns and the world clock and emits signals. Scenes read from it and call into it; they do not hold game state.
- Art uses stylised low-poly Blender models with Godot primitive fallbacks. Visuals live in small scenes under `scenes/art/`.

## Engine

- Godot **4.7.2** stable, GDScript. The version is pinned in `.godot-version` and used by CI.
- Stay on GDScript. Do not add C# or switch engines.
- The project uses the **GL Compatibility** renderer so the editor, headless tests, and the web export all draw the same way. Godot's web export cannot run Forward+ or Mobile.

## Layout

| Path | Purpose |
| --- | --- |
| `data/` | JSON definitions: `resources.json`, `economy.json` (Phase E1: buildings, plots, Town Hall caps, outputs, raid/repair, speeds, start), `units.json`, `map.json`, `ai.json` (AI personalities, diplomacy, trade), `combat.json` (Combat v2: unit roles, counter matrix, stances, volleys, callouts, battle reports; read via `Combat`), `commanders.json` (Combat v3: commander names, traits, XP, wounds, veterancy, morale cascades; read via `Commander`), `terrain.json` (Combat v3: terrain types and the map's node / edge terrain; read via `Terrain`), `models.json` (model id -> `res://assets/models/*.glb` for `ModelLibrary`), `tactics.json` (issue #170: Focus target bias, Commit reserves reach, battle panel feed; read via `Tactics`), `diplomacy_ai.json` (issue #173: treaty lengths, AI judgement weights, personalities, betrayal, lord lines; read via `Treaties.cfg()`), `audio.json` (issue #177: adaptive music and ambient soundscape tuning; `MusicDirector.cfg()`), `atmosphere.json` (issue #177: day / night keys, winter tint, map overlay, road-node names; `DayNight.section()`), `late_game.json` (issue #195: wonders, royal titles, endgame crises; `LateGame.cfg()`), `trade_roads.json` (issue #202: caravans, route speed / risk, ambushes, escorts, embargoes, trade pacts; `TradeRoads.cfg()`), `chronicle.json` (issue #214: moment drama scores and lines, hero epithets, grievances; `Chronicle.cfg()`), `accords.json` (issue #219: peace terms, vassalage, marriages, hostages; `Accords.cfg()`). |
| `assets/fonts/` | Cinzel (headings) and Inter (body), both SIL OFL 1.1, licences next to them (`*-OFL.txt`). |
| `assets/icons/` | Flat placeholder SVG icons, one per action id and resource plus UI icons (`crest`, `trader`, `alert`, `log`) (`UiTheme.icon(id)`), imported at 2x. Swappable. No Unicode glyph icons. |
| `assets/models/` | Drop-in `.glb` models (see `docs/REDESIGN_ARMIES_UI.md` 2.7) with primitive fallbacks. Regenerate the procedural models with `tools/blender/export.py`. |
| `scenes/menu.tscn` | Main menu (run scene, `scripts/ui/main_menu.gd`): title over the orbiting map camera, 280x56 buttons New Game (difficulty, AI count 1-3, seed) / How to Play / Settings / Credits / Quit (hidden on web), a small Stress test debug button; `?stress=1` (web) or `-- --stress` auto-starts the stress test. |
| `scenes/main.tscn` | Match scene: 3D world map, camera, the Phase C match UI (`MatchUI`), warnings, offers, end screen. |
| `scenes/art/` | Placeholder low-poly visuals, one small scene each (town, fort, exchange, buildings, fields, trees, armies). |
| `scripts/core/` | Autoloads that are not game rules: `defs.gd` (`Defs`), `model_library.gd` (`ModelLibrary`, model ids from `data/models.json` with primitive fallback), `settings.gd` (`Settings`: volume, UI scale 80-150% via the root content scale, edge scroll, show hotkeys; persisted to `user://settings.cfg`) `sfx.gd` (`Sfx`: procedural click / disabled thunk on every button, on the `SFX` bus), and issue #177's `music.gd` (`Music` autoload: layered procedural soundtrack on the `Music` bus), `music_director.gd` (`MusicDirector`: pure mood state machine) and `synth_bake.gd` (`SynthBake`: incremental loop-safe procedural audio renderer), and issue #226's `audio_unlock.gd` (`AudioUnlock`: web-only "Click to enable sound" prompt that resumes the browser AudioContext through the `html/head_include` helper in `export_presets.cfg`). Buses come from `default_bus_layout.tres`, and web audio uses Stream playback (`audio/general/default_playback_type.web=0`); do not create buses at runtime. |
| `scripts/sim/` | Pure game logic: `town.gd`, `economy.gd`, `road_graph.gd`, `battle_sim.gd` (`BattleSim`, deterministic soldier simulation: walls, archer slots, breach, capture ring, near 10 Hz / far 5 Hz tick), `engagement.gd` (real-time map battle around a `BattleSim`: road, outskirts and SIEGE at a town's gate), `outskirts.gd` (field ring, raid loot, wall archers), `military.gd` (training, Blacksmith, combatant stats), `army.gd` (army entity: name, units, order + state machine, routes, ETA), `war.gd` (loot, burn, capture), `battle_result.gd`, `combat.gd` (`Combat`: roles, counters, stances, AI stance choice from `data/combat.json`), `battle_report.gd` (`BattleReport`: pure report builder), `commander.gd` (`Commander`: named commander, traits, XP / levels, wounds; veterancy and morale config helpers), `terrain.gd` (`Terrain`: battle-site terrain lookups), `intel.gd` (Watchtower intel, Spy Network / Royal Cartographers research, L4 town inspect), `diplomacy.gd` (relations, alliances), `trade.gd` (Market quick swap), `trade_board.gd` (player-to-player offers), `order_book.gd` (Market v3 standing asks), `save_game.gd` (`SaveGame`, issue #170: whole-match object-graph save / load, slots, autosave rotation), `battle_intel.gd` (`BattleIntel`: live battle panel data), `tactics.gd` (`Tactics`), `treaties.gd` / `diplo_judge.gd` / `lord_voice.gd` (issue #173: `Treaties`, `DiploJudge`, `LordVoice`), `late_game.gd` (`LateGame`, issue #195: wonders, titles, crises), `trade_roads.gd` (`TradeRoads`, issue #202: caravans on the road graph, escorts, ambushes, embargoes; `Game.trade_roads`), `state_hash.gd` (`StateHash`) and `replay.gd` (`Replay`) (issue #217: fixed `Game.TICK` steps, canonical `Game.state_hash()`, recorded player commands and replays; rules in `docs/DETERMINISM.md`, enforced by `tests/test_determinism_lint.gd`), `chronicle.gd` (`Chronicle`, issue #214: drama-scored moments, named heroes, grievances; `Game.chronicle`), `accords.gd` (`Accords`, issue #219: peace terms, vassals, marriages, hostages, inheritance claims; `Game.accords`), and the `Game` autoload `game_state.gd` (army API: `create_army`, `split_army`, `merge_armies`, `disband_army`, `issue_order`, `preview_order`, `army_cap`). |
| `scripts/ai/` | `ai_controller.gd`: one `AiController` per AI town, driven by `Game.step` when `Game.ai_enabled`. It forms armies and orders them through the same `Game.create_army` / `Game.issue_order` API as the player. `late_game_ai.gd` (`LateGameAi`, issue #195): personality wonders and titles for AI lords and the human-like bot. |
| `scripts/world/` | Scripts for the 3D map: camera, map builder, `engagement_layer.gd` (battle rings, markers, strength bars, one MultiMesh per unit type per team, pooled projectiles, breach dust, capture ring, raid progress, outskirts borders), `stress_test.gd` (300-unit FPS test page), town/fort visuals, `army_visual.gd` (2-abreast column, strategic banner token, order icon), `route_preview.gd` (dotted route + ETA chip), `build_highlights.gd` (build-mode plot markers: gold inside, green outside, red locked), `combat_callouts.gd` (pooled floating COUNTER! / SHIELD WALL / damage labels from `Game.combat_hit`), `plot_fire.gd` (`PlotFire`: CPU-particle flames, smoke, embers, capped flickering light, charred ground; blaze then smoulder on burned plots), issue #177's `day_night.gd` (`DayNight`: pure day / night curves), `atmosphere.gd` (`Atmosphere`: lighting, night lights, winter tint), `soundscape.gd` (`Soundscape`: pooled positional ambient loops) `map_overlay.gd` (`MapOverlay`: territory tint, terrain icons, road-node names) and issue #202's `caravan_layer.gd` (`CaravanLayer`: caravan carts, trade-routes overlay, caravan tooltip). |
| `scripts/ui/` | Phase C (docs/PHASE_C_ADDENDUM.md): `action_catalog.gd` (`ActionCatalog`, pure logic: selection -> button set, disabled reasons, hotkeys, army picker rows), `match_ui.gd` (top bar, Phase D floating bottom HUD per `docs/ref/ui_mockup_v1.png`: town card + queue bar / 5-column action grid / framed minimap, queue chips, toasts, target-mode hint bar, pop-ups), `ui_theme.gd` (`UiTheme`, the one Theme: gold-framed dark panels, `GoldButton` / `BigGold` call-to-action, `BigButton`, `TextLink`, `Card` variations), `action_button.gd`, `top_bar.gd`, `minimap.gd`, `queue_chips.gd`, `toasts.gd`, `info_text.gd`, `sub_modal.gd` (Build / Train / Research / Trade / Diplomacy / Info tabs: `build_tab.gd`, `military_tab.gd`, `diplomacy_panel.gd`), `army_picker.gd`, `army_form.gd`, `battle_report_panel.gd` (last 20 battle reports), `commanders_list.gd` (`CommandersList`: the Military tab's commanders, hire, assign, level-3 trait pick), `screen_panel.gd` (`ScreenPanel`, centred panel that always fits the scaled view) with `settings_panel.gd`, `new_game_panel.gd`, `how_to_play.gd`, `credits_panel.gd`; `pause_menu.gd`; `keybinds.gd` (`Keybinds`, the key list and its context groups); `save_load_panel.gd` (Save / Load slots), `battle_panel.gd` (live battle panel + mid-battle commands), `hotkey_overlay.gd` (F1 by default), `encyclopedia.gd` and `encyclopedia_catalog.gd` (searchable reference via ? and the pause menu), `context_hints.gd` (first-encounter links to the encyclopedia), `log_filter.gd` (event log categories); `lord_feed.gd` (`LordFeed`, issue #173: lord messages + AI proposal card); `hover_card.gd` (`HoverCard`, issue #177: enemy town hover card); `chronicle_scroll.gd` (`ChronicleScroll`, issue #214: end-screen parchment scroll); plus warning banner, offer popup, tutorial, end screen, main menu. |
| `docs/ref/` | Visual references. `ui_mockup_v1.png` is the Phase D UI target (layout and style; its numbers are only examples). |
| `docs/GDD.md` | Game design document, source of truth for names and numbers. |
| `docs/REDESIGN_ECONOMY_SLOTS.md` | Economy and build-slot redesign (E1 plots and economy, E2 units and gold, E3 intel and fog). Wins over the GDD. |
| `docs/REDESIGN_ARMIES_UI.md` | Armies / orders / map combat / UI redesign spec. Wins over the GDD where they differ. Phases A → B1 → B2 → C. |
| `tests/` | GUT tests. Files must be named `test_*.gd`. |
| `addons/gut/` | Vendored GUT 9.7.1 (MIT, see `addons/gut/LICENSE.md`). Do not hand-edit it. Upgrade on purpose and record the version here. |
| `tools/` | Shell helpers for headless tests, the web export, and the agent workflows. |
| `build/` | Local export output. Gitignored. |
| `.godot-version` | Godot version CI installs. |
| `export_presets.cfg` | Web export preset. Commit it. |

The old town builder is preserved on branch `archive/town-builder-v1`. Do not bring its code back.

Godot's import cache lives in `.godot/` and is gitignored. Commit `*.import` and `*.uid` files Godot writes next to resources.

## Coding style

- GDScript with static types on variables, parameters, and return values.
- Indent GDScript with tabs, matching the Godot editor and `.editorconfig`.
- `snake_case` for files, functions, and variables. `PascalCase` for `class_name`.
- Keep one responsibility per script. Prefer built-in nodes and resources until a pattern actually repeats.
- Use signals when systems need to talk. Avoid reaching across the tree with long hardcoded paths once a signal or a small autoload is clearer.
- Scenes and scripts stay in `scenes/` and `scripts/`. Tests stay in `tests/` and are not wired into the shipping scene. Test fixtures (such as the dummy `.glb`) live in `tests/fixtures/`.

## Tests

Every feature ships with tests where there is something meaningful to assert: rules, resource amounts, scene wiring, save data. A one-off visual tweak with nothing to assert does not need a test.

Run the suite headless from the repo root. `godot` on `PATH` must be 4.7.2 (or set `GODOT` to the binary):

```bash
./tools/run_tests.sh
```

The script imports the project, runs GUT, and fails if GUT exits non-zero, if it does not report that all tests passed, or if it ran zero tests. A wrong directory or prefix makes GUT exit 0 with nothing executed, so the extra check stays.

The script also fails when the `ObjectDB instances were leaked at exit` count is over `tools/leak_budget.txt` (0, issue #221). A new leak usually means a RefCounted cycle, such as two objects referencing each other or a lambda that captures its owner, or a signal that was never disconnected. `tools/save_fuzz.gd` fuzzes save -> load -> continue against straight runs (see `docs/DETERMINISM.md`).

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

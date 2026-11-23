# Town Builder — Technical Design

**Status:** draft, awaiting Super PantMan's review  
**Companion:** [Game design](GAME_DESIGN.md)

This file is the engineering plan for the vision in the game design document. It is written against the current repository: Godot **4.7.2** stable, GDScript, GL Compatibility, GUT 9.7.1, a single-threaded web export, and a foundation scene at `scenes/main.tscn`.

Anything marked **proposed** is a starting architecture, not a locked one. Numbers and combat constants live in the game design document; this file says where they belong in code.

---

## 1. Goals and constraints

- **Single-player first, multiplayer later.** The simulation must already be deterministic and authoritative-ready, so a server or lockstep host can run it later without a rewrite.
- **Simulation is not presentation.** Game rules tick in a serializable state object. Scenes, animations and HUD observe that state; they do not own it.
- **Data-driven definitions.** Units and buildings are Godot `Resource`s, not hardcoded dictionaries scattered through scene scripts.
- **Testable without a window.** Rules, travel, recall, combat, intel, GPM and save/load are GUT tests under `tests/`. Visual polish does not have to be unit-tested.
- **Web export stays single-threaded.** CI exports with `variant/thread_support=false` so the game can run on Cloudflare Pages without special COOP/COEP headers. The sim must not depend on `WorkerThreadPool`, additional threads, or `await` that assumes a second core.
- Stay on GDScript, Godot 4.7.2, and the GL Compatibility renderer, as required by `AGENTS.md`.

---

## 2. Current repository state

As of `main`:

- `scenes/main.tscn` + `scripts/main.gd` — a placeholder island, light, sky and camera. No gameplay systems, no autoloads.
- `tests/test_foundation.gd` — a smoke test for the foundation.
- GUT is vendored in `addons/gut`. `./tools/run_tests.sh` is the suite entry point.
- CI installs Godot 4.7.2, runs tests, and exports a single-threaded web build.
- There is no `docs/` folder yet. This file and the game design document introduce it.
- `README.md` and `AGENTS.md` still describe the previous walk-and-chop vision. They should be updated after this design is accepted; they are not changed in the same pull request as these docs.

In-flight work that this design must **not** touch: pull requests **#13** (island terrain) and **#15** (third-person player), and issues **#1–#8**. Those issues belong to the old Milestone 1 and will need re-scoping by Super PantMan.

The existing island scene is still valuable. **Proposed:** it becomes the capital view. The new simulation does not have to wait for #13 or #15 to merge.

---

## 3. Simulation versus presentation

**Proposed** split:

| Layer | Owns | Must not own |
| --- | --- | --- |
| **Sim** (`scripts/sim/`) | Treasury, plots, buildings, units, parties, routes, intel events, AI decisions, time, win/lose flags | Nodes, cameras, audio, input, tweens |
| **Data** (`scripts/data/` and `data/`) | `UnitDef`, `BuildingDef`, `NationDef`, `RouteDef`, tunables | Runtime state |
| **Session** (a small autoload) | Creating the sim, ticking it, save/load, applying player and AI commands | Drawing anything |
| **Presentation** (`scenes/`) | Capital view, world map, HUD, dispatch sheet, VFX, audio | Authoritative gold, travel progress, or combat rolls |

The sim exposes:

- a `GameState` that can be serialized to a `Dictionary` (and from it),
- a `tick(dt_sim: int)` (or a fixed-point / integer tick count — see §5),
- a `try_command(command)` that returns accepted / rejected, and is the **only** way players or AI change the world,
- a log of `SimEvent`s for the current tick (intel warning, battle resolved, building completed, loot arrived) so the UI can play feedback without polling every field.

Presentation reads `GameState` and the event log. It never writes gold, unit counts, or party progress directly.

This is what makes a later authoritative multiplayer host possible: the host runs `GameState` and accepts commands; clients interpolate presentation.

---

## 4. Proposed folder layout

```
data/
  units/        soldier.tres, archer.tres, horseman.tres
  buildings/    farm.tres, workshop.tres, library.tres
  nations/      player_home.tres, badenburgh.tres, ...
  balance.tres  global tunables (K_ATT, K_DEF, intel band, plot counts)
docs/
  GAME_DESIGN.md
  TECH_DESIGN.md
scenes/
  main.tscn              # current island; becomes capital view
  world_map.tscn
  ui/                    # HUD, dispatch sheet, intel toast, time controls
scripts/
  data/                  # Resource scripts: unit_def.gd, building_def.gd, ...
  sim/                   # pure rules, no Node (RefCounted / Resource)
    game_state.gd
    commands.gd
    economy.gd
    travel.gd
    combat.gd
    intel.gd
    ai/rival_ai.gd
  session/               # autoload(s) and save/load
    game_session.gd
  view/                  # presentation helpers that talk to the session
tests/
  test_economy.gd
  test_travel_recall.gd
  test_combat.gd
  test_raid.gd
  test_intel.gd
  test_time_scale.gd
  test_save_load.gd
  test_rival_ai.gd
```

Names are **proposed**. Keep one responsibility per script, `snake_case` files, `PascalCase` `class_name`s, and static types, as in `AGENTS.md`.

---

## 5. Tick system and time scale

**Proposed:** the simulation uses a fixed tick, not variable frame `delta`, for any rule that affects gold, travel, or combat.

- One sim tick = **250 milliseconds** of 1x game time (4 ticks per game second). Small enough for a 50% recall check and intel updates to feel fair; large enough that a long session is cheap to save and to test.
- Player time scale is a multiplier on how many sim ticks are consumed per real second: 0 (pause), 1, 2, 4, 8, and Fastplay (**proposed** 16, plus auto-pause on notable `SimEvent`s — see the game design).
- The session autoload, in `_process`, accumulates real time and runs `N = time_scale` ticks of fixed size. It must cap ticks per frame (for example 8–16) so a hitch cannot skip a recall window or flood the CPU on the web build. Leftover time carries over.
- Travel progress is stored as integer distance along a route, or as integer ticks remaining, not as a float that would drift.

**Do not** implement time scale by setting `Engine.time_scale` alone. That would also speed up UI tweens, input repeat, and audio in surprising ways, and it is harder to test. Drive the sim clock explicitly; let presentation animations keep their own real-time lengths unless we later decide they should sync.

**Critical test:** speeding up from 1x to x8 must not jump a party from 49% to 51% in a single frame without the player having had a chance to see a "last chance to recall" event. Either the tick cap plus an event at the 50% boundary handles this, or Fastplay auto-pauses on that event. The rule itself stays "recall is legal while progress < 50%."

---

## 6. Autoloads

The project currently has none. Keep the list short.

**Proposed:**

| Autoload | Responsibility |
| --- | --- |
| `GameSession` | Owns the live `GameState`, loads defs, applies commands from UI and AI, ticks the sim, raises signals for `SimEvent`s, save/load |

If `GameSession` gets noisy, a second `SimClock` autoload may be split out. Do not add a global `EventBus` "for everything" up front; prefer typed signals on `GameSession` and on view nodes.

`project.godot` will need the autoload entry when the session script lands, not as part of this documentation pull request.

---

## 7. Data-driven definitions

**Proposed** Resource types:

- `UnitDef` — id, display name, train cost, upkeep GPM, train time ticks, attack, defence, carry capacity, speed.
- `BuildingDef` — id, display name, category (agriculture / industry / science), gold cost, GPM, build time ticks, raidable stock rule.
- `NationDef` — id, display name, starting gold, starting plots, whether it is the player.
- `RouteDef` — from nation, to nation, length (in distance units or 1x travel ticks for a speed-1.0 party), later a land / sea flag.
- `BalanceDef` — combat `K_ATT` / `K_DEF`, intel band, plot counts, time-tick size, Fastplay settings.

Defs are `.tres` files designers (and Super PantMan) can tweak without touching GDScript. Code looks them up by id. Tests may construct defs in memory and should not depend on a particular art scene.

Until the resource-collection layer is designed, **do not** add wood / stone / iron fields "just in case" beyond a clearly unused comment in this document. Adding stub costs now would pretend the mechanic exists.

---

## 8. Game state and save / load

**Proposed** `GameState` contents (all serializable):

- Tick count, time-scale setting, a single `rng_seed` (even if Milestone 1 combat is deterministic and unused, later proxy rolls and map spawns will need it).
- For each nation: treasury (integer gold, **proposed** stored in hundredths of a gold if we ever need fractions; otherwise whole gold), plots, buildings (type, progress, inner/outer), unit pools at each base, training queue, relations scores.
- Parties: id, owner, composition, order, origin, destination, progress, recalled flag, loot carried, synced-with id (unused until Milestone 2).
- Intel knowledge per nation: which incoming parties they have been warned about, and the current estimate band.
- Map: nations, routes, later proxy camps.
- A compact event log, or at least enough to rebuild UI notifications after a load.

Save / load **proposed:** a JSON file (or a Godot `ConfigFile` / binary resource) written from `GameState.to_dict()` and restored with `GameState.from_dict()`. Version the schema (`save_version: 1`). A round-trip GUT test must be part of Milestone 1.

Gold, times and distances should be integers (or fixed-point integers) in the sim. Avoid `float` gold.

---

## 9. Commands, travel, combat, intel, raids

Every player or AI action is a command: `place_building`, `train_unit`, `cancel_train`, `dispatch_party`, `recall_party`, `set_time_scale`, and later `borrow`, `ally`, `fund_proxy`, `sync_parties`.

Commands are validated against `GameState` (enough gold, units at origin, recall legal only if progress < 50%, plot is the right inner/outer half, and so on) and either applied or rejected with a reason the UI can show.

Travel, combat, intel and raid resolution follow the game design document. They belong in `scripts/sim/` as pure functions or small types:

- `travel.gd` — progress, halfway, recall, remaining ticks (accounting for party speed).
- `combat.gd` — the proposed power formula, integer losses, success / failure.
- `intel.gd` — when a defender is first warned (50% with no upgrades), the honest 10–90% band, and tightening over remaining distance.
- raid resolution — loot up to carry capacity, destroy reached outer buildings, start the return march.

No scene node should reimplement these.

---

## 10. Determinism and multiplayer readiness

Milestone 1 is single-player, but the sim should already obey these rules:

- The same `GameState` + the same command list + the same seed produces the same later state, tick for tick.
- Combat and intel bands do not use unseeded `randf()`. If any roll is added later, it consumes a RNG owned by `GameState`.
- Iteration over dictionaries in sim code must be stable (sort keys, or use arrays / id lists).
- Do not hash object identity, pointer order, or node tree order into the rules.
- `to_dict()` / `from_dict()` is the snapshot we would later send as a host state, or hash for a desync check.

We are **not** building networking in Milestone 1. We are refusing architectures that would have to be thrown away to add it (sim in node `_process` with floats, hidden state in the AI's scene, non-serializable closures, thread-local combat).

---

## 11. AI interface

The Milestone 1 rival is a module that, at most once per sim tick (or every N ticks), reads `GameState` and returns zero or more **commands**. It must not mutate state itself.

That keeps the AI honest, testable ("given this state, the rival issues a raid command"), and replaceable with a remote player's commands later.

---

## 12. Presentation notes

- **Capital view:** reuse `scenes/main.tscn`. Add wall mesh / markers and inner versus outer plot gizmos. Building placement clicks issue `place_building` commands.
- **World map:** a clearer, zoomed-out view of islands, routes and party markers. Clicking a neighbour opens the dispatch sheet.
- **HUD:** bound to `GameSession` signals and a simple pull of `GameState` each frame is fine at this scale. Show gold, net GPM, upkeep, time controls, incoming intel.
- Cameras and input stay in presentation. The old third-person walker is out of scope here and must not be required to play Milestone 1.

Because the web build is single-threaded and runs in a browser, keep per-frame work small: a handful of nations and parties is trivial, but do not scan the whole tree or rebuild meshes every frame.

---

## 13. Testing with GUT

Every Milestone 1 rule in the game design should have a test, including at least:

- GPM accumulates; upkeep drains; construction spends gold and occupies the correct inner/outer plot; a sixth outer building is rejected when the outer half is full.
- Dispatch starts a party; travel reaches destinations in the expected tick count at speed 1.0 and at horseman speed.
- Recall succeeds at 49% and is rejected at 50% and above.
- A recalled party rejects a new attack order until it arrives home.
- Time scale x2 / x4 / x8 consumes the right number of ticks; Fastplay (once defined) auto-pauses on the expected events; a scale-up cannot silently skip the 50% recall boundary without an event.
- Undefended raid: no attacker losses, loot up to carry capacity, only reached outer buildings destroyed, party returns.
- Defended raid: the combat formula's losses and success / failure match the documented constants.
- Intel: no warning before 50% with no upgrades; at 50%, source is unknown; the first band matches the 10–90% rule and always contains the true power; the band tightens as distance shrinks.
- Rival AI issues legal commands only, and will train and raid in a fixture state.
- `to_dict` / `from_dict` round-trips a mid-raid save.

Tests construct `GameState` in memory. They should not open `main.tscn` unless they are specifically testing scene wiring.

Run them with `./tools/run_tests.sh`. Keep CI green.

---

## 14. Web export and the single-thread constraint

Still required:

- `export_presets.cfg` leaves `variant/thread_support` false.
- No sim work on a worker thread. No `Mutex` around `GameState` "for later."
- Avoid huge hitches: cap ticks per frame, keep save files small, and do not hitch the browser on a battle between a few dozen units.
- The existing wasm gzip packer and Cloudflare Pages size limit are unchanged. These docs add no art budget that should blow that limit; low-poly remains the right scale.

Headless tests and the editor already share the GL Compatibility renderer with the web build. Keep it that way.

---

## 15. Milestone 1 technical slice

Build in roughly this order, each slice shipping tests:

1. `GameState`, defs, tick clock, gold / GPM / upkeep, inner and outer plots, place farm / workshop / library.
2. Units, training queue, dispatch, travel, recall, time scale (including the 50% boundary).
3. Combat, raid loot and destroy, return march.
4. Intel warnings and tightening estimates.
5. One rival AI on a small map with routes, including a Badenburgh-calibrated 4m30s mixed-party trip.
6. Capital view + world map + HUD + dispatch sheet + intel toasts, wired only through commands and signals.
7. Save / load.

Milestone 2 systems (bank, alliances, navy, proxies, capture, intel upgrades) should be mentioned in command and state types only as reserved ids if that genuinely reduces churn; otherwise leave them out until they are built.

---

## 16. Open technical questions

1. Tick length: is 250 ms the right fixed step, or is 1 second simpler for a Travian-like game?
2. Gold as whole integers versus hundredths?
3. Save format: JSON in `user://` is the proposal; is a Godot Resource preferable?
4. One autoload or a clock plus a session?
5. Should Fastplay skip forward to the next event (rather than running at x16) for very long travel times?
6. How much of the in-flight terrain work in pull request #13 should the capital view expect? This design does not depend on merging it.
7. Will a later authoritative multiplayer mode be lockstep (shared commands) or server-owned state? The sim plan above supports either, but networking code should not be started until that is chosen.

Resource collection, when designed, should arrive as new defs, new commands, and new sim modules — not as logic embedded in the capital scene.

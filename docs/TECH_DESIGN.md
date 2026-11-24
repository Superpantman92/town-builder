# Town Builder — Technical Design

**Status:** current architecture as of 24 November 2026, after issue #33 / pull request #36.  
**Companion:** [Game design](GAME_DESIGN.md)

This is a short map of the code that is actually in `main` today. It is not the Travian-era technical design on parked pull request #16; that document is obsolete.

If this file and `AGENTS.md` disagree on vision, follow [GAME_DESIGN.md](GAME_DESIGN.md). `AGENTS.md` remains the source of truth for engine, style, tests, and the web export.

---

## Engine and shipping build

- Godot **4.7.2**, GDScript, version pinned in `.godot-version`.
- **GL Compatibility** renderer, so the editor, headless GUT tests, and the web export all draw the same way.
- Shipping build is a **single-threaded** HTML5 export (`variant/thread_support=false`) on Cloudflare Pages. Threaded web exports need COOP/COEP headers that a plain static host does not send.
- Production: [https://town-builder-7vg.pages.dev/](https://town-builder-7vg.pages.dev/). Each in-repo pull request gets a preview alias of the same Pages project.
- Cloudflare Pages rejects files over 25 MiB, so `./tools/export_web.sh` gzip-compresses `index.wasm` and a small loader decompresses it in the browser.

---

## Layout

| Path | Role |
| --- | --- |
| `scenes/main.tscn` | The playable scene. Most gameplay issues edit this file, which is why only one issue should be in flight at a time. |
| `scenes/` | Player, peasant, perimeter walls, harvestable tree, drop-off, scattered props, character visual. |
| `scripts/` | GDScript for those scenes, plus `scripts/sim/` for the mesh-free town rules. |
| `assets/models/nature/` | Artlist broadleaf GLB and its preview. |
| `tests/` | GUT tests, named `test_*.gd`. |
| `tools/` | `run_tests.sh`, `export_web.sh`, and the Pages wasm packer. |

---

## Simulation versus presentation

`TownSim` owns the economy without meshes: `TownStock`, `TreeRecord`s, `WorkerAgent`s, and gate-aware routing. Scene nodes bind to that state and present it. Tests can construct a `TownSim` and step it with `advance(delta)`.

- **`TownStock`** — session-only wood total. Emits `wood_changed`. `add_wood` and `try_take_wood` are the only mutators. There is no persistence yet.
- **`TreeRecord`** — one tree's growth and harvest. Stages: standing, falling, stump, sapling. Defaults: yield 3, fall 1.2 s, regrow 20 s. `take_logs` is shared by the lumberjack and the player.
- **`WorkerAgent`** — explicit task state (idle, walk, chop, fall, buck, pick up, walk to drop-off, deposit, return for logs). Default chop 5.5 s, buck 4.0 s, carry bundle 1. The agent does not move itself; the peasant body walks toward `current_waypoint()` and writes `position` back.
- **`TownSim`** — caps workers at 4. `claim_nearest_tree` prefers trees inside the yard and will wait on the inside supply rather than send a yard worker outside while a claimed or regrowing yard tree still exists. `plan_route` detours through `gate_point` when a path crosses the wall. Only one worker is placed in the scene today.

---

## Perimeter

`PerimeterWalls` (`scripts/perimeter_walls.gd`) is a circular palisade of instanced stake meshes.

- `inner_radius` is **17.25 m** (the walkable yard).
- `is_inside_perimeter(world_position)` is a radius check that also stops at the gate line.
- Gate API: `gate_center` (local, at ground level), `gate_outward` (local +Z / `Vector3.BACK`), and `gate_point(distance)` (a world point along that direction; a negative distance is inside).

Stakes are still placeholder cylinders. A future Artlist stake model should replace the mesh without changing this API.

---

## Characters

`CharacterVisual` is the shared chunky low-poly humanoid (head, torso, arms, legs, optional hat, cape and axe). Owners call `update_motion(horizontal_speed, delta)` every physics frame. It has a procedural idle / walk / run cycle, plus `chopping` / `chop_swing` and `carrying` poses. The leader and the peasant share the same scene and recolour clothes from exported palette values.

The player (`scripts/player.gd`) is a third-person `CharacterBody3D` with a mouse-orbited camera, walk 4.5 m/s, sprint 7.5 m/s, and a fall reset. Carry capacity is 1. `pick_up_log`, `drop_log`, `is_carrying` and `can_carry_more` are the hooks interactables call. The crosshair is still in the scene until issue #34 lands.

---

## Trees and the forest

- **`HarvestableTree`** presents a `TreeRecord`: the Artlist broadleaf at about 4.2× scale, a topple animation from the base, a short placeholder trunk while the lumberjack bucks, ground logs, and trunk-only collision. After #33 the yard trees sit far enough inside the wall that the larger canopy does not overlap it.
- **`ScatteredProps`** instances the same `tree_broadleaf.glb` mesh as a forest MultiMesh (scale 4.2, with size jitter), plus placeholder rocks, in cullable patches. `scatter_radius` is 117 m (about a 234 m woodland). A clearing and a gate lane are kept empty.
- Decorative forest trees are not harvestable. Only the authored yard trees (and any later outside harvestables) go through `TreeRecord`.

---

## Interaction (issue #30)

`Interactable` is a duck-typed contract, not a Godot interface. An implementer joins the `interactable` group in `_ready()` and defines:

- `can_interact(actor) -> bool`
- `prompt_text(actor) -> String`
- `interact(actor) -> void`
- optional `interact_position() -> Vector3` when the aim / range point is not `global_position`

`Interactor` picks the one target `E` will act on: a ray from the active camera first, then the nearest valid candidate within 2.5 m. `HarvestableTree` (bucked ground logs) and `DropOff` (the log pile: deliver if carrying, take if empty-handed and the pile has stock) already implement it. Town centre buttons, chutes and levers should use the same contract.

The player can also drop a carried log at their feet when there is no target, which spawns a `dropped_log` that is itself interactable.

---

## Tests

GUT 9.7.1 is vendored in `addons/gut`. Run `./tools/run_tests.sh` from the repo root. Coverage today includes foundation, characters, the player, perimeter walls, the large map, the lumberjack / felling loop, the worker sim, and the interaction contract. Keep this suite green; do not weaken a check to make CI pass.

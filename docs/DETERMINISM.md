# Simulation determinism and replays (issue #217)

A match is a pure function of **(seed, settings, player commands on their ticks)**.
Same seed + same commands on the same ticks = the same match, bit for bit. That gives
bug reproduction from a seed, fair "same seed" challenges, and replays.

## Rules for sim and AI code (`scripts/sim/*`, `scripts/ai/*`)

1. **Fixed ticks.** The world only advances in `Game.TICK` (0.1 s of game time) steps via
   `Game.advance_tick()`. Live play feeds frame time into an accumulator (`Game._process`)
   and runs whole ticks; the frame delta never reaches the sim. Speed (1x / 2x / 4x, replay
   1x / 4x / 16x) only changes how many ticks run per real second.
2. **Seeded randomness only.** Use `Game.rng` or a named sub-RNG owned by a sim object and
   seeded from the match seed in its `reset()` / constructor (`trade_roads.rng`,
   `treaties.rng`, `sieges.rng`, each `AiController.rng`, each `BattleSim.rng`, ...). Never
   the global `randf` / `randi` / `randomize` / `Array.shuffle` / `Array.pick_random`.
3. **No wall clock, frame counts, instance ids or camera state** in sim decisions.
4. **Dictionary iteration** is insertion-ordered in Godot 4 and the save restores
   dictionaries in the same order, so iterating is deterministic. Do not key a decision on
   something that varies between runs (object ids, hashes of objects).
5. **Floats:** the sim is single-threaded and steps in identical slices, so the same
   operations run in the same order on the same machine/build. Do not make step sizes depend
   on anything outside the sim.

`tests/test_determinism_lint.gd` greps the sim and AI folders for the banned calls above,
checks every `RandomNumberGenerator.new()` file also seeds it, and checks `Game` never
steps on the frame delta.

## State hash

`Game.state_hash()` (`StateHash.of`) walks the same object graph as `SaveGame` (every script
variable of `Game` and every object it reaches) with **sorted dictionary keys and property
names** and hashes it with SHA-256 (first 64 bits, hex). Left out: the camera
(`view_point`, `has_view`), `speed`, the replay recorder / playback, the hash trace itself and
per-session flags (`SaveGame.SKIP_GAME_VARS`).

Every `Game.HASH_EVERY_TICKS` ticks (10 s of sim time) the hash is appended to
`Game.hash_trace` and emitted as `state_hashed`. The playtest harness prints it with
`--hash-trace`:

```bash
./tools/playtest.sh --seeds 1 --minutes 15 --map riverlands --hash-trace
```

`tests/test_determinism.gd` asserts identical hash streams for 15 sim minutes on Classic and
Riverlands for the same seed run twice and for save -> load -> continue vs straight through.

## Replays

* **Recording.** The 69 public `Game` command functions (build, train, research, army
  create / split / merge / orders, stances, commanders, trade, bank, diplomacy, treaties,
  wonders / titles, edicts, siege orders, ...) call `_record_command(name, args)` as their
  first line. A call is recorded when it comes from outside the sim step (not the AI), is not
  nested in another recorded call (a `CommandGuard` RefCounted local tracks the depth), and no
  replay is playing. Each entry is `{tick, t (clock), cmd, args}`; args are stored with
  `var_to_str` so ints / floats / dictionaries keep their types through JSON.
* **File.** At match end (or `Game.save_replay()`) the recording is written to
  `user://replays/<seed>.json` with the settings, the 10 s hashes, `end_tick` and `end_hash`.
  The recorder is saved with the match, so save -> load keeps recording.
* **Playback.** "Watch replay" on the end screen calls `Game.start_replay(r)`: a fresh
  `new_game` with the recorded settings, then each tick applies the commands stamped with that
  tick before stepping. The HUD is read-only (spectator mode: input disabled, a `ReplayBar`
  with Pause and 1x / 4x / 16x; keys 1 / 2 / 3 and Space). When the end tick is reached,
  `replay_finished(matched)` reports whether the end-state hash equals the recorded one.
  `Game.run_replay(r)` runs one headless (tests).

## Nondeterminism found and fixed

| # | Where | Problem | Fix |
| --- | --- | --- | --- |
| 1 | `Game._process` | The live game stepped the sim by the **frame delta** (`step(delta * speed)`), so a match depended on frame timing and speed changes; nothing could be replayed. | Fixed 0.1 s ticks from an accumulator (`advance_tick`), max 64 ticks per frame. |
| 2 | `Game._step_engagements` | A battle's tick rate (near 10 Hz / far 5 Hz) followed the **camera distance**, so where the player looked changed battle results. | The tick rate follows the sim: fights with a player army, or sieges of a player site, run near; AI-only fights run far. Visual LOD reads the camera through `Game.view_far(e)` instead of `sim.far`. |
| 3 | `SaveGame.state_hash` | Hashed the snapshot in **dictionary insertion order**, so equal states could hash differently. | `Game.state_hash()` / `StateHash` sorts keys and property names. |
| 4 | `SiegeWarfare.reset()` | Its RNG was only seeded by callers after `reset()`; a fresh `SiegeWarfare` started from an unseeded generator. | `reset(seed)` seeds it (match seed x 31 + 212, same stream as before). |
| 5 | `Game.new_game` | `latest_battle_pos` was **not reset** between matches, so a new match carried the previous match's last battle position (found by the replay test: the hash streams differed until the first battle). | Reset with `has_latest_battle`. |
| 6 | `Game.new_game(-1)` | Picks a seed with `randomize()`. | Kept on purpose (only picks the seed; recorded in the replay). Allow-listed in the lint. |
| 7 | `Game.new_game` (issue #221) | `_log_last_at` (event-log merge window) was **not reset** between matches, so the second match of a session could merge or split log lines differently from a fresh session. Found by `tests/test_save_fuzz.gd::test_new_game_resets_everything`. | Reset next to `_log_last_text`. |

Audited and clean: all other RNGs (`Game.rng`, AI controllers, human-like bot, battles,
commanders, world events, quiet spell, treaties, lord voice, late game, trade roads, map gen)
are seeded from the match seed; no `Time` / `OS` timers in sim decisions (only the save
header's `saved_unix` stamp); no global random calls.

## Limits

* Determinism holds for one build on one platform. Floating-point results can differ between
  CPU architectures or engine versions, so replays are tied to the game version.
* `Game.step(dt)` with arbitrary `dt` still exists for tests and tools; only the tick path
  (`advance_tick`) is replay-exact.

## Save/load fuzzing (issue #221)

`tools/save_fuzz_runner.gd` runs a match straight through, then again with saves to a real
slot file (`SaveGame.save_to` / `load_from`) at random ticks. Each save is loaded into a
*different* match before continuing, and the 10 s hash streams and end hashes are compared. If they
diverge, it diffs the canonical state trees (`StateHash._canon_root`) and prints the first
differing variable paths.

```bash
godot --headless --path . --script res://tools/save_fuzz.gd -- --minutes 25 --saves 4 --seed 11
```

Covers every map style x difficulty plus campaign mission 1 (`--only <label>` filters).
`tests/test_save_fuzz.gd` runs a 4-minute, 2-save version of the same thing in CI, and also
checks that `new_game` after a match equals `new_game` in a fresh session.

# Town Builder — Game Design

**Status:** current vision, 24 November 2026  
**Companion:** [Technical design](TECH_DESIGN.md)

This is the source of truth for the game's design. It replaces the earlier "Valheim meets Age of Empires" pitch in the README and `AGENTS.md`, and it supersedes the Travian-style strategy docs that only exist on parked pull request #16. Those files are obsolete and should not be followed.

How to read this file:

- Rules Super PantMan has already set are written as decisions.
- Anything still open for sign-off — in particular the town centre v1 layout and some costs — is marked **proposed**.
- The README and `AGENTS.md` opening paragraphs are stale until they are updated to match this document. Prefer this file.

---

## 1. Pitch

Town Builder is a third-person small-town management sim with a Schedule 1 feel. It is hands-on and visceral, with big buttons, levers, dials and satisfying sounds. You are the town leader, and you physically run the economy: hauling wood to artisans, collecting tax, carrying iron to the refinery and pulling a lever, then taking the result to the blacksmith. That work is gradually automated, so your hands come off the loop as the town grows.

The aspiration is Overwatch-level polish: bold, readable shapes, clear feedback, and a world that feels good to walk through and to operate.

---

## 2. Pillars

1. **Hands-on physical economy.** Resources are things you can pick up, carry and drop into machines. Important actions are physical: a chute, a button, a lever, a dial.
2. **Automation as progression.** The town starts with you in the loop. Levers, workers and later systems take jobs off your hands, one at a time.
3. **A self-sufficient base.** The starting yard should support the core loop so the player does not need to leave. Trees inside the walls respawn. Going outside is a choice, with more risk.
4. **Readable cartoony art.** Slightly cartoonish, like Schedule 1, Age of Empires or Civilization. Low-poly, clear silhouettes, no historical accuracy.

---

## 3. Core loops

Wood is the first loop and the one that is playable today.

### 3.1 Workers

There are up to four workers:

- Two inside the walls: one chops, one carries.
- Two outside the walls: the same jobs, later vulnerable to raids.

The sim already caps the town at four workers (`TownSim.MAX_WORKERS`). Only one lumberjack is placed in the yard today. Spawning the rest, and the inside/outside split, is still ahead (see the roadmap).

### 3.2 The felling loop

1. The lumberjack walks to a standing tree and chops slowly (about 5.5 seconds).
2. The tree topples from its base (about 1.2 seconds) and leaves a short trunk so the worker stays visible.
3. The lumberjack bucks it into logs (default yield 3, about 4 seconds).
4. Logs are carried one at a time to the drop-off pile at the edge of the yard.
5. Inside trees then regrow (stump, then sapling, then standing; about 20 seconds).

Workers path through the gate when a job crosses the palisade. The yard lumberjack prefers trees inside the walls and will wait for the inside supply rather than wander out while a yard tree is still claimed or growing back.

### 3.3 The player and wood

The player can grab and carry wood with `E`:

- Pick up a bucked log at a felling site, or take one from the pile.
- Carry one log at a time (carry capacity is 1).
- Deliver it back to the pile, or drop it at your feet if nothing interactable is in range.
- The lumberjack and the player share the same stock and the same ground-log counters, so whoever claims a log first gets it.

A prompt shows what `E` will do. This same "press E" contract is how the town centre console should work later.

### 3.4 Progression

**Proposed.** Each stage stays unlocked once reached. A centred announcement and a sound mark the unlock, and a short bounce calls attention to the new controls.

| Stage | Unlocks when | Unlocks |
| --- | --- | --- |
| 1 Settlement | Start | Chopping, hauling, deposit chute, Spawn Worker, Autopilot lever, Lumber yard plaque |
| 2 Workshop | Lumber yard finished | Masonhouse plaque, stone mining and readouts, plank withdrawal |
| 3 Iron | Masonhouse finished and 8 slabs delivered to the hub | Refinery plaque, iron readout, ore mining, ingot withdrawal |
| 4 Crafts | First ingot delivered to the hub | Artisan and Blacksmith plaques, tools and weapons readouts, Issue Tools button |
| 5 Trade | Blacksmith or Artisan finished | Caravan board, Bank of Lumbria opens, gold readout, and tax collection |
| 6 Defence | One full day has elapsed since Trade unlocked | Barracks plaque, training dummy, and raid beacon. Raids become eligible. |

The thresholds live in `TownProgress.STAGES`. Deliveries count toward the milestone even after the materials are spent. The Defence timer starts at the time of day when Trade unlocks.

---

## 4. Town centre hub

**Proposed v1, awaiting Super PantMan's sign-off.** Do not file a build issue for this until it is approved.

A chunky wooden hall sits in the middle of the base, with a physical console out front. It is the place where town resources actually land, and the first taste of automation.

The hall building (`scenes/props/town_hall_building.tscn`) is a timber-framed longhouse: stone plinth, log and plaster walls, a steep red shingle roof with crossed gable horns, iron-banded doors under a canopy with a TOWN HALL sign, lit windows, banners, a smoking chimney and a ridge flag. It stands behind a small forecourt, where the army forms up when ordered to defend the centre, and the console stands out front. The building and the forecourt are no-build zones; the land either side of the hall stays buildable.

- **Deposit chute.** Walk up carrying logs and drop them in. A dial on the console ticks up the town's wood.
- **Big red Spawn Worker button.** Costs wood (**proposed:** 10). Pops out a new peasant, up to four. The first two work inside the walls; the next two go outside, where they will be vulnerable to raids later.
- **Autopilot lever.** Off: carriers drop logs at the pile and you haul them to the hub yourself. On: carriers deliver all the way to the hub.
- **Stock board.** Readouts show wood, workers, lumberhouse storage, and autopilot status. Iron is a greyed-out placeholder, and gold stays greyed out until taxes are collected.

Later, the barracks, trade and taxes hang off this same console.

---

## 5. Military

Not built yet, except for the leader's sword, which is in progress.

- The **barracks** builds foot soldiers, ranged units and siege weapons, shows an army summary, and gives orders: defend the centre, defend the perimeter, or attack.
- The **leader has a sword.** Scroll up draws it; scroll down sheathes it. You cannot draw it while carrying wood, and picking up wood sheathes it automatically. The on-screen crosshair is removed as part of the same change (issue #34, in progress).
- The player can join raids, but there is little benefit. The base should remain the place where the game is won.

---

## 6. World

- The playable map is about 240 m across. A woodland of trees and rocks surrounds a circular wooden-stake palisade with a single gate. The yard's inner radius is 17.25 m.
- Six AI towns, **single-player only**. You can trade with them, raid them or capture them. Alliances let you call for aid.
- **Win by owning three towns.**
- Current focus is town and battle mechanics only. Do not start AI towns, trade, or the win condition until the yard, the hub and the army loop are in place.

---

## 7. Art and assets

Style: slightly cartoonish low-poly, in the neighbourhood of Schedule 1, Age of Empires and Civilization. No historical accuracy. Overwatch-level readability and polish is the target, not visual complexity.

Asset targets for anything new:

- Format: GLB, origin at the base, Y-up.
- Budget: under about 5,000 triangles; 1,000–3,000 for instanced trees.
- Textures: 1024 px JPEG or PNG. No Basis textures (the web export uses the GL Compatibility renderer).

Super PantMan generates assets in Artlist (or sometimes in the Claude app) and hands over GLBs. GitHub builders cannot access Artlist.

### In the repo today

- `assets/models/nature/tree_broadleaf.glb` — Artlist broadleaf, 2,954 triangles, three embedded 1024×1024 JPEGs, origin at the trunk base, native height 1.90 units. Recommended uniform scale is about 4.2 (roughly 8 m tall, canopy radius about 3.85 m). Harvestable yard trees and the instanced forest both use this mesh, as of issue #33 / pull request #36.
- Wooden stake and log models are still placeholders. Those are the next Artlist assets expected from Super PantMan.

---

## 8. Current state

As of 24 November 2026 (Europe/London). Production build: [https://town-builder-7vg.pages.dev/](https://town-builder-7vg.pages.dev/).

### Merged and playable

| Feature | Issue | Pull request |
| --- | --- | --- |
| Third-person town leader | #17 | #20 |
| Basic perimeter walls | #18 | #21 |
| Peasant lumberjack: chop a tree and carry wood to a drop-off | #19 | #22 |
| Larger map with trees and rocks, circular wooden-stake palisade | #23 | #24 |
| Bigger base, trees inside the walls, respawn | #25 | #27 |
| Humanoid characters with arms and legs, walk cycle, and a crosshair | #26 | #28 |
| Felling loop (fall, buck into logs, carry to the pile); trees and log pile moved to the base edge | #29 | #31 |
| Player grabs and carries wood with E | #30 | #35 |
| Artlist broadleaf tree model (asset file) | — | #32 |
| Artlist tree used for harvestable and forest trees | #33 | #36 |

The yard now has the larger Artlist canopy. Trees sit far enough inside the wall that they do not overlap it, with trunk-only collision and a clear route to the gate and the log pile.

### In progress

- **#34 — Leader sword.** Scroll up draws the sword, scroll down sheathes it, and the crosshair is removed. Claude is building this now. You cannot draw the sword while carrying wood; picking up wood sheathes it.

### Queued

Nothing is formally filed after #34. Town centre v1 (section 4) is the next design piece, and it is still waiting on Super PantMan's sign-off.

### Parked or obsolete

- Issues **#1–#8** — the old Valheim / Age of Empires Milestone 1. Leave them alone.
- Open pull requests **#13** (early island terrain), **#15** (early third-person character, superseded by #17 / #20), and **#16** (Travian-era design docs). Do not merge or treat #16 as current design.

---

## 9. Roadmap

**Proposed** order, skipping work that has already landed:

1. Sword draw / sheathe and remove the crosshair (#34, in progress).
2. Town centre v1, once Super PantMan signs off on section 4.
3. Artlist stake and log models, once they are supplied, then swap them in the same way as the tree.
4. Worker spawning from the hub, up to four, with the inside / outside split.
5. A second resource: iron, a refinery lever, and a blacksmith.
6. Tax collection (hands-on, through the hub).
7. Barracks, army summary, and orders (defend the centre, defend the perimeter, attack).
8. Raids that can hit the outside workers.
9. Six AI towns.
10. Trade and alliances (including calling for aid).
11. Capture, and the win condition of owning three towns.

---

## 10. Working conventions for builders

These conventions protect the subscription budget and keep the web build playable. Follow them when filing or implementing work.

- **One issue at a time.** Almost every gameplay change touches `scenes/main.tscn`, so two builders on two issues will clash. Start the next issue only after the previous one is merged.
- **Tests.** Ship GUT tests with every behavioural change (`./tools/run_tests.sh`). The suite lives under `tests/` and must stay green.
- **Web export.** The game must run in the GL Compatibility, single-threaded HTML5 export, deployed to Cloudflare Pages. Every pull request from this repository gets a preview deployment; a push to `main` updates production.
- **Issue structure.** Each build issue should include Goal, Acceptance criteria, Scope notes, and a Recommended model. Keep issue bodies free of builder trigger text (see below).
- **How a builder is started.** Only Superpantman92 can start a run, and only from a comment, not from the issue body, a commit message, or a pull request description. To start Claude Code, Superpantman92 comments a mention of the Claude bot (Sonnet is the default; ask for Opus with extended thinking when the work is architectural). To start Codex, Superpantman92 comments the Codex slash command (default model `gpt-6.2-sol` at medium reasoning; ask for high reasoning on tricky work). Alternate between the two when both are free. Those literal trigger strings must never be written in this document, in issue bodies, in commit messages, or in pull request text, because they start a paid-subscription run.
- **Subscription tokens only.** Builders use the owner's Claude and ChatGPT subscriptions via repository secrets. Never add a paid API key or any other billed usage.
- **Engine.** Godot 4.7.2, GDScript only, as pinned in `.godot-version`. Follow `AGENTS.md` for coding style, tests, and export details, but treat this file as the design source of truth.

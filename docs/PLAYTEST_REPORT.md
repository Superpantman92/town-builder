# Playtest report — round 1

Branch: `deepseek/balance`. Engine: Godot 4.7.2.

This is the first balance round measured with the new headless playtest harness. The
harness runs full AI-vs-AI matches through the real `Game` autoload and
`AiController`, samples every 60 s of game time, and reports economy, armies,
combat v2 counters/stances, raids, captures and the Market v3 order book.

## How to run the harness

```bash
# Wrapper imports the project first, then runs at full sim speed.
GODOT=/workspace/godot/godot ./tools/playtest.sh --seeds 6 --minutes 30

# Direct form (import once first so the global class cache exists).
godot --headless --path . --import
godot --headless --script res://tools/playtest.gd -- --seeds 6 --minutes 30
```

Options: `--seeds N`, `--minutes M`, `--seed-base N`, `--difficulty easy|normal|hard`,
`--player-idle`. Defaults are 6 seeds × 30 min.

Output:

- `user://playtest/playtest_<timestamp>.json` (and `latest.json`). On Linux with the
  wrapper's sandbox fallback this is under `.test_user/godot/app_userdata/.../playtest/`.
- A printed markdown table. Each run records per-town stock (wood/stone/iron/grain/gold),
  Town Hall and building levels, garrison/away unit counts, army count, grain and gold
  balance, starvation/desertion events, time to TH2/TH3, battles and outcomes, unit
  types in winning/losing armies, counter hits by role, stance usage, raids/tiles/loot,
  captures, Market fills/ask ratios/bank fallback and the match winner.
- JSON shape: `meta`, `aggregate`, `runs[]` (`seed`, `duration_s`, `match_over`,
  `samples[]`, `summary`, `towns`).

There is one small smoke test: `tests/test_playtest_smoke.gd` (1 seed, 3 minutes,
asserts the report keys). It is not wired into shipping scenes.

**Player AI note:** the production game has no "player AI" flag. The harness adds an
`AiController` for the player's owner to `Game.ai`, so all four towns play to win.
`--player-idle` leaves the player town idle instead. This is recorded in the JSON
`meta.player_ai`.

**Instrumentation:** `OrderBook` now emits `trade_filled(buyer, seller, resource,
units, gold, bank)` for every order-book fill, including the Bank fallback. The
harness listens to it; this is the only production script change in this round.

## Round-1 baseline

6 seeds (1000–1005) × 30 min, player AI on. All 24 towns stayed at Town Hall 1.

| seed | length | winner | battles | raids | tiles | loot g | captures | market fills | bank fills | starved | deserters | TH2 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1000 | 30m | — | 1 | 3 | 4 | 22 | 0 | 0 | 0 | 0 | 0 | — |
| 1001 | 30m | — | 1 | 4 | 6 | 32 | 0 | 0 | 0 | 0 | 0 | — |
| 1002 | 30m | — | 0 | 4 | 10 | 58 | 0 | 0 | 0 | 0 | 1 | — |
| 1003 | 30m | — | 0 | 4 | 13 | 64 | 0 | 0 | 0 | 0 | 0 | — |
| 1004 | 30m | — | 1 | 3 | 7 | 31 | 0 | 0 | 0 | 0 | 0 | — |
| 1005 | 30m | — | 3 | 4 | 6 | 32 | 0 | 0 | 0 | 0 | 0 | — |

Aggregate baseline:

| metric | baseline |
| --- | --- |
| battles / match | 1.0 (6 total, all road) |
| attacker / defender wins | 2 / 4 (4 decisive) |
| raids / tiles / loot | 22 / 46 / 239 g |
| captures / winners | 0 / 0 of 6 |
| towns reaching TH2 / TH3 | 0 / 24, 0 / 24 |
| units trained | slinger 578, footman 6, spearman 6 |
| unit types in winning armies | footman 18, slinger 52, spearman 3 |
| stances on armies | balanced 5, skirmish 8 |
| counter hits by role | slinger 151, infantry 13 |
| counter / volley tags | 164 / 144 |
| Market order-book fills / bank fills | 0 / 0 |
| trade-board completions | 791 |
| ask books sampled | 0 liquid, 186 dry |
| starvation / grain desertions / gold desertions | 0 / 1 / 0 |
| grain-negative town samples | 117 / 744 (15.7%) |
| avg final units / town | 19.8 |
| avg final gold / town | 31 |
| buildings present | iron_mine 0 / 24, archery_range 0 / 24 |

## Problems found

1. **The economy hard-stalls at Town Hall 1.** No town reached TH2 in 30 minutes.
   The opening built no iron mine, so the 128 iron for TH2 could not be produced, and
   `ai_bank_sell` liquidates every resource above `ai_bank_reserve` (40), so wood never
   approaches the 384 needed for TH2. The plot cap is full at 7 with six opening
   buildings; no spare plot for a range or siege workshop.
2. **Almost no battles, no captures, no winner.** Six battles in six matches, all road
   fights; zero sieges or captures. The AI never builds a Siege Workshop or trains
   siege, so `choose_mode` never unlocks capture. Defender won 4 of 6 fights and no
   match produced a 3-town winner.
3. **One-unit meta:** 578 of 590 trained units (98%) were slingers. No bowmen because
   no Archery Range existed; footmen/spearmen were almost never affordable against the
   3 g slinger.
4. **Combat v2 stances were mostly unused.** Only balanced and skirmish appeared; no
   army ever chose Aggressive (threshold 1.8 was above every attack ratio) or Shield
   Wall.
5. **Market v3 order book did nothing.** Zero fills and zero Bank fallback in 186
   sampled ask books. The default reserve is `max(50, 25% of storage cap)`, while AI
   stock hovers at 40–50, so no ask ever has available units. The trade board is busy
   (791 completions) but the order book is not.
6. **No economy pressure.** No starvation, one grain desertion, 15.7% of town samples
   with negative grain balance, and no town was eliminated. Combined with the TH1
   stall, the 30-minute match is a static skirmish rather than an escalating game.

## Changes made

All balance edits are in `data/ai.json`, `data/combat.json` and `data/units.json`.
No building data in `data/economy.json` and no `scripts/ui/` files were touched.

### 1. AI opening: iron mine + archery range (`data/ai.json`)

`opening` now has `woodcutter, quarry, iron_mine, market, farm, barracks,
archery_range` (was `woodcutter, quarry, market, farm, barracks`), and
`max_producers_by_town_hall` is `[5, 6, 8]` (was `[4, 6, 8]`).

Reason: without an iron mine the 128-iron TH2 cost is unreachable; without a range
there is no bowman. Both were present in **0/24** baseline towns.

### 2. AI aggression (`data/ai.json`)

| field | before | after |
| --- | --- | --- |
| `raid_ratio` | 1.2 | 1.05 |
| `capture_ratio` | 1.8 | 1.7 |
| `min_army` | 6 | 5 |
| Baron `attack_ratio` | 2.5 | 1.8 |
| Warlord `attack_ratio` | 1.2 | 1.1 |
| Merchant `attack_ratio` | 1.5 | 1.3 |
| Baron / Warlord / Merchant `army_share` | 0.5 / 0.8 / 0.6 | 0.7 / 0.9 / 0.7 |

Reason: armies existed but rarely left home (1 battle per match). Sending a larger
share, with a lower required power ratio, produced more contact without changing unit
stats.

### 3. AI build and training weights (`data/ai.json`)

| field | before | after |
| --- | --- | --- |
| `town_hall` weight (all personalities) | 3 | 8 |
| `archery_range` weight | 1–2 | 2–3 |
| `barracks` weight (Merchant) | 2 | 3 |
| `siege_workshop` weight (Warlord) | 1 | 2 |
| `gold_reserve_min` | 12 | 2 |
| `gold_wage_reserve_minutes` | 3 | 1.5 |
| slinger train weight | 2–3 | 0 |
| footman / spearman / bowman | 1–2 / 2 / 1–3 | 4–6 / 4–5 / 1–3 |

Reason: 3 g slingers were the only unit the AI could afford; a 12 g reserve blocked
7 g footmen. Raising the Town Hall weight makes the AI take TH2 as soon as it is
affordable (it still is not, see the next rounds). Slinger training is disabled
deliberately so the AI saves for a real mixed army; the slinger remains available to
the player and to any future AI profile that weights it.

### 4. Combat v2 counter and stance tuning (`data/combat.json`)

| field | before | after |
| --- | --- | --- |
| infantry vs spear | 1.25 | 1.05 |
| spear vs infantry | 0.85 | 1.05 |
| slinger vs infantry | 1.35 | 1.10 |
| slinger vs spear | 1.25 | 1.00 |
| AI `defensive_below` | 0.9 | 1.0 |
| AI `aggressive_above` | 1.8 | 1.5 |

Reason: the slinger was cheap and beat the melee units it should lose to; spearmen had
no target on the roster (there is no cavalry unit) and were strictly worse than
footmen. The stance thresholds now let a favourable raid go Aggressive and a
slightly-outmatched defender go Shield Wall.

### 5. Unit stat tuning (`data/units.json`)

| unit | before | after |
| --- | --- | --- |
| Footman damage | 10–14 | 11–15 |
| Spearman damage | 9–13 | 10–14 |
| Slinger HP / damage / accuracy / interval | 70 / 6–8 / 0.50 / 1.5 s | 65 / 5–7 / 0.48 / 1.6 s |
| Bowman HP / accuracy | 70 / 55% | 75 / 58% |

Reason: give the melee line a small edge and remove the slinger's cost-to-power
advantage. These are combat stats only; unit purchase costs and upkeep remain in
`data/economy.json` and were not changed.

## Results after the changes

6 seeds (1000–1005) × 30 min, same harness command.

| seed | length | winner | battles | raids | tiles | loot g | captures | market fills | bank fills | starved | deserters | TH2 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1000 | 30m | — | 3 | 7 | 12 | 48 | 0 | 0 | 0 | 0 | 0 | — |
| 1001 | 30m | — | 2 | 5 | 8 | 32 | 0 | 0 | 0 | 0 | 0 | — |
| 1002 | 30m | — | 3 | 7 | 12 | 46 | 0 | 0 | 0 | 0 | 0 | — |
| 1003 | 30m | — | 5 | 8 | 15 | 59 | 0 | 0 | 0 | 0 | 0 | — |
| 1004 | 30m | — | 3 | 6 | 15 | 61 | 0 | 0 | 0 | 0 | 7 | — |
| 1005 | 30m | — | 2 | 7 | 16 | 64 | 0 | 0 | 0 | 0 | 0 | — |

Before → after:

| metric | baseline | round 1 | change |
| --- | --- | --- | --- |
| battles / match (total) | 1.0 (6) | 3.0 (18) | ×3 |
| attacker / defender wins | 2 / 4 | 5 / 13 | more contact |
| decisive battles | 4 | 16 | ×4 |
| raids / tiles / loot | 22 / 46 / 239 g | 40 / 78 / 310 g | +82% / +70% / +30% |
| owners winning a battle | merchant 5, player 1 | baron 7, player 6, merchant 4, warlord 1 | all four |
| captures / winners | 0 / 0 | 0 / 0 | unchanged |
| towns reaching TH2 / TH3 | 0 / 24, 0 / 24 | 0 / 24, 0 / 24 | unchanged |
| units trained | slinger 578, footman 6, spear 6 | bowman 281, footman 111, spear 15, slinger 0 | varied |
| winner army types | footman 18, slinger 52, spear 3 | footman 116, bowman 77 | melee + archers |
| loser army types | footman 11, slinger 27 | footman 69, bowman 42 | — |
| stances | balanced 5, skirmish 8 | aggressive 15, balanced 18, skirmish 6 | aggressive now used |
| counter hits by role | slinger 151, infantry 13 | archer 195, infantry 53 | counters shifted to archers |
| counter / volley tags | 164 / 144 | 248 / 182 | +51% / +26% |
| Market order-book fills / bank | 0 / 0 | 0 / 0 | unchanged |
| trade-board completions | 791 | 756 | flat |
| ask books sampled | 0 liquid, 186 dry | 0 liquid, 186 dry | unchanged |
| starvation / grain / gold desertions | 0 / 1 / 0 | 0 / 7 / 0 | slightly worse |
| grain-negative town samples | 117 / 744 (15.7%) | 155 / 744 (20.8%) | slightly worse |
| avg final units / town | 19.8 | 10.2 | smaller but fight more |
| avg final gold / town | 31 | 4 | tighter |
| iron_mine / archery_range towns | 0 / 24, 0 / 24 | 24 / 24, 24 / 24 | fixed |

What improved: combat is now frequent and spread across all four owners; raiding and
loot are up; the 98% slinger army is gone; Aggressive stance is used; counter hits and
volleys are more common. What did **not** improve: no TH2, no captures, no match
winner and no order-book trades. Those are blocked by economy numbers and by AI
saving logic that this round was not allowed to change.

The biggest trade-off is gold: the AI now trains 7 g footmen and 5 g bowmen, so the
average treasury fell from 31 to 4 and final armies are smaller (10.2 vs 19.8 units
per town). Battles are three times more frequent, but a 30-minute match can no longer
field the baseline's large late-game mass. Grain desertions rose from 1 to 7 (still no
citizen starvation). If this feels too tight, the next round should raise gold income
or lower bowman gold cost rather than re-adding slinger spam.

## Next round ideas (not done here)

These need `data/economy.json`, `scripts/ai/ai_controller.gd` / `scripts/sim/game_state.gd`
or building changes, so they were out of scope for this round.

1. **Make TH2 reachable in 30 minutes (highest priority).** TH2 costs
   384 wood / 288 stone / 128 iron / 30 g while TH1 production is about 12 wood/min.
   Even with perfect saving it arrives near the 30-minute mark; the AI bank-sells above
   40, so it never saves at all. Options: cut TH2/TH3 costs by ~35–40% (e.g. TH2 to
   ~240/180/80/20), raise T1 wood/iron output, or extend the measured match to 45 min.
   This single change unlocks ranges, siege, bigger armies and the second half of the
   tech tree.
2. **Stop the AI selling its Town Hall savings.** `ai_bank_sell` uses
   `ai_bank_reserve` 40 for every resource. Add a "save for next Town Hall" rule in
   `AiController` (skip bank sales and trade escrow while saving; reserve at least
   `town_hall.upgrade_cost()`), or make `ai_bank_reserve` per-resource and at least the
   next TH cost. Raising the flat reserve to 400 was tested: resources accumulated, but
   gold fell to ~4 and training stopped, so the rule needs to be conditional, not a
   flat number.
3. **Turn the order book on.** Lower `data/economy.json order_book.reserve_base` from
   50 and `reserve_cap_share` from 0.25, or let the AI list small asks above a lower
   reserve. The AI buy target is also capped at the 50-unit default reserve, so there is
   no demand even when an ask exists. Round 1 had 0 order-book fills in 186 samples.
4. **Give the AI a siege plan and a capture path.** It never builds
   `siege_workshop` or trains `catapult`/`siege_engine`, so `choose_mode` can never
   capture. Add a siege building to the opening (or make catapults cheaper/easier),
   weight them for the Warlord, and re-check `capture_ratio`. A capture is the only way
   a 30-minute match produces a winner.
5. **Add cavalry (or a spear target) to give spearmen a role.** The counter matrix has
   cavalry entries but the roster has no cavalry unit. Spearmen are currently a
   slightly tankier footman.
6. **Break the new bowman dominance.** Bowman went from 0 to 281 of 407 trained units
   (69%). Lower its gold cost? No — lower its training weight or raise its gold cost,
   and/or raise footman/spear weights. Aim for no unit above ~50% of trained units.
7. **Re-check the building merge.** A parallel PR is merging Barracks + Archery Range
   into `military`. When it lands, the opening, build weights and `training_buildings`
   must be updated together; do not rename buildings in this branch.
8. **Watch gold and grain pressure.** Average gold fell to 4 and grain-negative samples
   rose to 20.8%. If round 2 keeps the aggressive posture, add a little gold income or
   reduce bowman gold cost, and keep `grain_train_threshold` high enough to avoid
   desertion spikes.

## Test updates

The changed numbers were intentional, so these hard-coded assertions were updated:

- `tests/test_ai.gd`: opening stock now covers the larger opening; Baron's new attack
  ratio (1.8).
- `tests/test_balance_pass.gd`: slinger HP/damage relationship to the bowman.
- `tests/test_battle_sim.gd`: footman damage with weapons research; spear-vs-siege
  average; bowman wall accuracy.
- `tests/test_combat_v2.gd`: slinger no longer out-trades footmen; footman damage.
- `tests/test_military.gd`: footman base/upgraded damage.
- `tests/test_walls.gd`: footman/bowman base stats on a wall.

Full suite after the changes: **548 tests, 548 passing**. The harness itself is covered
by `tests/test_playtest_smoke.gd`.

---

# Round 2 — Town Hall arc, live market, late sieges

Branch: `deepseek/balance-2`, clean checkout of `main` after the Military building merge.
Engine: Godot 4.7.2. Harness: `GODOT=/workspace/godot/godot ./tools/playtest.sh --seeds 6 --minutes 30`
and the same with `--minutes 45`.

## Baseline after the Military merge

The merge kept round 1's unit mix but replaced Barracks + Archery Range with one Military. The
baseline was measured with the same 6 seeds:

| metric | 30 min | 45 min |
| --- | --- | --- |
| battles / match | 3.7 | 5.5 |
| attacker / defender wins | 2 / 20 | 3 / 30 |
| captures / winners | 0 / 0 | 0 / 0 |
| towns reaching TH2 / TH3 | 0 / 24, 0 / 24 | 0 / 24, 0 / 24 |
| Market order-book fills / Bank | 0 / 0 | 0 / 0 |
| units trained | bowman 306, spearman 96, footman 90 | bowman 434, spearman 145, footman 149 |
| raids / tiles / loot | 44 / 88 / 353 g | 75 / 161 / 639 g |

The merge also left `data/economy.json` Town Hall costs at 384/288/128 + 30g (TH2) and
1024/832/288 + 80g (TH3), with a TH1 cap of 7 plots and `max_producers_by_town_hall` [5, 6, 8].

## Problems found

1. **The AI could not save.** `ai_bank_sell` sold every resource above 40 and `spend_build` rolled a
   personality weight, while the Town Hall needed 384 wood. Opening buildings and unit training
   consumed the rest. TH2 was never affordable in 24 town-games.
2. **The AI had no gold plan.** TH2 also needed 30 gold, but the opening spent the 30 starting coins
   on units and TH1 taxes are 0. There was no economic building and no reserve for the upgrade.
3. **The order book was dry by construction.** AI asks used the player reserve (`max(50, 25% cap)`),
   which was above AI stock, and their ask price was computed from that same high reserve. An ask
   with 1-2 units available was priced at 1:1, below the AI's 3:1 bid, so nothing filled.
4. **Defenders always won.** Attackers left 70-90% of the garrison at home, defenders met with the
   full garrison, and the AI attacked at a low power ratio. 20 of 22 battles went to the defender.
5. **Bowman dominance.** Cheap bowmen (5g, no iron) were the only unit the AI could afford. The
   class-share rule counted the four starting Footmen as "infantry", so the AI trained only archers
   until it hit 50/50, then stopped to save for the Town Hall.
6. **No late game.** With no TH3 there was no Siege Workshop (`needs_max_town_hall`) and no capture.

## Changes made (before -> after)

| area | before | after | reason |
| --- | --- | --- | --- |
| TH2 cost/time | 384/288/128 + 30g, 180 s | 120/80/35 + 8g, 45 s | The target is at 8-12 min; the old cost was unreachable even with perfect saving |
| TH3 cost/time | 1024/832/288 + 80g, 360 s | 240/180/70 + 15g, 90 s | TH3 at 20-28 min needs a step, not a second full game |
| TH1/2/3 plot cap | 7 / 11 / 15 | 8 / 12 / 16 | One extra plot lets the opening fit two Woodcutters and two Quarries |
| Build queue slots | 2 / 2 / 3 | 3 / 4 / 5 | Repairs no longer block Military 3 / Siege Workshop for the rest of the match |
| AI opening | 1 Woodcutter, 1 Quarry | 2 Woodcutters, 2 Quarries (`opening_counts`) | Doubles wood/stone income from ~5 min |
| `max_producers_by_town_hall` | [5, 6, 8] | [6, 8, 9] | Uses the extra plots for the economy, not only military |
| AI Town Hall saving | none | `_saving_for_town_hall`; TH taken before weighted builds; Bank sales and generic training stop while saving; `_gold_reserve` keeps the next TH gold | This is the actual blocker: resources now reach 120/80/35 + 8g |
| Late build order | random weights | after TH3: Siege Workshop -> one Catapult -> Military 3 -> Crossbowmen | Makes a capture possible in a 45-minute match |
| AI ask buffer/price | player reserve, price from that reserve | `ai_ask_reserve` 30, ask ratio computed from the AI's own surplus | Player rules (1:1-5:1, Bank fallbacks) unchanged; AI-to-AI fills now happen |
| AI buying | 60% chance, 15g reserve | 80% chance, 5g reserve, 30-unit cap | Small buys keep the book moving without draining Town Hall savings |
| Army share | Baron/Warlord/Merchant 0.7/0.9/0.7 (round 1) | 1.0 / 1.0 / 1.0 | Attackers no longer fight with 70% of the garrison against a full defence; leaving home empty is now a real risk |
| Defender meeting | meets at 1.0x estimate | `defend_meet_ratio` 0.8 | More road battles, without giving defenders a free win |
| Capture ratio | 1.7 | 1.2 (siege only) | The AI tries a capture once it has a catapult |
| AI attack ratios | Baron 1.8, Warlord 1.1, Merchant 1.3 | 1.5 / 1.0 / 1.2 | More early raids; attackers won ~40-50% in the final runs |
| AI train class share | 0.4 | 0.7 | Infantry is trained before the AI stops to save |
| Footman / Spearman | 7g + 3 iron / 7g + 2 wood + 2 iron | 5g + 2 iron / 5g + 2 wood + 1 iron | Melee is affordable next to the bowman |
| Bowman | 5g + 3 wood | 7g + 4 wood | Removes the cost advantage that made it the only unit trained |
| Crossbowman / Catapult / Siege Engine | 30g, 63g, 125g | 10g + 4 wood + 4 iron, 5g + 3/3/3, 40g + 20/16/20 | Late units must be trainable after a TH3 economy, not a pipe dream |
| Military L2/L3 | 180/180/45 + 5g, 512/512/205 + 15g | 80/80/20 + 2g, 80/80/30 + 2g | TH3 unlocks crossbows within the 45-minute window |
| Siege Workshop L1/L2 | 120/100/50, 563/450/225 + 5g | 80/60/30, 300/220/100 + 3g | A siege building after TH3 still leaves time to train a catapult |

AI logic changes are confined to `scripts/ai/ai_controller.gd`; the order-book pricing helper gained
an optional `reserve` argument in `scripts/sim/order_book.gd` and `Game.ai_set_asks` uses the AI
buffer. No player-facing market rule changed.

## After: 30 minutes

6 seeds (1000-1005), player AI on. Captures still need the late game, so 0 here is expected.

| seed | battles | raids | tiles | loot g | captures | market fills | TH2 | TH3 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1000 | 2 | 5 | 22 | 108 | 0 | 138 | 13m | - |
| 1001 | 2 | 7 | 33 | 155 | 0 | 129 | 13m | 27m |
| 1002 | 1 | 4 | 15 | 72 | 0 | 122 | 12m | - |
| 1003 | 1 | 4 | 16 | 70 | 0 | 159 | 13m | 27m |
| 1004 | 2 | 5 | 17 | 70 | 0 | 150 | 13m | 27m |
| 1005 | 2 | 5 | 9 | 47 | 0 | 152 | 12m | 23m |

Aggregate: 1.7 battles/match (10 total), attacker 1 / defender 9, 30 raids, 112 tiles, 522 g loot,
850 order-book fills (0 Bank), TH2 in 6/6 towns at 12-13 min, TH3 in 4/6 towns at 23-27 min,
units bowman 99 / spearman 62 / footman 75 / catapult 5.

## After: 45 minutes

| seed | length | battles | raids | tiles | loot g | captures | market fills | TH2 | TH3 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1000 | 45m | 5 | 10 | 49 | 275 | 0 | 247 | 13m | 32m |
| 1001 | 38m | 4 | 9 | 37 | 167 | 1 | 182 | 13m | 27m |
| 1002 | 45m | 6 | 9 | 36 | 174 | 0 | 253 | 12m | 32m |
| 1003 | 39m | 7 | 5 | 28 | 121 | 1 | 197 | 13m | 29m |
| 1004 | 40m | 7 | 6 | 35 | 175 | 1 | 207 | 13m | 28m |
| 1005 | 45m | 3 | 9 | 36 | 212 | 0 | 267 | 12m | 30m |

Aggregate: 5.3 battles/match (32 total), attacker 16 / defender 16 (50% attacker wins), 3 captures in
3 seeds, 48 raids, 221 tiles, 1124 g loot, 1353 order-book fills (0 Bank), TH2 12-13 min, TH3 27-32
min. Units trained: footman 216, spearman 183, bowman 171, crossbowman 17, catapult 19. No unit is
over 50% of trained units and all four requested types see use. Three matches ended early at 38-40
minutes because a town was captured; the 3-town victory condition was not reached, so there was no
declared winner.

## What improved / what is still open

- TH2 is now reached by every AI (12-13 min); TH3 by most (27-32 min, target 20-28 is close but the
  slowest seeds are 30-32). The Town Hall arc exists.
- The order book has fills in all 12 measured seeds, and 850-1353 units-gold trades per run. Ask
  ratios are 3-4:1, so the market is liquid without touching the player's reserved rules.
- Attacks and defences are near parity in the 45-minute run (50% attacker wins). In the 30-minute
  run defenders still win 9 of 10 field battles; early armies are small and the defender gets the
  full garrison, so the first battles remain defender-favoured. This is a reasonable early-game
  pressure curve, but it is not yet the 35-50% target at 30 minutes.
- Captures now happen (3/6 45-minute seeds) once the Siege Workshop and Catapult are up. No AI reached
  a 3-town win in these 6 seeds; the captured town plus the 60 s hold is the next thing to watch.
- Crossbows (17) and catapults (19) see use, but only in the last ~10 minutes. The 30-minute run has
  catapults but no crossbows yet.

## Tests updated for intentional number changes

- `test_buildings.gd`, `test_balance_pass.gd`, `test_pacing.gd`: TH/plot/queue/Military/Siege/unit
  cost and time values.
- `test_raids_v2.gd`, `test_raids_v3.gd`, `test_armies.gd`: Town Hall build times now 45/90/90 s,
  so repair/smoulder expectations are 18/27, 36/54 instead of 72/108, 144/216.
- `test_ai.gd`: opening now has two Woodcutters and two Quarries; Town Hall is taken as soon as it
  is affordable; Baron ratio is 1.5 and capture is allowed at 1.2 with siege.
- `test_walls.gd`: the raid-wall check still wins once the opening is complete and TH2 is not
  affordable.
- `test_advisor_report.gd`: unit cost value changed with the new gold/iron/wood costs.
- `test_build_mode.gd`, `test_phase_d_ui.gd`, `test_selection_actions.gd`, `test_main_scene.gd`:
  plot cap is 8 at TH1 and build queue is 3/4/5.
- `test_military.gd`, `test_military_building.gd`, `test_defs.gd`, `test_gold_only.gd`: new
  Footman/Spearman/Bowman, Crossbowman, Catapult, Siege Engine, Military L2/L3 and Siege Workshop
  prices/times.

Full suite: `GODOT=/workspace/godot/godot ./tools/run_tests.sh` is green (569/569).

## Next ideas (not done here)

1. The 30-minute field battle is still defender-heavy. Raise the AI's early strike force or lower
   `defend_meet_ratio` further only in the first 10 minutes.
2. Close the last TH3 gap (seeds at 30-32 min) by making the second/third producer upgrade cheaper,
   or give the AI a second build queue at TH2 (already 4 slots; the bottleneck is stock).
3. Captures are working but the 3-town win is rare. Watch the 60 s capture hold and the attacker's
   reinforcement behaviour in the 38-45 minute window.
4. Crossbows only appear after Military 3; consider moving one crossbow unlock to Military 2 if
   players want a ranged answer before the max Town Hall.

---

# Round 3 — Crown race, coalitions and mercenaries

Branch: `deepseek/balance-3`, clean checkout of `main` after combat v3 and the match arc.
Engine: Godot 4.7.2. Harness: `GODOT=/workspace/godot/godot ./tools/playtest.sh --seeds 6 --minutes 45`,
plus `--minutes 30` and `--minutes 60 --time-limit 60`. The runner now also records
`first_battle_s` and `first_raid_s` (tools/playtest_runner.gd) so the early pressure can be measured.

## Baseline on main (6 seeds x 45 min)

| metric | baseline |
| --- | --- |
| battles / match | 7.7 (46 total) |
| attacker / defender wins | 19 / 27 (41% attackers) |
| captures | 2 |
| towns reaching TH2 / TH3 | all / 30-41 min, one seed never |
| Market order-book fills | 1,365 (grain asks mostly dry) |
| final crowns | max 8 of 12; every match ended on the time limit |
| crown victories / conquests | 0 / 0 (2 town captures, no lord eliminated) |
| mercenaries offered / hired | 16 / 0 |
| coalitions / vengeance oaths | 0 / 6 |
| 30-minute runs | few battles early; 2.2 battles / match |

## Problems found

1. **The crown race was arithmetically capped.** One TH3 capital plus battle/raid/milestone crowns
   reached 8, while "crown in danger" needed 10 and victory needed 12. No AI could threaten a crown
   win, so every 45-minute match went to the timer and nobody was ganged up on.
2. **Coalitions never formed.** `danger_at()` was 10 and the observed leader maximum was 8; the
   rivalry system was running (6 oaths) but its coalition branch was unreachable.
3. **Mercenaries were not a choice.** 16 offers, 0 hires: the company cost 400 gold and the AI kept
   200 gold spare, while AI treasuries peaked mostly at 30-80 gold.
4. **TH3 stayed late.** 30-41 minutes (one seed never), because the AI wanted 8 producers before it
   would save for TH3 and raid-heavy towns never got there.
5. **Late sieges were rare.** 2 captures in 6 seeds; most 45-minute matches had no capture and no
   elimination.
6. **The first battle was late.** The baseline had only 2.2 battles in 30 minutes, with most contact
   after the opening.

## Changes (before -> after)

| area | before | after | reason |
| --- | --- | --- | --- |
| town crown value | 2 | 3 | A TH3 capital + one captured town now approaches 12; the lord with the most land is a real threat |
| fort crown value | 1 | 2 | Taking a neutral fort is a visible crown swing |
| battle crowns | 1 per 2 wins, max 4 | 1 per win, max 3 | The leader's wins are visible on the crown strip without letting one battle spree decide the match |
| raid crowns | 1 per 3 raids, max 2 | 1 per 2 raids, max 2 | Raiding is a crown route (Crowns & Roads), not only a resource route |
| crown milestones | Wall 3, Market 3, 1500 g, 40 units | Wall 2, Market 2, 600 g, 30 units | Mid-game milestones can actually be claimed |
| danger margin | 2 (danger at 10) | 4 (danger at 8) | The leader is ganged up on around 25-35 min instead of never |
| coalition | 240 s, 300 s cooldown, x2 score | 300 s, 240 s cooldown, x2.5 score | Longer, more frequent, harder gang-up on the crown leader |
| mercenary company | 400 g, AI keeps 200, 120 s, weight 2 | 35 g, AI keeps 5, 240 s, weight 3 | A company the AI can afford; 0 -> 5 hires in 45 min |
| TH3 cost | 240/180/70 + 15 g | 140/105/40 + 6 g (90 s) | Target 22-28 min; this lands the median at 31, still short |
| AI producer cap | [6, 8, 9] | [6, 7, 8] | Stop buying the 8th producer before saving for TH3 |
| AI capture ratio | 1.2 | 1.1 | Siege armies take the capture when they can win, not only when overwhelming |
| combat / units | - | unchanged | No unit or combat stat was touched this round |

The only script change is the harness telemetry in `tools/playtest_runner.gd` (first battle/raid times).
No `scripts/ui/` or `data/difficulty.json` file was touched.

## After: 30 minutes

| seed | length | finish | battles | raids | tiles | loot g | captures | market fills | TH3 | final crowns (P/B/W/M) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1000 | 30m | running | 3 | 15 | 53 | 276 | 0 | 75 | - | 6/7/4/6 |
| 1001 | 30m | running | 1 | 4 | 38 | 168 | 0 | 71 | 30m | 4/5/5/5 |
| 1002 | 30m | running | 4 | 6 | 34 | 153 | 0 | 84 | 28m | 6/5/6/5 |
| 1003 | 30m | running | 3 | 9 | 48 | 203 | 0 | 75 | - | 6/5/5/5 |
| 1004 | 30m | running | 5 | 5 | 13 | 59 | 1 | 83 | 25m | 5/11/1/6 |
| 1005 | 30m | running | 4 | 9 | 30 | 125 | 0 | 107 | - | 5/5/5/7 |

Aggregate: 0/6 finished, 3.3 battles/match, attacker 5 / defender 15 (25%), 1 capture, 48 raids /
216 tiles / 984 g loot, 495 market fills, TH3 in 5 towns (median 28), 1 mercenary hire, 1 coalition.
The first battle still lands at 5.7-6.1 min and the first raid at 4.8 min in every seed, so the early
contact exists; the early attackers simply lose more often.

## After: 45 minutes

| seed | length | finish | battles | raids | tiles | loot g | captures | market fills | TH3 | final crowns (P/B/W/M) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1000 | 45m | time | 8 | 20 | 86 | 450 | 0 | 153 | 31m | 7/9/4/7 |
| 1001 | 45m | time | 5 | 12 | 69 | 360 | 0 | 129 | 30m | 7/6/5/7 |
| 1002 | 42m | crowns (player) | 9 | 10 | 56 | 253 | 1 | 117 | 28-35m | 12/7/8/1 |
| 1003 | 45m | time | 5 | 17 | 84 | 352 | 0 | 141 | 33-45m | 8/6/9/8 |
| 1004 | 36m | crowns (merchant) | 9 | 5 | 13 | 59 | 2 | 104 | 21-33m | 6/6/1/12 |
| 1005 | 45m | defeat | 12 | 15 | 54 | 229 | 1 | 195 | 31-33m | 8/5/8/11 |

Aggregate: **3/6 finish by 12 crowns or conquest** (2 crown wins at 36 and 42 min, 1 player defeat at
45 min), 3/6 on the timer with leaders on 7-9 crowns. Average length 42.9 min, 8.0 battles/match,
attacker 25 / defender 23 (52%), 4 captures, 79 raids / 362 tiles / 1,703 g loot, 839 market fills,
TH2 13.4 min, TH3 median 31 min. Units trained: footman 239, spearman 184, bowman 164, catapult 13
(no unit above 50%). World arc: 20 mercenary offers / 5 hires, 8 coalitions, 5 oaths.

## After: 60 minutes

| seed | length | finish | battles | raids | tiles | loot g | captures | market fills | TH3 | final crowns (P/B/W/M) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1000 | 60m | time | 14 | 25 | 113 | 638 | 0 | 230 | 31m | 7/9/8/8 |
| 1001 | 60m | time | 20 | 18 | 95 | 486 | 0 | 210 | 30-59m | 8/11/6/10 |
| 1002 | 42m | crowns (player) | 9 | 10 | 56 | 253 | 1 | 117 | 28-35m | 12/7/8/1 |
| 1003 | 51m | crowns (merchant) | 10 | 18 | 96 | 427 | 1 | 150 | 33-45m | 8/6/4/15 |
| 1004 | 36m | crowns (merchant) | 9 | 5 | 13 | 59 | 2 | 104 | 21-33m | 6/6/1/12 |
| 1005 | 45m | defeat | 12 | 15 | 54 | 229 | 1 | 195 | 31-33m | 8/5/8/11 |

Aggregate: **4/6 finish by crown or conquest**, average length 48.9 min, 12.3 battles/match,
attacker 41 / defender 33 (55%), 5 captures in 4 seeds, 91 raids / 427 tiles / 2,092 g loot,
1,006 market fills. 5 mercenary hires, 12 coalitions, 11 oaths. Units: footman 308, spearman 238,
bowman 192, catapult 19, crossbowman 6 (footman 40%, still under 50%).

## What improved / what is still open

- **Crown finish is now real.** 0 -> 2 crown victories + 1 conquest in 45 min, and 3 crown victories
  + 1 conquest in 60 min. The two crown winners and the conquest reached 11-12 crowns; the three
  45-minute timer seeds ended on 7-9, so the last 5-10 minutes are a race only when a lord breaks
  away.
- **The leader is ganged up on.** 8 coalitions in the 45-minute run and 12 in the 60 (was 0); the
  crown leader's score gets the x2.5 coalition bias.
- **Mercenaries are a choice.** 5 hires in 45 min (was 0 of 16 offers). The company is now affordable
  without being free: it competes with a unit batch and a Town Hall saving.
- **Early pressure exists.** Every seed's first raid is at 4.8 min and first battle at 5.7-6.1 min,
  with 1-2 battles before 15 min.
- **Captures are up** (2 -> 4 at 45, 5 at 60) and 4 of 6 60-minute seeds captured. 45 minutes
  still only has captures in 3 of 6 seeds, so "most" is met at 60 but not yet at 45.
- **TH3 missed the 22-28 target**: median 31 min (27, 30, 31, 32, 32, 40 per seed), with the
  raid-heavy seeds at 40-45. The producer-cap change stopped the 8th-producer trap but did not
  overcome lost income from raids. Next idea: TH3 to ~120/90/35 + 6 g or +10% T1/T2 field output.
- **Attacker win rate is 52% at 45 and 55% at 60**, just above the 35-50 aim, while the 30-minute run
  is 25% (early armies are still defender-favoured). The next round should either raise the early
  strike force or lower the late capture ratio; do not do both blindly.
- **The market still dry-sells grain**: 103 liquid / 266 sampled grain asks at 45 min. This round did
  not touch order-book reserves; it is the clearest remaining economy problem.
- **One 45-minute seed ended as a defeat at 45 min** when the merchant took the player capital (the
  player is a single-town lord, so one capture ends it). That is a legitimate conquest, but the
  player-protection window is worth watching in the difficulty PR.

## Tests updated for intentional number changes

- `tests/test_match_arc.gd`: starting crowns 2 -> 3 ("You 2" -> "You 3") and the milestone assertion
  3/2 -> 4/3 (town crown 3).
- `tests/test_buildings.gd`, `tests/test_balance_pass.gd`: TH3 cost now 140/105/40 + 6 g.
- `tests/test_gold_only.gd`: TH3 gold cost 15 -> 6.
- `tests/test_pacing.gd`: TH3 surplus reserves now read `Town.level_cost("town_hall", 3)` instead of
  the old hard-coded 240/180/70; comment updated.
- `tests/test_perf_quality.gd`: the stress scene turns the match arc off after instancing `main.tscn`,
  because the maxed test towns now legitimately reach 12 crowns during `spawn()` and freeze the
  clock the test checks. This is test isolation, not a weakened assertion.

Full suite after the changes: **623 tests, 623 passing**.

## Next ideas (not done here)

1. **TH3 22-28 min:** cut TH3 to ~120/90/35 + 6 g, or raise T1/T2 field output ~10%, then re-measure
   the 30/45/60 runs. Keep TH3 above TH2 so the progression still reads.
2. **Early attacker strength:** at 30 minutes attackers win only 25% while first contact is already at
   5-6 min. A small first-10-minute defender meet reduction, or a slightly larger opening strike
   force, would help without touching the late game.
3. **45-minute captures:** only 3/6 seeds capture at 45. A second catapult, `capture_time` 50 s, or a
   cheaper Siege Workshop L2 would make the 40-45 minute window matter more.
4. **Grain order book:** let AI grain asks use a lower reserve when the town is grain-positive, or
   list small lots; 266 sampled grain asks were still dry.
5. **Mercenary follow-through:** the hired company still merges into the garrison on the next AI
   think. If a standing company is wanted, give it an immediate raid or return order.

# Round 4 — Crossbows, grain liquidity and the TH3 window

Branch: `deepseek/balance-4`, clean checkout of `main` after Round 3. Engine: Godot 4.7.2.
Harness: `GODOT=/workspace/godot/godot ./tools/playtest.sh --seeds 6 --minutes 45`,
plus `--minutes 30` and `--minutes 60 --time-limit 60`. No `scripts/ui/` or save/load file was touched.

## Baseline on main (6 seeds x 45 min)

| metric | baseline (Round 3) |
| --- | --- |
| early finishes | 3 / 6 (2 crown wins, 1 defeat) |
| battles / match | 8.0 |
| attacker / defender wins | 25 / 23 (52% attackers) |
| captures | 4 |
| mercenaries hired / coalitions | 5 / 8 |
| Market order-book fills | 839 (grain fills 61) |
| grain asks sampled | 103 liquid / 266 sampled (163 dry) |
| TH3 | median 31 min (27, 30, 31, 32, 32, 40); one seed 40-45 |
| units trained | footman 239, spearman 184, bowman 164, catapult 13, crossbowman 0 |

## Problems found

1. **Crossbows were never a choice.** The line was locked behind Military 3, which the AI only
   reached after TH3 and the Siege Workshop. 0 crossbows in 600 trained units, so armoured targets
   had no real counter.
2. **The grain book was dry.** The player reserve (`max(50, 25% cap, 2 min upkeep)`) also applied to
   AI asks; at TH2 the 25% cap alone was 300 grain, above most AI granaries. Only 103 of 266 sampled
   grain asks were liquid, and grain fills were 1-20 per seed.
3. **TH3 was still 3-9 minutes late.** Median 31 min, with the raid-heavy seeds at 40-45.

## Changes (before -> after)

| area | before | after | reason |
| --- | --- | --- | --- |
| Crossbow unlock | Military 3 | **Military 2** | One crossbow line is available before TH3; the Arbalest stays at Military 4 |
| Crossbow stats | 18-24 / 2.5 s, 70% | 18-24 / **2.4 s**, **72%** | ~8% more DPS; the role's 40% armour pierce makes it the armoured-target answer |
| Crossbow cost/time | 1.5 gold upkeep, 7 s | **0.5 gold upkeep, 6 s** | 1.5 g/min per crossbow emptied AI treasuries at 15% of the army |
| Crossbow armour pierce | 35% | **40%** | Stronger identity versus footmen/spearmen without changing the counter matrix |
| AI crossbow weights | 4 in every personality | **2** (plus a 2-unit early quota) | First pass trained 28.5%; this lands 14.8% at 45 min |
| Military L2 | 80/80/20 + 2g, 45 s | **50/50/10 + 2g, 40 s** | The AI can afford the crossbow unlock before saving for TH3 without delaying it |
| AI grain asks | player reserve: `max(50, 25% cap, 2 min upkeep)` | **`max(30, 0.75 min upkeep)` for AI towns only** | Grain-rich farms/festivals finally have something to list |
| AI grain buyer target | same as ask reserve | **full default reserve** | Buyers still stock up to the normal buffer; only the seller-side reserve changed |
| AI buy size | 20 | **30** | Fills a grain-poor town in fewer, larger lots |
| TH3 cost/time | 140/105/40 + 6g, 90 s | **120/90/35 + 6g, 75 s** | Target 22-28 min without touching TH2 |
| AI TH3 saving | waited for a gold building even with no plot to build it on | **saves when no gold building can be built** | Full-plot/raided towns no longer spend forever instead of saving |
| AI pre-TH3 build | no Military 2 priority | **Military 2 before the TH3 saving gate** | The crossbow answer exists when the late army forms |
| Producer caps | [6, 7, 8] | [6, 7, 8] (unchanged) | A first pass used [6, 7, 7]; it cost too much economy, so the cap stayed |
| Repairs | 40% of a 90 s TH3 build = 36 s | **40% of 75 s = 30 s** | Data consequence, not a separate lever |

Player rules are untouched: the player's ask reserve is still `max(50, 25% cap, 2 min upkeep)`, the
1:1-5:1 ratio band and Bank fallbacks are unchanged, and no player-facing cost went up.

## After: 30 minutes

| seed | length | winner | battles | raids | tiles | loot g | captures | market | bank | starved | deserters | TH2 avg | TH3 avg |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1000 | 30m | - | 2 | 8 | 23 | 104 | 0 | 69 | 0 | 0 | 0 | 17m | 25m |
| 1001 | 30m | - | 3 | 5 | 29 | 135 | 0 | 65 | 0 | 0 | 0 | 17m | 27m |
| 1002 | 30m | - | 1 | 6 | 43 | 171 | 0 | 54 | 0 | 0 | 0 | 17m | 24m |
| 1003 | 30m | - | 3 | 7 | 34 | 140 | 0 | 76 | 0 | 0 | 0 | 14m | 24m |
| 1004 | 30m | - | 6 | 7 | 19 | 76 | 0 | 52 | 0 | 0 | 0 | 13m | 22m |
| 1005 | 30m | - | 3 | 6 | 7 | 27 | 0 | 89 | 0 | 0 | 0 | 15m | 28m |

Aggregate: 0/6 finished, 3.0 battles/match, attackers 4 / defenders 14 (22%), 0 captures,
39 raids / 155 tiles / 653 g, 405 market fills (0 bank), TH3 22-28 (avg 24.7), 2 mercenary hires,
2 coalitions. Units: 284, crossbowman 50 (17.6%), no unit above 26.4%.

## After: 45 minutes

| seed | length | winner | battles | raids | tiles | loot g | captures | market | bank | starved | deserters | TH2 avg | TH3 avg |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1000 | 44m | warlord | 4 | 9 | 50 | 233 | 2 | 96 | 0 | 0 | 3 | 17m | 25m |
| 1001 | 40m | - | 13 | 5 | 38 | 172 | 1 | 92 | 0 | 0 | 0 | 17m | 27m |
| 1002 | 45m | - | 9 | 7 | 65 | 274 | 0 | 85 | 0 | 0 | 0 | 17m | 29m |
| 1003 | 33m | - | 4 | 7 | 40 | 163 | 1 | 81 | 0 | 0 | 0 | 14m | 24m |
| 1004 | 45m | - | 9 | 10 | 34 | 138 | 0 | 84 | 0 | 0 | 0 | 13m | 22m |
| 1005 | 45m | - | 7 | 8 | 32 | 138 | 0 | 135 | 0 | 0 | 0 | 15m | 33m |

Aggregate: **3/6 early finishes** (1 warlord crown win at 44 min, 2 defeats; 3 on the timer),
average length 42.1 min, **7.7 battles/match**, attackers 18 / defenders 28 (39%), **4 captures**,
46 raids / 259 tiles / 1,118 g loot, **573 market fills**, TH3 median **26** (22, 24, 25, 27, 29, 33),
**6 mercenary hires**, 8 coalitions, 4 oaths. Units trained: footman 179 (34.3%), spearman 155
(29.7%), bowman 82 (15.7%), **crossbowman 77 (14.8%)**, catapult 29 (5.6%) — no unit above 50%.

**Grain:** 260 liquid / 260 sampled asks (0 dry; baseline 103/266), 166 grain fills for 3,769 units
(baseline 61 / 1,001), and 19-40 grain fills in **every seed**.

## After: 60 minutes

| seed | length | winner | battles | raids | tiles | loot g | captures | market | bank | starved | deserters | TH2 avg | TH3 avg |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1000 | 44m | warlord | 4 | 9 | 50 | 233 | 2 | 96 | 0 | 0 | 3 | 17m | 25m |
| 1001 | 40m | - | 13 | 5 | 38 | 172 | 1 | 92 | 0 | 0 | 0 | 17m | 27m |
| 1002 | 52m | - | 11 | 8 | 65 | 274 | 1 | 108 | 0 | 0 | 0 | 17m | 29m |
| 1003 | 33m | - | 4 | 7 | 40 | 163 | 1 | 81 | 0 | 0 | 0 | 14m | 24m |
| 1004 | 56m | - | 12 | 11 | 50 | 209 | 1 | 88 | 0 | 0 | 12 | 13m | 22m |
| 1005 | 46m | - | 8 | 8 | 32 | 138 | 1 | 135 | 0 | 0 | 0 | 15m | 33m |

Aggregate: 6/6 ended before 60 min (4 crown wins, 2 defeats), average length 45.3 min, **8.7
battles/match**, attackers 23 / defenders 29 (44%), **7 captures**, 48 raids / 275 tiles / 1,189 g,
**600 market fills**, 6 mercenary hires, 11 coalitions, 7 oaths. Units 594: footman 200 (33.7%),
spearman 186 (31.3%), bowman 85 (14.3%), crossbowman 89 (15.0%), catapult 34 (5.7%). Grain asks
0 dry / 282 sampled. Seed 1004 had 10 grain desertions in the 60-minute run, the one economy warning.

## What improved / what is still open

- **Crossbows are now a real line.** 0 -> 77 trained at 45 min (14.8%; 17.6% at 30, 15.0% at 60),
  inside the 8-20% band, and no unit exceeds 34.3%. The counter log now shows crossbow hits (131 at
  45) instead of none.
- **The grain book is liquid.** 163 dry samples -> 0, 61 -> 166 grain fills, and every seed trades
  grain. The player's reserve, ratio band and Bank fallbacks are untouched.
- **TH3 landed in the window.** Median 31 -> **26** (22-33), average 26.7; 30-minute TH3 average is
  24.7. TH2 is a little later (13-15 -> 13-17) because the sim/RNG path changed, not a TH2 nerf.
- **The round-3 wins mostly held at 45:** 3/6 early finishes, 4 captures, 6 hires (was 5), 8
  coalitions (was 8), and attacker wins remain inside the 35-50% aim (39%).
- **The cost is market volume and raid pace.** Total 45-minute fills fell 839 -> 573 and battles
  8.0 -> 7.7; at 60 minutes battles fell 12.3 -> 8.7 and fills 1,006 -> 600. Two causes: grain
  imports now absorb gold that used to buy other goods, and crossbow-heavy, slower armies convert
  more contact into siege/capture and fewer loot raids (79 -> 46 raids at 45). Captures actually
  rose at 60 (5 -> 7). This is the main follow-up, not a failed target.
- **Early attackers still lose** (22% at 30, 39% at 45), the same shape as Round 3 (25% / 52%);
  the 45-minute rate is inside the aim but the first 30 minutes are still defender-favoured.

## Tests updated for intentional number changes

- `tests/test_defs.gd`: crossbowman `requires.military` 3 -> 2, interval 2.5 -> 2.4 s, gold upkeep
  1.5 -> 0.5.
- `tests/test_military.gd`: crossbow gate now Military 2 (assertion order fixed); train time 7 -> 6 s.
- `tests/test_military_building.gd`: crossbow unlock level 3 -> 2.
- `tests/test_buildings.gd`, `tests/test_balance_pass.gd`: TH3 120/90/35 + 6 g in 75 s; Military L2
  50/50/10 + 2 g in 40 s; repair-downtime cases 90 -> 75 s.
- `tests/test_pacing.gd`: TH3 cost comment, 75 s build time, and the player window widened to
  15-24 min (the scripted player is ~15.5 min after the cheaper TH3; the human opening got easier,
  not harder).
- `tests/test_raids_v2.gd`, `tests/test_armies.gd` (repair math): TH3 downtime 30 s; the army
  repair advance is 35.9 -> 29.9 s. `tests/test_raids_v3.gd`: TH2/TH3 downtime 75 s, smoulder 45 s;
  the reburn check now samples at 91 s so 4 s of smoulder remain.
- `tests/test_gold_only.gd`: the fractional-wage test uses Skilled Bowman (1.5 g/min) now that the
  crossbowman is 0.5 g/min.
- `tests/test_order_book.gd`: player grain reserve unchanged at `max(50, 25% cap, 2 min upkeep)`;
  AI grain reserve is `max(30, 0.75 min upkeep)`.

Full suite after the changes: **647 tests, 647 passing**.

## Next ideas (not done here)

1. **Restore raid/loot pace without undoing TH3:** try crossbow speed 4.5 -> 5 (mixed armies no
   longer slow to 4.5) or a small AI raid preference before it has a Siege Workshop.
2. **Market volume:** the grain book now works, but total fills are down. Give AI buyers a grain
   target below the full default reserve (e.g. 100-150) so grain imports leave more gold for wood,
   stone and iron.
3. **60-minute battles:** 8.7 vs the Round 3 12.3. Check whether the earlier TH3 shifts the AI from
   raids to failed captures; if so, tune `capture_ratio` or the siege train order, not TH3 again.
4. **Crossbow share stability:** 14.8% is mid-band; watch that the 2-unit quota plus weight 2 does
   not drift below 8% when the AI economy changes again.
5. **Grain desertions:** seed 1004 lost 10 units to grain in the 60-minute run; a slightly larger
   AI grain buffer (or a farm upgrade priority) would remove the only starvation-adjacent warning.

# Round 5 — Living diplomacy

Godot 4.7.2, Normal difficulty, player town run by AI. The handoff baseline followed the living
diplomacy merge and covered seeds 1000–1005 at 45 minutes. Three tuning cycles used the 6-seed
cohort, then seeds 1000–1011 for each of the last two cycles. The final configuration also ran the
30- and 60-minute checks. Temporary telemetry recorded treaty participants and who broke them.

An early finish here is a crown win or elimination before the cutoff. The harness headline also
counts 45-minute time verdicts under “Matches ended early,” so the handoff's reported 6/6 is shown
as supplied. Winner counts below use the harness crown verdict. In seed 1004 the Merchant captured
the last player town, ending the game in defeat while the verdict still named the player as the
crown leader at the time of capture.

## 45-minute runs

| Metric | Handoff 1000–1005 | Final 1000–1005 | Final 1006–1011 | Final all 12 |
| --- | ---: | ---: | ---: | ---: |
| Early finishes | 6/6 reported | 3/6 | 2/6 | 5/12 |
| Mean duration | 38.1 min | 42.1 min | 41.4 min | 41.7 min |
| Battles per match | 7.0 | 5.2 | 4.7 | 4.9 |
| Attacker / defender wins | 31 / 11 (74%) | 13 / 18 (42%) | 12 / 16 (43%) | 25 / 34 (42%) |
| Baron / Warlord / Merchant / player-AI verdicts | 2 / 0 / 4 / 0 | 1 / 3 / 1 / 1 | 1 / 0 / 3 / 2 | 2 / 3 / 4 / 3 |
| Captures | 8 | 5 | 2 | 7 |
| Raid launches | 46 | 40 | 30 | 70 |
| Market fills | 505 | 676 | 464 | 1,140 |
| Pacts | 22 | 34 | 40 | 74 |
| Alliances | 0 | 16 | 9 | 25 |
| Allied defence marches | 0 | 2 | 3 | 5 |
| Joint attacks | 87 | 1 | 3 | 4 |
| Betrayals | 6 | 6 | 3 | 9 |
| Tribute agreements | 26 | 43 | 32 | 75 |
| Trade deals | 98 | 144 | 154 | 298 |
| Ceasefires | 30 | 55 | 59 | 114 |
| Lord messages | 42 | 48 | 43 | 91 |

- The first cohort reached the three-early-finish target with one crown win and two eliminations.
  The second cohort finished early twice, both through elimination. The attacker share was 42–43%
  across the cohorts. No personality took more than three verdicts in either cohort.
- Alliances formed in all six first-cohort matches and in 11 of 12 overall. Five matches had an
  allied defence march. Joint attacks signed in four matches, with at most one per lord in any
  match. The number is an observed rate under these weights.
- The Warlord broke four treaties and the Merchant broke two in the first cohort. Across all 12,
  the Merchant broke five and the Warlord four. The Baron kept every treaty. The broader sample
  still fell short of the goal for the Warlord to break the most treaties.
- The first cohort added 171 market fills with 40 raid launches. The raid target of about 60 launches
  remains open. Tribute and ceasefire counts rose as joint attacks became less attractive.

## 30- and 60-minute checks

Both checks used seeds 1000–1005. The 30-minute run stopped the simulation mid-match. The 60-minute
run used a 60-minute in-game clock. Four matches finished before that clock, and two went to time.

| Window | Early finishes | Attacker / defender wins | Captures | Raid launches | Market fills | Alliances | Defence marches | Joint attacks | Betrayals |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 30 min | 0/6 | 5 / 10 (33%) | 1 | 30 | 412 | 9 | 1 | 1 | 5 |
| 60 min | 4/6 | 18 / 21 (46%) | 8 | 40 | 739 | 20 | 2 | 1 | 6 |

## Tuning decisions

- A Town Hall 2 Embassy now costs 35 wood, 35 stone and 10 iron. The Baron and Merchant check for an
  affordable Military 2 upgrade first and then try to build an Embassy before the Town Hall 3 saving
  gate. The match arc uses the timed proposal system for alliances, ending the older AI loop's
  repeated signatures after a crown-led void. An ally can now dispatch a three-unit detachment.
- Joint attack judgement caps goodwill and grievance contributions and favours credible crown
  threats. AI betrayal checks apply to peace deals, with a 1.4x advantage required and individual
  rates of 12% for the Warlord and 2% for the Merchant. The ceasefire score was reduced in the final
  cycle to reopen more raid opportunities.
- The Baron and Merchant field 85% of each troop type and bring any siege crews. The first cycle's
  rounding left single Catapults at home, and it had only one early finish. Keeping the crews in the
  strike force restored siege opportunities in the next cycle. The last cycle lowered the Normal
  raid thresholds to 1.15 for the Baron and 0.9 for the Warlord. The Merchant threshold is 1.1.

## Tests updated

- `tests/test_ai.gd` updates the Baron and Warlord raid thresholds and checks Embassy build priority
  and the single-Catapult case when forming a strike force.
- `tests/test_living_diplomacy.gd` updates the betrayal checks for the 1.4x threshold and the Merchant's
  lower rate, verifies that trade deals are excluded from AI betrayal, and covers joint attack
  scoring and an AI-negotiated alliance that sends defence.

`./tools/run_tests.sh` passed all 700 tests. Godot emitted ObjectDB leak warnings at shutdown.

# Round 6 — Human-like player bot (issue #182)

Godot 4.7.2, seeds 1000–1011, 45 minutes. Each harness cycle ran four 12-seed jobs in parallel
(about 1 minute of wall time): AI-vs-AI on Normal and the human-like player on Easy, Normal and Hard.
Only three cycles fit in the run, so the round stops with the human-like targets still open.

## The human-like player

`./tools/playtest.sh --seeds 12 --minutes 45 --player human_like [--difficulty easy|normal|hard]`
(`--player ai|idle|human_like`; `--player-idle` still works). `HumanLikePlayer`
(`scripts/ai/human_like_player.gd`, tuning in `data/ai.json` `human_like_player`) extends `AiController` and
uses the same Game API, with these limits:

- **20 APM**: an action budget that refills at 20 per minute and banks up to 6. Every queued build,
  training batch, order, market action, hire or proposal uses one action. A step that does nothing is not charged.
- **5–15 s reaction delay**. The bot checks the screen once per second. It answers an attack warning or the grain warning
  (`AdvisorTips.grain_eta_s` ≤ 150 s) only after a random 5–15 s delay. For grain it stops selling grain,
  buys 100 grain, and queues a Farm or Mill.
- **Guided goals and crowns**. It covers the guided-match goals (producer, Town Hall, Military, mixed army, commander) and records when
  it meets each one. After Town Hall 2 it goes for the Wall 2 and Market 2 crown milestones.
- **Army**: a mixed train list. Weights are 2.5x for units that counter the biggest role its intel has shown. It picks a stance from the
  force ratio and raids or captures at a 1.1 power ratio using 80% of the garrison. It assigns idle commanders, and up to 3 commanders are hired.
- **Market and diplomacy**: it uses List surplus and the Bank sell slider (50% of surplus every 90 s, never grain under a
  warning) and buys shortages. It posts trade-board offers but does not take other lords' lots, because doing so used up the gold it needs for training.
  Every 4 minutes from minute 5 it proposes a non-aggression pact to the crown leader, up to 2 signed pacts.

The harness reports the result (win / loss / eliminated), the crowns curve, when the player was first raided, how often it was attacked,
units lost and killed, towns lost, grain desertions, APM, and boring stretches. A boring stretch is a gap of 4 minutes or more
with no player battle, raid or capture sent or received, crown change, key build (Town Hall, Military, Wall,
Siege Workshop, milestone), commander hire, pact or defence.

## Results

| Run | Human wins | Results | First raid on it | Attacked / match | Units lost / match | Towns lost | Grain desertions | Longest quiet (avg / max) | Final crowns |
| --- | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Baseline Easy | 5/12 | 5 win, 6 loss, 1 elim | 30.0m | 2.6 | 7.8 | 1 | 0 | 11.0 / 19.8m | 5.6 |
| Baseline Normal | 3/12 | 3 win, 1 loss, 8 elim | 15.0m | 4.5 | 10.9 | 9 | 0 | 7.7 / 22.8m | 6.0 |
| Baseline Hard | 1/12 | 1 win, 1 loss, 10 elim | 11.3m | 4.7 | 11.8 | 11 | 0 | 4.9 / 6.9m | 6.0 |
| Final Easy | 5/12 | 5 win, 7 loss | 25.7m | 3.8 | 1.0 | 0 | 0 | 9.5 / 15.4m | 6.2 |
| Final Normal | 1/12 | 1 win, 7 loss, 4 elim | 12.5m | 3.8 | 5.1 | 4 | 0 | 9.7 / 19.4m | 6.2 |
| Final Hard | 0/12 | 4 loss, 8 elim | 10.3m | 5.2 | 8.0 | 8 | 0 | 7.0 / 15.4m | 5.2 |

The final Normal crowns curve, sampled every 5 minutes, is 3.0, 3.0, 3.6, 3.7, 4.2, 4.8, 5.3, 5.4, 5.9, 6.2.

| AI-vs-AI (Normal) | Battles / match | Attacker / defender | Captures | Raids | Market fills | Alliances | Betrayals | Joint attacks | Grain desertions |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Baseline (main) | 4.9 | 25 / 34 (42%) | 7 | 70 | 1,140 | 25 | 9 | 4 | 4 |
| Final | 5.2 | 33 / 29 (53%) | 10 | 90 | 1,086 | 27 | 7 | 4 | 10 |

The AI-vs-AI baseline matches the Round 5 numbers exactly, so the harness is reproducible.

## What we learned

- **Grain**: the human-like player had 0 grain desertions in every cohort, so the delayed response to the grain warning is enough.
- **The player town is short of gold**. In both the AI and human-like modes the player town holds 0–5 gold at 20 minutes and trains about
  10 units per match, against about 20 for each AI lord. AI towns sell surplus through `ai_set_asks` with a smaller reserve,
  and that path is closed to the player. Most losses come from this gap rather than from AI aggression.
- **Eliminations**: on Normal and Hard the bot often loses its only town to a capture. Easy (0.7 AI income, 1.5x attack ratio,
  10-minute grace) stopped every elimination, but most Easy matches are still crown-verdict losses.
- **Boring stretches**: every run had at least one. The average longest quiet stretch is 7–10 minutes, mostly in
  minutes 0–10 (grace and build-up) and while saving for Town Hall 3.
- With Normal AI income at 0.9, AI-vs-AI raids went from 70 to 90 and captures from 7 to 10. Battles stayed short of the 7–9 target. When a 300 s Normal
  grace was also applied by mistake, the AI-vs-AI cohort reached 6.9 battles per match but the attacker share rose to 60%, so that grace change was reverted.

## Changes (before -> after)

- `data/difficulty.json`: Easy `ai_income` 0.8 -> 0.7, `ai_attack_ratio` 1.35 -> 1.5, `player_grace_s` 360 -> 600.
  Normal `ai_income` 1.0 -> 0.9. Hard is unchanged.
- `data/ai.json`: new `human_like_player` block (harness only).

## Open (next round)

1. **Player gold**: give the player's List surplus the AI ask reserve (`ai_ask_reserve`), or raise Town Hall 2 taxes, so a human can
   train about 20 units per match. This should move the Normal win rate the most.
2. **Capture of a lone town**: the player has one town, so one capture ends the match. Consider a stronger Wall 1
   bonus for the last town, or `capture_ratio` 1.1 -> 1.25 when the target is a lord's last town.
3. **Boring openings**: an early world event or a bandit probe at minutes 4–6 on Normal, and a lord proposal to the player
   before minute 8.
4. **Battles 7–9**: Normal AI income 0.9 with `raid_ratio` 0.9 -> 0.8 is the next lever to try. Watch the attacker share (target 40–55%).

## Tests

- `tests/test_human_like_player.gd`: two 8-minute runs on the same seed give identical actions and crowns curves,
  the report carries the player metrics and markdown section, the action budget allows about 20 actions per minute, and reaction delays fall within 5–15 s.
- `tests/test_difficulty.gd`: the Easy AI income is now 0.7.

# Round 7: player gold, survivability and quiet stretches (issue #187)

Godot 4.7.2, 45 minutes, seeds 1000–1011 (the issue's command). Cycles 5–7 also ran seeds 1012–1023 ("B"), because 12 seeds
are noisy: in cycle 4 a change that only affected envoys moved Normal from 5/12 to 2/12. Four 12-seed jobs run in parallel in about 1 minute.
The analysis script reads the harness JSON. **Gold rate** is the net gold per minute at 20:00 (`gold_balance`), player vs the median AI lord.
**Trained** is units trained per match, player vs the median AI lord. **Early losses** counts player towns lost before 25 minutes.
**Boring** is stretches of 4 minutes or more per match without a meaningful player event. Quiet-spell happenings and world events that touch
the player now count as events.

## Cycles (human-like player)

| Cycle | Change | Easy wins | Normal wins | Hard wins | Normal gold rate (player / AI) | Normal trained (player / AI) | Boring / match (E / N / H) | Early losses |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 baseline | Round 6 final | 5/12 | 1/12 | 0/12 | 1.33 / 1.58 | 3.9 / 18.7 | 4.00 / 3.75 / 3.50 | 0 |
| 1 | List surplus keeps `player_ask_reserve` 30 (was the 50 / 25%-of-cap default) | 9/12 | 2/12 | 2/12 | 1.92 / 1.42 | 22.5 / 17.4 | 4.00 / 3.42 / 3.67 | 0 |
| 2 | Quiet spells (goal 3 g/unit, caravan 50, envoy, probe) | 10/12 | 5/12 | 1/12 | 2.00 / 1.67 | 28.4 / 19.3 | 0.00 / 0.00 / 0.00 | 1 (Hard, 22.6m) |
| 3 | reserve 40, goal 2 g/unit, build goal 8 g, Easy `ai_income` 0.75 | 7/12 | 5/12 | 0/12 | 1.88 / 1.55 | 19.7 / 17.6 | 0.00 / 0.00 / 0.00 | 0 |
| 4 | Envoy proposes only to the player | 7/12 (B 7) | 2/12 (B 1) | 0/12 (B 0) | 1.96 / 1.55 | 21.2 / 20.8 | 0.00 / 0.00 / 0.00 | 0 |
| 5 | reserve back to 30, Hard `ai_income` 1.15, no quiet spells for a plain-AI player town | 9/12 (B 9) | 4/12 (B 4) | 2/12 (B 2) | 2.08 / 1.67 (B 1.79 / 1.58) | 25.8 / 18.7 (B 15.8 / 21.0) | 0.00 / 0.00 / 0.00 | 0 |
| 7 final | Cycle 6 code (AI-run player town lists surplus), 24 seeds | 9/12 + 9/12 | 4/12 + 4/12 | 2/12 + 2/12 | 2.08 / 1.67 and 1.79 / 1.58 | 25.8 / 18.7 and 15.8 / 21.0 | 0.00 / 0.00 / 0.00 | 0 |

Final detail (A + B seeds, 24 matches each):

| Run | Wins | Results | Gold rate @20m (player / AI med) | Trained (player / AI med) | Longest quiet (avg / max) | Player town lost at (min) |
| --- | ---: | --- | ---: | ---: | ---: | --- |
| Easy | 18/24 | 18 win, 5 loss, 1 elim | 2.00 / 0.97 | 26.8 / 10.7 | 2.8 / 3.2m | 40, 45 |
| Normal | 8/24 | 8 win, 14 loss, 2 elim | 1.94 / 1.63 (+19%) | 20.8 / 19.9 (+5%) | 2.9 / 3.2m | 35, 38, 39, 42 |
| Hard | 4/24 | 4 win, 14 loss, 6 elim | 1.25 / 1.60 | 28.7 / 27.3 | 2.9 / 3.2m | 35, 36, 37, 40, 42, 43 |

Easy's AI lords earn x0.75, so the player's lead over them on Easy is by design. The gold and training targets are judged on Normal.

## AI-vs-AI (Normal)

| Run | Battles / match | Attacker / defender | Winners | Verdicts | Avg length | Player-AI trained / AI med |
| --- | ---: | ---: | --- | --- | ---: | ---: |
| Baseline A | 5.2 | 33 / 29 (53%) | baron 4, merchant 3, warlord 5 | crowns 3, defeat 6, time 3 | 40.1m | 12.2 / 22.1 |
| Baseline B | 5.8 | 26 / 44 (37%) | baron 3, merchant 3, player 2, warlord 4 | crowns 3, defeat 1, time 8 | 43.4m | 13.6 / 22.0 |
| Cycles 2–4 (quiet spells also on for the AI player) | 4.9–5.6 | 51–53% | warlord 7–8 of 12 | | 42m | 11–13.5 / 23 |
| Cycle 5 (quiet spells off for a plain AI) | 5.2 | 33 / 29 (53%) | = baseline | | 40.1m | 12.2 / 22.1 |
| Final A | 6.6 | 38 / 41 (48%) | merchant 5, player 5, warlord 2 | crowns 4, time 8 | 42.2m | 25.0 / 21.4 |
| Final B | 6.6 | 36 / 43 (46%) | baron 1, merchant 6, player 3, warlord 2 | crowns 3, defeat 3, time 6 | 41.2m | 19.8 / 19.6 |

In AI-vs-AI the player town is now as strong as an AI lord: it trains about as many units and is eliminated in 3 of 24 matches (6 of 12 before).
Battles rise to 6.6 per match, the attacker share is 46–48% on both seed sets (Baseline B was 37%), and 20 of 24 matches go the full 45 minutes
or end on crowns. The winners now include the player-AI but lean towards the Merchant (11 of 24), and the Baron wins only 1 of 24. That is the follow-up below.

## Targets

| Target | Result |
| --- | --- |
| Human-like wins Easy 7–9, Normal 3–5, Hard 1–3 (of 12) | 9 / 4 / 2 on both seed sets: met (Easy at the top edge) |
| Player gold at 20 min within ~25% of the median AI (Normal) | +19% (+25% A, +13% B): met |
| Units trained within ~30% of the AI lords (Normal) | +5% over 24 seeds (A +38%, B -25%): met on average |
| One capture rarely eliminates the player before 25 min | 0 of 72 final matches, 1 of 360 over the round; earliest final loss at 35 min. No last-stand rule needed (GDD §36) |
| Boring stretches ≤ 1 per match | 0.00 (was 3.5–4.0); the longest quiet stretch averages 2.8 min (was 7–11) |
| AI-vs-AI: attackers 40–60%, 4–7 battles, spread winners, few early endings | 46–48%, 6.6 battles, 4 different winners; Baron is weak (1/24) |

## What we learned

- **Player gold was a listing problem, not an income problem.** The player's List surplus kept a 50-unit (or 25%-of-cap) reserve and the AI's asks kept 30, so lords
  sold several times more. With the same buffer the player trains as many units as a lord. Raising it to 40 overshot the other way.
- **Quiet stretches need player-focused content, not more war.** About 30% of quiet-spell happenings are advisor goals (the bot meets about a third of them),
  and the rest are split between caravans, envoys and small bandit probes. That alone removed every 4-minute gap. Probes never come in the grace period.
- **Quiet spells must not run for the plain-AI player town.** The AI-vs-AI harness drives the player town with `AiController`. Caravans and goals made it stronger, and the
  Warlord then won 8 of 12. Skipping quiet spells for a plain AI (the human-like stand-in keeps them) brought the AI-vs-AI baseline back exactly.
- **Envoys should only propose to the player.** `_ai_propose(lord)` also sent offers between AI lords, which changed AI diplomacy.
- **Early eliminations** were mostly a side effect of the gold gap: once the player trains about 20 units, captures of its town move to minute 35 or later.

## Changes (before -> after)

- `data/economy.json` `order_book.player_ask_reserve`: new, **30** (List surplus on wood / stone / iron; grain keeps the upkeep reserve).
- `scripts/sim/game_state.gd`: `list_surplus` uses `list_reserve()`. An AI-run player town lists through `ai_set_asks` with the same reserve. `_ai_propose(me, only_to)`.
- New `QuietSpell` (`scripts/sim/quiet_spell.gd`) + `data/events.json` `quiet` (after 150 s, first at 120 s, cooldown 90 s; goal 3, caravan 2, envoy 2, probe 2;
  goal 3–5 soldiers in 180 s for 2 gold each or one build for 8 gold; caravan +50; probe 2 Footmen + 1 Bowman from 6:00, outside grace).
- `data/diplomacy_ai.json`: `envoy` lines for each lord. `scripts/ui/arc_hud.gd`: the open advisor goal shows with its countdown.
- `data/difficulty.json`: Easy `ai_income` 0.7 -> **0.75**, Hard 1.25 -> **1.15**.
- `AiController.human_stand_in` (true for `HumanLikePlayer`).
- Harness: `quiet_event` and player-relevant `world_event_started` count as player events.

## Open (next round, suited to DeepSeek)

1. **Baron in AI-vs-AI** (1 of 24 wins after the player-AI got stronger): tune its personality weights or `trade_bias` in `data/ai.json`.
2. **Hard gold rate** is 22% below the AI (1.25 vs 1.60). That fits Hard, but watch it if Hard wins drop below 1/12.
3. **Advisor goal completion** is about 33% for the bot. Try `train_units` [2, 4] or `time_s` 240 if human testers find the goals too tight.
4. Run more seeds (24+) as the standard for difficulty targets. The 12-seed win counts swing by ±2.

## Tests

- New `tests/test_quiet_spell.gd`: timer and note, no repeats and cooldown, deterministic picks, goal progress / reward / expiry, Game fires one happening after a quiet stretch,
  a crown change resets the timer, a train goal pays gold, caravan picks the scarcest resource, probes wait for grace and stay small, no quiet spells for a plain-AI player town,
  envoy lines exist, the arc HUD goal text.
- `tests/test_order_book.gd`: List surplus uses `player_ask_reserve`. `tests/test_difficulty.gd`, `tests/test_ai.gd`: new Easy / Hard income.

# Round 8 — allies fight together (issue #191)

Command: `./tools/playtest.sh --seeds 12 --minutes 45` (AI-vs-AI; the player town is an AI) and the same with `--player human_like`, Classic map, Normal.
"Before" is `main` at f6bc87b; "after" is this branch. The summary now prints a `Joint ops:` line and a `Joint-op refusals / breaks:` breakdown.

| AI-vs-AI (Normal) | Battles / match | Attacker / defender | Captures | Raids | Alliances | Joint attacks (executed / matches) | Arrival spread | Joint wins | Aid requests (army / gold-grain / refused) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Before | 5.2 | 33 / 29 (53%) | 10 | 90 | 27 | 4 treaties, no synced attacks | – | – | – (6 defence joins) |
| After | 7.8 | 51 / 42 (55%) | 9 | 93 | 23 | 9 in 7/12 matches (43 proposed, 17 accepted) | 19.1 s | 1 / 9 | 20 (4 / 2 / 14) |

| Human-like (Normal) | Results | Battles / match | Captures | Final crowns | Joint attacks (executed / matches) | Player joined | Aid requests (army / gold-grain / refused) | Player asked |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Before | 1 win, 7 loss, 4 elim | 5.2 | 9 | 6.2 | 3 treaties | – | – | – |
| After | 6 loss, 6 elim | 4.8 | 10 | 6.0 | 15 in 9/12 matches (41 proposed, 19 accepted) | 3 | 23 (2 / 6 / 15) | 13 |

## What we learned

- **Joint attacks now happen in most matches**: 7/12 AI-vs-AI and 9/12 human-like matches (before: 0–4 per 12 matches). The legs arrive an average of
  19 s apart (target node radius walked in a few seconds), so they fight one engagement.
- The first runs had joint attacks *accepted but broken* ("could not march"): AI lords could not pay the launch gold. The ally now checks its treasury
  before agreeing ("My treasury can't pay the march" is the most common refusal) and joint attacks pay 20% of the launch cost (shared supply).
- **Departures self-correct**: a fixed departure time drifted by the reform pause after every order (130 s spread at first). Legs now leave when the live
  ETA reaches the shared arrival (92 s → 6–20 s).
- **Joint wins are rare** (1 of 9 AI-vs-AI, 0 of 15 human-like): the AI picks the crown leader's nearest town, which is usually walled. Win currently
  means the site changed hands; a won siege that did not capture is not counted.
- **Aid is answered sometimes but not always**: about 30% of requests get an army or gold / grain, the rest are refused with a reason (mostly
  "This is not my fight" at middling relations, or "I need every spear at home").
- Balance: AI-vs-AI battles went 5.2 → 7.8 per match (round-7 target 7–9) with the attacker share at 55% (target 40–55%, at the top edge).
  Captures 10 → 9. The human-like bot lost its only win (1/12 → 0/12) and was eliminated more often (4 → 6): it sends half its army on joint attacks
  and asks for aid it rarely gets; worth watching next round.

## Changes

- `data/diplomacy_ai.json`: new `joint_ops` (first 240 s, every 60 s, min 3 units, share 0.6, march cost ×0.2, break −30 relation / +3 grudge, keep +8)
  and `aid` (army at s ≥ 0.3 and ratio ≥ 0.6, 40 gold / 60 grain, cooldown 90 s, card 45 s, +10 / −4 / −10 relation, honour 600 s) sections.
- Alliance defence (`join_defence`) now runs through aid requests (`defence_joins` still counts armies sent).
- The human-like bot seeks an alliance from minute 6, proposes a joint attack every 3 minutes ("in half a minute") and asks allies for aid when attacked.

## Open (next round)

1. Joint target choice: prefer the weakest-walled site of the leader, or let the Siege Workshop lord lead (raises the joint win rate).
2. Count a won siege as a joint win even without capture, and add joint raids.
3. Human-like player: keep a home reserve when it joins a joint attack.

# Late game: wonders, royal titles, endgame crises (issue #195)

Harness: `./tools/playtest.sh --seeds 12 --minutes 45` on Classic, Normal, seed sets A (1000-1011) and B (2000-2011), AI-vs-AI and `--player human_like`.
Late-game metrics come from the new `python3 tools/late_game_metrics.py <report.json>`: a match is **flat** when, from 30:00 on, the crown leader never
changes and all crowns move by at most 3 in total. *Lead changes* and *crown moves* are counted from 30:00 on the 60 s samples. The harness summary now
has `arc.late_game` (stats, wonders built, titles, crises and a chronicle of every late-game line).

## Before / after (24 matches per row)

| Run | Flat late games | No lead change after 30:00 | Lead changes after 30:00 | Crown moves after 30:00 | Avg length | Winners | Verdicts |
| --- | ---: | ---: | ---: | ---: | ---: | --- | --- |
| AI-vs-AI before | 3 | 8 | 1.13 | 8.7 | 43.8 min | baron 4, merchant 8, player 7, warlord 5 | crowns 5, defeat 2, time 17 |
| AI-vs-AI after | **1** | 7 | **1.63** | **11.2** | 43.2 min | baron 3, merchant 7, player 9, warlord 5 | crowns 8, defeat 2, time 14 |
| Human-like before | 2 | 6 | 1.33 | 9.5 | 43.2 min | baron 4, merchant 4, player 9, warlord 7 | crowns 5, defeat 2, time 17 |
| Human-like after | **1** | 5 | 1.26 | 9.7 | 43.5 min | baron 3, merchant 3, player 12, warlord 6 | crowns 3, defeat 1, time 20 |

Late-game activity after the change (per 24 matches, AI-vs-AI / human-like): wonders built 22 / 12, wonder stages raised 127 / 107, titles claimed 59 / 58,
contests 12 / 13 (won by the challenger 3 / 6), titles stripped for failed obligations 6 / 8, wonder coalitions 19 / 17, crises 40 / 36,
invasions beaten 3 / 4 (10 / 10 defender crowns), succession disputes settled 8 / 3.
Wonders went to every lord: AI-vs-AI baron 6, merchant 7, player 8, warlord 1; human-like baron 2, merchant 5, player 1, warlord 4.

## Targets

| Target | Result |
| --- | --- |
| Fewer flat late games | AI-vs-AI 3 -> 1 of 24, human-like 2 -> 1; crown moves after 30:00 +29% (AI-vs-AI); lead changes 1.13 -> 1.63 (AI-vs-AI), unchanged with the bot (1.33 -> 1.26) |
| Winners still spread | all four lords still win in AI-vs-AI; with the bot every AI lord still wins 3-6 of 24 |
| Average length up by at most ~10% | -1% (AI-vs-AI) and +1% (human-like) |

## Tuning steps

1. First pass (4 stages of ~650 resources, one payment per stage): no wonder was ever finished. Lords keep ~50 of each resource in stock and sell the rest,
   so a lump-sum stage never became affordable. Wonders now take **trickle contributions** into a stage purse (AI: 80% of what lies above a small reserve
   per think, and discretionary builds wait while a wonder is under way).
2. Raids wrecked a whole stage: with ~10 raids a match no wonder survived. A raid now delays the stage by 20 s or spills 20% of the purse.
3. 3 stages of ~250 resources and 2 gold, 50 s each: 10-12 wonders per 12 matches, usually finished between 32:00 and 44:00.
4. Treasurers who could not pay the levy re-claimed the title at once: stripped lords now wait 360 s, and a lord with less than 12 gold leaves the Treasurer alone.
5. Foreign invasions were never beaten: a 30-unit host landed next to its target and the AI lords' armies were away at 30:00. The host now lands at the
   farthest waypoint, is 14 units, AI lords answer with any free army of 4+, and a host worn down to half strength (walls and garrison count) is beaten.

## Open (suited to DeepSeek)

1. **Human-like wins rose** from 9 to 12 of 24 on Normal (A 4 -> 4, B 4 -> 8). The bot claims titles quickly and its Marshal / Treasurer bonuses help it.
   Try `title_rules.min_crowns` 7 or a slower bot `late` step if Normal should stay at 3-5 of 12.
2. **Warlord wonders** are rare in AI-vs-AI (1 of 22): the Warlord's army spending leaves little to contribute. Try a lower Royal Citadel iron cost.
3. **Invasions** are beaten only 3-4 times per 24 matches: AI armies are often away at 30:00. `ai_answer_units` and the host size are the knobs.
4. Lead changes with the bot did not rise; a stronger succession penalty (2 crowns) is the next thing to try.

# Round 8 (issue #199): joint attacks that win, aid, winner spread, difficulty re-check

Harness: `./tools/playtest.sh --seeds 12 --minutes 45` on Classic, Normal, seed sets A (1000-1011) and B (2000-2011), AI-vs-AI and
`--player human_like`. That gives 24 matches per row, and four 12-seed jobs run in parallel in about 95 s. The harness summary now has a per-op
`joint_log` under `arc.diplomacy`: leg owners, sizes and power at launch, target defence and wall, sieges fought while the op was open, legs in
the same siege, won / siege won / captured, and the spread. Refusal reasons are counted as `why:` (joint), `aid_why:` (aid) and `skip:too weak`
(an AI did not propose because both legs together were too weak).

## Diagnosis: two bugs, then balance

1. **Bug: the op ended before the fight.** `_ops_step` marked a leg arrived when it entered the 9 m engagement ring and closed the op as
   "ended" once both legs had arrived and neither was fighting yet. That happened before either army reached the gate. The siege they then
   fought, and any win, was never credited: in the baseline **21 of 29 (AI-vs-AI) and 28 of 37 (human-like) ops had no siege at all** while
   open. The op now stays open until every launched leg has fought and turned home (or stands still out of combat) and no siege runs at the
   target. A won combined siege counts as a joint win even when nobody is left to hold the town (round-7 open item 2).
2. **Bug: allied legs could not capture together.** The capture ring counts every attacker in it, but `_end_siege` then checked
   `War.can_capture` against the biggest single leg. Joint legs are often 3-5 units and `capture_min_units` is 6, so a won ring ended with
   "too few units are left to hold it". The check now counts the lead army plus its allies still in the siege, and the lead's owner takes
   the site.
3. **Balance:** after the fixes, joint attacks on capitals (often emptied by their own field armies) won 84% and ganged up on the crown
   leader (Warlord 0/24). Sparing last towns moved the attacks to neutral forts, where small legs lost 26 of 27. The final rules: the AI
   brings bigger legs, proposes only when both legs together have enough power, judges forts more carefully, and attacks a last town only to
   stop a runaway leader.

## Cycles (24 matches per cell; joint = won / executed, aid = armies sent / requests)

| Cycle | Change | AI-vs-AI joint | Human-like joint | AI-vs-AI aid | Human-like aid | AI-vs-AI winners (B/M/P/W) | Human-like winners (B/M/P/W) |
| --- | --- | ---: | ---: | ---: | ---: | --- | --- |
| 0 baseline | main @ a618494 | 2 / 29 (7%) | 0 / 37 (0%) | 8 / 37 | 2 / 67 | 10 / 4 / 8 / 2 | 5 / 6 / 6 / 7 |
| 1 | Bug 1: op stays open through the siege; won siege counts | 23 / 29 (79%) | 17 / 34 (50%) | 8 / 37 | 3 / 68 | 10 / 4 / 8 / 2 | 6 / 5 / 6 / 7 |
| 2 | Bug 2 (joint capture); joint march free; ally judges both legs; aid counts the free field army and sends it first, `army_ratio` 0.6 -> 0.4 | 27 / 32 (84%) | 15 / 28 (54%) | 6 / 24 | 3 / 53 | 7 / 6 / 11 / **0** | 7 / 5 / 10 / 2 |
| 3 | Spare a lord's last town unless near victory (-> other sites / neutral forts) | 3 / 29 (10%) | 4 / 44 (9%) | 8 / 49 | 3 / 85 | 4 / 7 / 7 / 6 | 6 / 6 / 5 / 7 |
| 4 | Propose only at combined strength >= 1.2; aid base 0.1 -> 0.3, garrison share 0.6, min 2 units | 5 / 6 | 4 / 7 | 17 / 36 (47%) | 28 / 65 (43%) | 7 / 7 / 8 / 2 | 7 / 3 / 10 / 4 |
| 5 | Strength gate 0.8 | 5 / 6 | 3 / 11 | 17 / 35 | 23 / 62 | 7 / 7 / 8 / 2 | 7 / 4 / 9 / 4 |
| 6 | AI leg = stronger of free army / 70% garrison; last town also when the target leads by 2+ crowns | 12 / 14 (86%) | 9 / 16 (56%) | 12 / 31 | 19 / 60 | 5 / 9 / 9 / 1 | 8 / 5 / 8 / 3 |
| 7 | Gate 0.6, lead 3 | 6 / 11 (55%) | 5 / 19 (26%) | 15 / 35 | 19 / 67 | 6 / 8 / 7 / 3 | 4 / 6 / 8 / 6 |
| 8 | Forts judged at defence x2.0 | 7 / 8 | 4 / 7 | 16 / 35 | 26 / 64 | 5 / 8 / 9 / 2 | 7 / 3 / 9 / 5 |
| 9 | Forts x1.5 | 7 / 8 | 4 / 10 | 16 / 34 | 23 / 60 | 5 / 8 / 9 / 2 | 7 / 4 / 9 / 4 |
| **10 final** | Last-town lead 4 | **6 / 7** | **3 / 9** | **16 / 34 (47%)** | **25 / 61 (41%)** | **7 / 7 / 8 / 2** | **7 / 4 / 9 / 4** |

Final detail: joint wins combined over 48 matches are **9 / 16 (56%)**, all of them captures except one siege win. The arrival spread
is 11 s (was 38 s / 32 s): legs now usually fight the same siege (12 of 16). AI-vs-AI joint attacks still win more often than the bot's (6/7 vs 3/9); both
samples are small. Aid refusals are now mostly "My army is too small to help" and "I have nothing to send"; "I need every spear at home"
(threatened) is only 1 of 44 refusals. Allies who are not under threat send an army on about 43% of requests.

## Difficulty (human-like player, 24 matches each)

| Difficulty | Target (of 12) | Before (round 7 / late game) | Final |
| --- | --- | --- | ---: |
| Easy | 7-9 | 9 / 9 | 8 (A) + 10 (B) |
| Normal | 3-5 | baseline here: 2 (A) + 4 (B) | 9 / 24 (4.5 / 12), 1 eliminated |
| Hard | 1-3 | 2 / 2 | 2 (A) + 2 (B) |

Crown pacing at the end of Normal: the bot finishes with 8.3 crowns against 9.8 for the best AI lord (baseline 7.8 vs 10.0). The bot uses the
late game: it built 3 wonders in 24 matches (2 in the baseline) and held a royal title at the end of 11 matches (Marshal / Chancellor most often).
Easy B is one win above the band: with aid armies now arriving (Easy: 33 of 55 requests), the bot's allies help more on Easy.

# Living trade roads (issue #202)

Harness: `./tools/playtest.sh --seeds 12 --minutes 45` on Classic, Normal, seeds 1000-1011, AI-vs-AI and `--player human_like`.
"Before" is `main` at 5b73c60; "after" is this branch with the final tuning. The summary has a new `Trade roads:` line (caravans sent, delivered,
ambushed by land / army / bandits, escort defences, gold and units lost, tolls, embargoes, trade pacts, fills skipped by embargo, ambushes by route
type and by raider) and each run's JSON has `summary.trade_roads`.

## Before / after

| AI-vs-AI (Normal) | Market fills | Units / gold traded | Battles / match | Attacker / defender | Captures | Joint attacks | Winners |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Before | 1295 | 33160 / 10205 | 6.5 | 42 / 36 (54%) | 6 | 17 | player 5, baron 3, merchant 3, warlord 1 |
| After | 1346 (+4%) | 34643 / 10246 | 6.2 | 40 / 34 (54%) | 4 | 13 | warlord 4, baron 4, player 3, merchant 1 |

| Human-like (Normal) | Market fills | Units / gold traded | Battles / match | Attacker / defender | Captures | Joint attacks | Human-like result |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Before | 1265 | 31246 / 9613 | 6.2 | 34 / 41 (45%) | 3 | 17 | 2 wins, 9 losses, 1 eliminated |
| After | 1421 (+12%) | 35681 / 10603 | 5.5 | 25 / 41 (38%) | 4 | 17 | 7 wins, 4 losses, 1 eliminated |

| Trade roads (after) | Caravans sent | Delivered | Ambushed | Land / army / bandit | Escort defences | Gold lost | Embargoes | Trade pacts | Fills skipped by embargo |
| --- | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: |
| AI-vs-AI | 1346 | 1221 | 104 (7.7%) | 13 / 74 / 17 | 2 | 765 | 25 | 148 | 69 |
| Human-like | 1421 | 1286 | 84 (5.9%) | 13 / 56 / 15 | 3 | 628 | 21 | 118 | 65 |

Ambushes by route type (AI-vs-AI / human-like): road 79 / 69, track 20 / 15, pass 5 / 0. By raider: bandits 36 / 28, Warlord 21 / 19, player 17 / 15,
Baron 15 / 8, Merchant 15 / 14. Tolls: 0 in both (see below).

## Targets

| Target | Result |
| --- | --- |
| Joint attacks win 40-65% | 56% combined (9 / 16); was 0-7%. Per mode 86% (6/7) and 33% (3/9), both on small samples |
| Allies send armies on >= 25% of requests when not under threat | 47% AI-vs-AI, 41% human-like (was 22% / 3%) |
| AI-vs-AI winners spread over all four | baron 7, merchant 7, player 8, warlord 2 (baseline 10 / 4 / 8 / 2) |
| Human-like Easy / Normal / Hard 7-9 / 3-5 / 1-3 | 9 avg / 4.5 / 2: met (Easy B 10) |
| Bot uses wonders and titles | 3 wonders, a title held in 11 of 24 matches |

## Changes (before -> after)

- `scripts/sim/game_state.gd`: joint ops stay open until each leg has fought (`AllianceOps.leg_done`); `AllianceOps.op_won` counts
  a won siege; `_ops_note_siege` records the sieges each op fought; `_capture_holders` lets allied attackers in the ring capture together.
  `_op_ratio` counts wall defenders (`_site_defence`) and forts x `fort_defence_mult`. `_joint_strength` gates AI proposals.
  `_joint_site` spares last towns. `_op_army` picks the stronger of the free army and the garrison share. Aid counts and sends the free field army
  first, and falls back to gold when no army can march.
- `data/diplomacy_ai.json` `joint_ops`: `march_cost_mult` 0.2 -> **0**, `share` 0.6 -> **0.7**, new `propose_ratio` **0.6**,
  `spare_last_town` **1**, `last_town_lead` **4**, `fort_defence_mult` **1.5**, `target_distance_w` 0 (off).
  `aid`: `base` 0.1 -> **0.3**, `army_ratio` 0.6 -> **0.4**, `share` 0.5 -> **0.6**, `min_units` 3 -> **2**.
- `scripts/ai/human_like_player.gd`: the bot proposes joint attacks only when both legs together pass the same strength gate.
- Harness: `joint_log` per op, `aid_why:` / `skip:` counters.

## Tests

- `tests/test_allies.gd`: the op stays open through the siege and credits the win (both legs in one siege); two allied 4-unit legs take a
  town together (fails without the capture fix); `leg_done` / `op_won` rules.

## Open (suited to DeepSeek)

1. **Warlord in AI-vs-AI** wins 2 of 24 (as in the baseline). Its capital is often empty when it leads, so allied attacks near victory take it.
   Try a home reserve in the Warlord's `data/ai.json` personality.
2. **Joint ops per match** fell from about 1.3 to 0.35: the strength gate skips most chances. `propose_ratio` 0.5 or `share` 0.8 would add attacks
   (watch the win rate).
3. **Easy B** at 10/12: Easy `ai_income` 0.75 -> 0.8 if Easy should stay at 7-9.
4. AI aid "I have nothing to send" (judged an army, but no free army and too small a garrison): a 2-unit floor still fails for emptied towns.

| About 5-15% of caravans ambushed | 7.7% AI-vs-AI, 5.9% human-like (every tuning pass landed between 5.5% and 7.9%) |
| Market healthy: fills within ±20% | +4% AI-vs-AI, +12% human-like; no bank fallback fills, no stalled economy (no starvation) |
| Round-8 balance: battles 7-9, attacker share 40-55% | Battles 6.2 / 5.5 against a 6.5 / 6.2 baseline on today's `main` (the round-8 7.8 is no longer the baseline after the late game and Classic scenery passes); attacker share 54% AI-vs-AI (in band), 38% human-like (before 45%) |

## Tuning steps

1. First pass (land ambush 2.8%, embargo chance Warlord 35% / Baron 15%): 5.6-6.0% ambushed, but **58-65 embargoes** per 12 matches cut alliances
   (27 → 19) and joint attacks (17 → 1), and there were **no trade pacts at all**. The harness also left `trade_pacts` out of its diplomacy stats.
2. Land ambush 4.5%, army radius 6 m, embargo every 120 s from 7:00 at Warlord 20% / Baron 8% and grudge ≥ 2: 13-25 embargoes.
3. Trade pacts as an ordinary treaty option (Merchant +2.2) made **~16 pacts per match** and crowded joint attacks out of the AI's single
   proposal per cycle (17 → 5). A smaller weight still gave ~10 and few joint attacks.
4. AI escorts (Merchant 2 per caravan, up to 6 in transit) emptied garrisons: "I have no army to spare" refusals of joint attacks went from 8 to 36.
   Escorts are now capped at 4 riders in transit per lord and ride only with cargo worth ≥ 10 gold (refusals back to 11-17).
5. Trade pacts moved to their own AI cadence (`TradeRoads.ai_step`: every 150 s from 4:00, Merchant 60%, Baron 20%, Warlord never), outside
   the treaty-proposal slot. Joint attacks recovered to 13 / 17 per 12 matches; battles to 6.2 / 5.5.

## What we learned

- **Raiding armies, not land ambushes, take most caravans** (74 of 104): raids march the main roads the caravans use, so "road" leads the
  by-route count even though a road edge is the safest place for a land ambush. Per edge entered, tracks and passes are still 3.5-4× as dangerous.
- **Bandit warband events now bite trade**: about a quarter of ambushes are bandits.
- **Tolls never trigger on Classic**: four corner towns trade with neighbours, so a caravan almost never crosses a *third* lord's land with a pact.
  The safe passage part of the pact is what matters here.
- **The human-like bot did better** (2 → 7 wins of 12; across the six after-runs it won 3-7 of 12). It keeps its garrison home (no escort by
  default), loots AI caravans with its raids (15-32 per 12 matches) and gets no AI embargo aimed at it unless it leads the crowns. Worth watching;
  the AI-vs-AI "player" seat did not gain (5 → 3 wins).

## Open (next round)

1. Let the human-like bot set an escort and use embargoes, so the comparison is fair.
2. Make tolls matter: pacts could also share a fee on direct trades between partners, or larger maps will route more caravans through third lands.
3. Consider letting armies on *Defend* orders escort a road (protect caravans that pass them) for a more physical counter to raids.

# Round 9 (issue #204): Normal win rate, Warlord, joint-op frequency, caravans

Harness: `./tools/playtest.sh --seeds 12 --minutes 45` on Classic, Normal, seed sets A (1000-1011) and B (2000-2011), AI-vs-AI and
`--player human_like` (24 matches per row; four 12-seed jobs in parallel take about 70 s).

## Cycles

| Cycle | Change | Human-like Normal wins (A / B) | AI-vs-AI winners (B/M/P/W) | Human-like winners (B/M/P/W) | AI-vs-AI joint (won / executed) | Human-like joint (won / executed) |
| --- | --- | ---: | --- | --- | ---: | ---: |
| 0 baseline | main @ b1ad2eb | 3 / 6 | 7 / 7 / 8 / 2 | 7 / 4 / 9 / 4 | 6 / 7 (0.29 per match) | 3 / 9 (0.38 per match) |

### Round 9 PM adjustment after merging caravans (#203)
With caravans on main, round-9 settings gave human-like Normal 3/12 (seeds 1000-1011). Normal `ai_income` 0.88 → 0.82: 6/12 (seeds 1000-1011) and 7/12 (seeds 2000-2011) = 54%, inside the 35-55% target. Easy stays 9/12.

# Town life (issue #209)

Classic, Normal, 12 seeds × 45 minutes per mode and seed set. Set A is 1000–1011 and set B is 2000–2011. The baseline is `main` at `8dea92c`.

```sh
./tools/playtest.sh --seed 1000 --seeds 12 --minutes 45 --difficulty normal
./tools/playtest.sh --seed 1000 --seeds 12 --minutes 45 --difficulty normal --player human_like
```

Repeat both commands with `--seed 2000` for set B.

| Mode | Set | Build | Wins (Baron / Merchant / Player / Warlord) | Battles per match | Joint ops won / executed | Market fills | Caravans ambushed |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: |
| AI-vs-AI | A | Baseline | 2 / 5 / 3 / 2 | 4.6 | 7 / 10 | 1232 | 6.6% |
| AI-vs-AI | A | Town life | 3 / 1 / 3 / 5 | 4.8 | 4 / 5 | 999 | 7.1% |
| AI-vs-AI | B | Baseline | 2 / 3 / 5 / 2 | 5.8 | 5 / 9 | 1058 | 7.9% |
| AI-vs-AI | B | Town life | 6 / 2 / 1 / 3 | 5.2 | 3 / 8 | 1024 | 7.1% |
| Human-like | A | Baseline | 1 / 1 / 6 / 4 | 3.7 | 8 / 11 | 1400 | 5.9% |
| Human-like | A | Town life | 1 / 3 / 5 / 3 | 3.4 | 4 / 8 | 1301 | 6.3% |
| Human-like | B | Baseline | 2 / 1 / 7 / 2 | 4.1 | 6 / 12 | 1165 | 8.0% |
| Human-like | B | Town life | 4 / 1 / 6 / 1 | 4.2 | 8 / 11 | 1192 | 9.2% |

Human-like Normal won **11/24 (45.8%)**, down from **13/24 (54.2%)** at baseline. Each seed set landed within the 35–55% target. The Warlord won **8/24** AI-vs-AI matches, up from **4/24**. Ambush rates stayed within 5–15%. Market fills across both seed sets fell 11.7% in AI-vs-AI and 2.8% in human-like games, with zero bank fallback fills and zero citizen starvation in all four after-batches.

Joint-op success stayed within the round-9 40–65% range across each mode (**54%** AI-vs-AI and **63%** human-like). Frequency fell below one per match, from **0.79 to 0.54** in AI-vs-AI and **0.96 to 0.79** in human-like games.

| Mode | Set | Mood samples [0,25) / [25,50) / [50,75) / [75,100] | Strikes | Mood-triggered revolts | Matches with edicts | Edicts enacted |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| AI-vs-AI | A | 10 / 267 / 3987 / 0 | 1 | 0 | 12/12 | 104 |
| AI-vs-AI | B | 0 / 358 / 3946 / 0 | 0 | 0 | 12/12 | 116 |
| Human-like | A | 0 / 300 / 3988 / 0 | 0 | 0 | 12/12 | 94 |
| Human-like | B | 0 / 240 / 3984 / 0 | 0 | 0 | 12/12 | 108 |

The harness samples each held town's mood every 30 simulated seconds. The baseline predates town mood. The existing scripted late-game Peasant Revolt crisis occurred 16 times in baseline runs and 18 times in the town-life runs. The zero mood-triggered revolts meet the target of at most one per three matches. A regression test exercises prolonged low mood through strike and revolt.

| Edict | AI-vs-AI enactments | Human-like games, all lords |
| --- | ---: | ---: |
| Harvest Tithe | 14 | 11 |
| Conscription | 101 | 91 |
| Market Charter | 24 | 24 |
| Festival | 2 | 5 |
| Martial Law | 1 | 0 |
| Open Roads | 24 | 24 |
| Poor Relief | 18 | 16 |
| Forced Labour | 36 | 31 |

The human-like bot spent **52** actions on policies across its 24 matches, including **37** enactments. The first pass treated slow grain income as a reason to proclaim Harvest Tithe, leading to **129** proclamations across the two set-A modes and **7/12** Normal wins for the human-like bot. Using a local grain reserve warning at 150 seconds reduced set-A Tithe enactments to **13** and brought the win rate into range. This also restored the seeded AI march regression check.

# Siege warfare (issue #212)

Classic, Normal, 12 seeds × 45 minutes per mode and seed set: A (1000–1011), B (2000–2011) and C (3000–3011). The baseline is `main` at `6391b4d`.

```sh
./tools/playtest.sh --seed 1000 --seeds 12 --minutes 45 --difficulty normal
./tools/playtest.sh --seed 1000 --seeds 12 --minutes 45 --difficulty normal --player human_like
```

Repeat both commands with `--seed 2000` and `--seed 3000`. The new `Sieges:` line in the report sums the siege counters.

| Mode | Set | Build | Wins (Baron / Merchant / Player / Warlord) | Captures | Sieges | Camps | Starvations | Relief armies (won) |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| AI-vs-AI | A | Baseline | 3 / 1 / 3 / 5 | 2 | – | – | – | – |
| AI-vs-AI | A | Sieges | 3 / 1 / 3 / 5 | 3 | 3 | 1 | 0 | 0 |
| AI-vs-AI | B | Baseline | 6 / 2 / 1 / 3 | 1 | – | – | – | – |
| AI-vs-AI | B | Sieges | 5 / 3 / 2 / 2 | 2 | 5 | 3 | 1 | 0 |
| AI-vs-AI | C | Baseline | 1 / 3 / 7 / 1 | 1 | – | – | – | – |
| AI-vs-AI | C | Sieges | 1 / 3 / 7 / 1 | 1 | 1 | 0 | 0 | 0 |
| Human-like | A | Baseline | 1 / 3 / 5 / 3 | 1 | – | – | – | – |
| Human-like | A | Sieges | 1 / 3 / 5 / 3 | 1 | 1 | 1 | 0 | 0 |
| Human-like | B | Baseline | 4 / 1 / 6 / 1 | 1 | – | – | – | – |
| Human-like | B | Sieges | 4 / 1 / 6 / 1 | 1 | 1 | 0 | 0 | 0 |
| Human-like | C | Baseline | 2 / 3 / 4 / 3 | 1 | – | – | – | – |
| Human-like | C | Sieges | 2 / 3 / 4 / 3 | 1 | 2 | 2 | 1 | 2 (1) |

Results against the targets:

- **Captures.** There were **9** in 72 matches, against **7** at baseline (+29%), which is inside the ±30% band. Both counts are small, because most AI attacks in the current meta are raids.
- **Siege length.** The **13** sieges averaged **3.4 minutes** from the first army at the walls to the end, inside the 2–6 minute target. Immediate assaults take about 1.5–2.5 minutes; camps that end in starvation or a late assault take 4–6.
- **Relief.** Relief arrived **2** times and won **1**. The won relief broke a camp in set C, where the town's own field army came home through the camp.
- **Win rate.** Human-like Normal won **15/36 (41.7%)**: 5/12, 6/12 and 4/12 by set. Set C is unchanged from its baseline of 4/12, and the 35–55% target holds overall.

Across the 72 matches there were **15** assaults, **4** of them from camps (**8** captured, **2** failed), **2** starvation surrenders, **10** breaches (from catapult bombardment and walls brought down in assaults), and one ram and one set of ladders built. No AI garrison sallied. With the tuned thresholds, invested garrisons were always weaker than **0.8 : 1**, and none reached the desperate sally at **0.45 : 1** before surrendering. Sallies are covered by tests and are available to the player.

### Tuning cycles
1. First pass. AI camp armies were pulled out of joint ops: a camp leg counted as "standing", so the op finished and re-ordered it. These camps were wrongly reported as "broken". Legs in a camp now stay in the op, and an emptied camp is reported as "abandoned".
2. Invest bias rose from **0.65 / 0.75 / 0.25** to **0.8 / 0.85 / 0.45** (Baron / Merchant / Warlord), and AI attackers always invest below **1.6 : 1**. Defenders now call for aid **95 s** into the siege, because the incoming-attack warning had already used the aid cooldown.
3. A town's own field army coming home now counts as relief, and AI defenders summon their idle field armies. AI assault thresholds rose from **1.4 / 1.6 / 1.05** to **1.8 / 2.0 / 1.3**, with **1.5** for the bot. Failed camp assaults fell, and camps last long enough for relief and starvation to happen.

# Stability bug bash (issue #221)

Branch `claude/issue-221-20261130-1707`. Godot 4.7.2 headless. All four map styles × three
difficulties, seeds 2100–2102, 45 min each, player seat on the AI, match arc on, 45 min time limit:

```bash
./tools/playtest.sh --map <style> --difficulty <d> --seeds 3 --seed-base 2100 --minutes 45
```

"Errors / warnings" counts `SCRIPT ERROR`, `ERROR:` and `WARNING:` lines (leak warnings included)
in the full harness output.

| map | difficulty | matches | errors / warnings | winners | avg length | avg battles | captures | wall time |
| --- | --- | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| Classic | easy | 3/3 | 0 / 0 | player 2, baron 1 | 42.7 min | 2.0 | 1 | 10.5 s |
| Classic | normal | 3/3 | 0 / 0 | player 2, baron 1 | 41.0 min | 2.0 | 3 | 11.2 s |
| Classic | hard | 3/3 | 0 / 0 | merchant 2, player 1 | 41.0 min | 6.7 | 1 | 12.2 s |
| Riverlands | easy | 3/3 | 0 / 0 | player 3 | 44.7 min | 2.3 | 1 | 11.7 s |
| Riverlands | normal | 3/3 | 0 / 0 | warlord 1, baron 1, player 1 | 41.3 min | 4.0 | 1 | 11.6 s |
| Riverlands | hard | 3/3 | 0 / 0 | baron 2, player 1 | 40.6 min | 9.7 | 3 | 12.3 s |
| Highlands | easy | 3/3 | 0 / 0 | player 2, merchant 1 | 45.0 min | 1.0 | 0 | 10.6 s |
| Highlands | normal | 3/3 | 0 / 0 | player 2, baron 1 | 45.0 min | 4.0 | 0 | 12.9 s |
| Highlands | hard | 3/3 | 0 / 0 | player 3 | 44.0 min | 7.0 | 1 | 13.0 s |
| Crossroads | easy | 3/3 | 0 / 0 | player 1, warlord 1, merchant 1 | 45.0 min | 2.3 | 0 | 11.8 s |
| Crossroads | normal | 3/3 | 0 / 0 | player 2, warlord 1 | 45.0 min | 3.7 | 0 | 12.5 s |
| Crossroads | hard | 3/3 | 0 / 0 | baron 1, warlord 1, merchant 1 | 45.0 min | 7.7 | 0 | 13.5 s |

The sweep was clean: 36 matches, no script errors and no warning spam.

## Save/load fuzz

`tools/save_fuzz.gd --minutes 25 --saves 4 --seed 11`: every style × difficulty plus campaign
mission 1 (`ashford_rises`). Each case saved to a real slot at 4 random ticks, loaded into a
different match, continued, and was compared against a straight run (150 hashes per case). All 13
cases matched bit for bit. One divergence turned up and is fixed: `Game._log_last_at` was not reset by
`new_game`, so the second match of a session hashed differently from a fresh one (see
`docs/DETERMINISM.md` #7). CI runs a short version in `tests/test_save_fuzz.gd`.

## Leak hunt

The whole GUT run leaked **1472** ObjectDB instances at exit; it now leaks **0**. The cause was a
RefCounted cycle in `BattleSim`: soldiers hold `target: Soldier`, and two soldiers fighting each
other point at each other, so every finished battle kept all of its soldiers alive. The fix:
`BattleSim._notification(NOTIFICATION_PREDELETE)` clears the soldier and projectile targets.
`tests/test_leaks.gd` counts live objects around a battle and around a 15-minute AI match.
`tools/run_tests.sh` fails if the leak count at exit goes over `tools/leak_budget.txt` (0).

## Edge cases (`tests/test_edge_cases.gd`)

Each case runs the AI for 10 more minutes and then checks a save -> load round trip. GUT fails a
test on any engine or script error.

| case | result |
| --- | --- |
| Lord eliminated mid joint op | OK: the op closes and no armies are left stuck |
| Lord eliminated mid siege (camp pitched) | OK: the camp closes |
| Lord eliminated with caravans in transit (both directions) | OK: caravans resolve |
| Tribute-paying vassal eliminated | OK: the tribute ends |
| Title holder eliminated | OK: the title is freed |
| Wonder builder's town captured | OK: the project passes to the captor |
| Replay of campaign mission 1 | OK: same end hash, plays as the mission |
| 0 gold and 0 grain in every town | OK: no negative stock, no errors |
| Every town at its army cap | OK: armies past the cap are refused and the cap holds |
| **A fallen lord's offers to the player** | **Bug, fixed.** Accepting a joint-attack card from a lord who had lost every town started a joint op with them. `joint_block_reason` and `aid_block_reason` now refuse fallen lords, and accepting a fallen lord's aid plea says so instead of trying to send aid. |

# One Market screen (issue #232)

Harness: `tools/playtest.gd --seeds 12 --minutes 45 --player human_like --difficulty normal` on Classic, seed sets A (1000-1011) and B (2000-2011).
The human-like bot and the AI lords now sell through the Market desk (`Game.market_sell`, lots of 10 at half the going rate, never below
the Bank's 1g per 8) and buy through `Game.market_buy`.

| Change | Human-like Normal wins (A / B) | Rate |
| --- | ---: | ---: |
| Market desk replaces Bank sells | 6 / 6 (of 12 each) | 50% |

Inside the 35-55% band; no tuning needed.

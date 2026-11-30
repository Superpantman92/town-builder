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

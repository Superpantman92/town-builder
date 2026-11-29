# DeepSeek audit — bugs, balance, quality of life

Date: 2026-11-29
Model: deepseek-flash (DeepSeek headless coding harness)
Base commit: `3949cef5d3fe54ae3af8cec645c2c1e4f88ecb81` (`main`, "Phase E3a: fog of war, intel L0-L3, advisor reports (#129)")
Branch: `deepseek/audit-qol`

_Line numbers were taken on the audited base commit. PR #130 (army auto-join / parallel training)
landed while this branch was open; some `game_state.gd` / `military.gd` line numbers shift by a
few dozen lines after the rebase, but the cited functions are unchanged._

This audit covers the simulation, AI, UI and data layers. It is based on reading the
code and data, not on gameplay screenshots. Each finding says where it is, how to
reproduce it, what should happen, what does happen and how confident I am. I fixed
only the clear, low-risk items; anything that needs a redesign or would collide with
in-flight work is listed as deferred.

P0 items marked **fixed** are implemented in this PR. P0/P1 items marked **deferred**
are documented but deliberately not coded here.

---

## P0 — Real bugs (fix in this PR if low-risk)

### P0-1. Two upgrades of the same plot could run in parallel and finish both levels at once — **fixed**

- **Where:** `scripts/sim/town.gd:380-397` (upgrade gate), `scripts/sim/town.gd:447-462` (parallel queue advance), `scripts/sim/game_state.gd:1256-1265` (AI path).
- **Reproduce:** Town Hall 3, Woodcutter L1. Queue an L2 upgrade, then immediately queue an L3 upgrade on the same plot. Both entries advance together; the L3 entry sets the plot to L3 while the L2 entry is still running, so two levels finish in roughly the L3 time. Cancelling the first entry also left the second at the L3 price for a level-2 result (`scripts/sim/town.gd:424-451`).
- **Expected:** The GDD (`docs/GDD.md:340-342`) says a plot with a queued build is blocked until that build is cancelled.
- **Actual:** The queue accepted a second entry because `upgrade_block_reason()` only checked repairs, not queued upgrades. `advance_queue()` runs all entries in parallel.
- **Fix:** `upgrade_block_reason()` now returns `"Already queued"` while the target has a queue entry. This also stops the AI (which re-picks the same upgrade every 15 s) from stacking entries.
- **Risk:** Low. One new condition in a pure function; tests cover the normal queue and the new guard.
- **Test:** `tests/test_buildings.gd::test_one_upgrade_per_target_at_a_time`.

### P0-2. A sieging army could not Retreat (the 75% recall lock ran first) — **fixed**

- **Where:** `scripts/sim/game_state.gd:1439-1452` (`order_block_reason`), `scripts/ui/action_catalog.gd:375-389` (Retreat disabled reason).
- **Reproduce:** Order Capture on a town. Once the siege Engagement starts, select the army and press `X`. `progress() == 1.0`, so `order_locked()` is true and `order_block_reason(RETREAT)` returns "Too close to recall (75%)". The `engagement_id` branch that would call `e.start_retreat()` is never reached. The same happens for an ATTACK army that has just joined a wall fight.
- **Expected:** An army already in a battle can always pull out (with the 3 s free-hit window); the tooltip says so.
- **Actual:** The retreat branch at `game_state.gd:1487-1494` was unreachable for the common siege case.
- **Fix:** The engagement check is now first: `RETREAT` is allowed while `engagement_id >= 0`; the recall lock still blocks march orders past 75%.
- **Risk:** Low. The non-battle lock behaviour is unchanged and still tested.
- **Test:** `tests/test_siege.gd::test_retreat_is_allowed_after_the_siege_starts`.

### P0-3. Zero and negative direct trades farmed relation for free — **fixed**

- **Where:** `scripts/sim/game_state.gd:841-871` (`propose_trade`), `scripts/sim/trade.gd:56-84` (`ai_accepts`/`execute`), `scripts/ui/diplomacy_panel.gd:200-206` (SpinBox minimum 0).
- **Reproduce:** Build a Market L1, set a direct offer to 0 give / 0 want, press Post. `Trade.execute()` moves nothing, returns `true`, and `propose_trade()` calls `diplomacy.on_fair_trade()` (+5 relation). Six clicks take a rival from 0 to +30, enough for an alliance. Negative amounts were worse: they would add resources in `execute()`.
- **Expected:** A trade must exchange a positive amount; zero/negative offers are rejected and grant no relation.
- **Actual:** Zero offers were accepted and logged; negative amounts passed the old `stock < amount` checks.
- **Fix:** `trade_block_reason()` rejects `give_amt <= 0`; `propose_trade()` rejects non-positive want amounts, equal resources and non-positive gives; `Trade.ai_accepts()` and `Trade.execute()` also guard both sides so the pure API is safe.
- **Risk:** Low. The UI already used positive defaults; only bad input changes.
- **Test:** `tests/test_phase4_flow.gd::test_zero_and_negative_trades_are_refused_without_relation`.

### P0-4. Cancelling a build/research/training batch could push stock over the cap and the next tick silently destroyed the overflow — **fixed**

- **Where:** `scripts/sim/town.gd:305-320` (new `credit`), `scripts/sim/town.gd:424-451` (build cancel), `scripts/sim/town.gd:501-518` (demolish), `scripts/sim/game_state.gd:226-236` (research cancel), `scripts/sim/military.gd:96-105` (training cancel), `scripts/sim/economy.gd:132-137` (clamp).
- **Reproduce:** At Town Hall 1 fill wood to 299, start a Woodcutter (15 wood), let production/trade refill the store before cancelling the build, then cancel. The refund pushed stock past the 300 cap; `Economy.tick()` clamps it back and the excess disappeared with no log or pending balance.
- **Expected:** The trade board already has the right rule: credit what fits and park the rest in `pending_refunds` so goods are never clamped away (`trade_board.gd:210-223`). Refunds should use the same rule.
- **Actual:** Cancellation and demolish added or clamped resources directly, silently losing the overflow.
- **Fix:** Added `Town.credit(resource, amount)`, which credits up to the cap and parks the remainder. Build cancel, demolish, research cancel and training cancel all use it.
- **Risk:** Low-medium. It changes refund accounting only when the store is full; the normal under-cap path is identical.
- **Test:** `tests/test_buildings.gd::test_cancel_refund_parks_overflow_instead_of_destroying_it`.

### P0-5. The player control surface is pinned to town id `"player"` even after that town is captured — **deferred (medium refactor)**

- **Where:** `scripts/sim/game_state.gd:195-197` (`player_town()` returns `town("player")` without checking `owner`), `scripts/ui/build_tab.gd:10`, `scripts/ui/military_tab.gd:13`, `scripts/ui/queue_chips.gd:24`, `scripts/ui/top_bar.gd:181`, `scripts/ui/army_form.gd:41`, `scripts/sim/game_state.gd:208-214,250-257` (`request_build`/`request_upgrade` never check ownership).
- **Reproduce:** Capture Greywatch, then lose Ashford while still holding Greywatch. The defeat check correctly continues (`towns_held("player") == 1`), but the top bar, Build, Train, queue chips and New Army all still point at Ashford, which is now owned by the Warlord. The player can spend the Warlord's stock, and `create_army("player", ...)` uses the town's current owner, making Warlord-owned armies.
- **Expected:** The UI continues from a town the player owns; commands reject enemy-owned towns.
- **Actual:** `player_town()` is id-based, and the Build/Train tabs never receive the selected town id.
- **Why deferred:** Fixing it properly means threading a selected-town id through TopBar, BuildTab, MilitaryTab, QueueChips, ArmyForm, PlaceTrade and the ActionCatalog, plus ownership guards on every request. That is a multi-file refactor with a lot of UI regression surface, not a low-risk audit fix.
- **Suggested follow-up:** `player_town()` should return `town("player")` only while it is player-owned, else `_first_town_of("player")`. Add `t.owner != PLAYER_TOWN` guards in `request_*` as a second line of defence. Then pass `sel["site"]` into the sub-modals for an owned town.
- **Risk if fixed:** Medium-high; needs its own PR with multi-town tests.

### P0-6. Units away in an army never starve and never desert — **deferred (touches PR #130 area)**

- **Where:** `scripts/sim/economy.gd:140-151` (grain gate uses `town.unit_count()`), `scripts/sim/economy.gd:191-196` (`_wage_unit_count` only looks at `town.units`), `scripts/sim/economy.gd:201-221` (`_desert_one` only takes from `town.units`), while `upkeep()`/`gold_upkeep()` do count `town.away` (`economy.gd:71-86`).
- **Reproduce:** Put every unit into an army (the normal `Game.create_army` path moves them to `town.away`), set grain to 0 and leave a negative grain rate. The town never advances the desertion timer because `unit_count()` is 0, so a full army lives at 0 grain indefinitely. The same hole exists for unpaid gold wages and `_wage_unit_count`.
- **Expected:** Grain/wage shortage applies to the town's total manpower, not just the garrison.
- **Actual:** Away units pay upkeep but cannot desert.
- **Why deferred:** Removing a unit from an away army needs to mutate the owning `Army.units`, keep `town.away` in sync, and handle armies inside engagements. That overlaps the army reinforcement/training branch (PR #130). A half-fix that only decrements `town.away` would corrupt the books.
- **Suggested follow-up:** Resolve desertion at the `Game` layer: pick a deserter from `town.away`, find its army, remove the unit there and from `away`, then emit `unit_deserted`. Add an all-units-away test.

### P0-7. Gold is missing from the Exchange base table, so the AI's "sell surplus for gold" branch was dead — **fixed**

- **Where:** `data/ai.json:125-131` (`exchange_base`), `scripts/sim/trade_board.gd:236-249` and `:283-298` (`_fairest_ratio` needs a base price for gold), `scripts/sim/trade.gd:61-63` (`base[give]`/`base[want]`), `scripts/sim/exchange.gd:27-32`.
- **Reproduce:** Set an AI town's gold to 5 (below `ai_gold_low` 15) with surplus wood/stone and call `Game.ai_post_trade(town_id, true)`. The code takes the gold-short branch and asks for gold, then `_fairest_ratio("stone", "gold")` returns `Vector2i.ZERO` because `gold` is not in `exchange_base`, so no offer is posted. Direct calls with `"gold"` on `Trade.ai_accepts` or `Exchange.sell` raise a missing-key error.
- **Expected:** Gold has an Exchange value (it is `1` in `data/resources.json`) and AI can price a surplus-for-gold offer.
- **Actual:** Gold was absent from the one table all three callers share.
- **Fix:** Added `"gold": 1.0` to `data/ai.json trade.exchange_base`; `Exchange.buy`/`sell` now explicitly refuse `resource == "gold"` so the new row cannot be used for a gold-for-gold loop.
- **Risk:** Low. Gold is not a buyable/sellable Exchange good; the new row only feeds valuation.
- **Tests:** `tests/test_trade_board.gd::test_ai_can_sell_a_surplus_for_gold`, `test_exchange_refuses_to_trade_gold_for_gold`.

### P0-8. Splitting a raiding army created a permanently frozen RAIDING army — **fixed**

- **Where:** `scripts/sim/game_state.gd:1334-1362` (`split_army` only blocked MARCHING), `scripts/sim/game_state.gd:2094-2097` (`_step_raid` returns when `raid` is empty), `scripts/ui/action_catalog.gd:338-350`.
- **Reproduce:** Let an army reach `State.RAIDING` in a town's outskirts, select it and Split. The new army copies `state == RAIDING`, `order == RAID` and `order_target`, but not `off_road`, `world_pos` or `raid`. `advance()` does nothing because it is not MARCHING, and `_step_raid()` returns because `raid.is_empty()`. It never loots, moves or returns on its own.
- **Expected:** Split is refused while raiding, or the new army continues the raid correctly.
- **Actual:** A ghost army that only a manual Return order can rescue.
- **Fix:** `split_army()` rejects `Armed.State.RAIDING`; the UI's Split disabled reason says "Can't split while raiding".
- **Risk:** Low. Copying the whole raid state would have been a bigger change.
- **Test:** `tests/test_orders.gd::test_split_is_refused_while_raiding`.

### P0-9. An army ordered to capture a town that became an ally during the march still sieged it — **fixed**

- **Where:** `scripts/sim/game_state.gd:1603-1620` (`_order_battle`/`_start_siege` re-used the target without re-checking diplomacy), contrasted with `_begin_raid()` at `:2066-2070`, which does re-check.
- **Reproduce:** Raise relation and become allied with the Baron while a Capture army is still on the road. On arrival `_order_battle()` starts a siege anyway, and `stationed_defenders()` treats the ally as friendly so only the garrison defends.
- **Expected:** "Allies can't attack each other" applies at resolution as well as at order time; the army turns home.
- **Actual:** The ally's town could be captured.
- **Fix:** `_order_battle()` now turns the army home when `dest.owner == a.owner` or `diplomacy.allied(dest.owner, a.owner)`.
- **Risk:** Low; same rule as `_begin_raid()` and `send_block_reason()`.
- **Test:** `tests/test_siege.gd::test_alliance_formed_during_the_march_aborts_the_siege`.

### P0-10. A captured town's army cap was filled by the previous owner's armies — **fixed**

- **Where:** `scripts/sim/game_state.gd:1256-1265` (`armies_of_town`), used by `create_block_reason()` and `_next_army_name()`.
- **Reproduce:** Let the Baron have two named armies out when Greywatch is captured. Selecting Greywatch then New Army returns "Army cap reached (2)" even though both armies belong to the Baron, and the capturer's army names skip 1st/2nd.
- **Expected:** Only the current owner's armies count toward the town's cap and names.
- **Actual:** Any army with `origin == town_id` counted.
- **Fix:** `armies_of_town()` also requires `a.owner == town(town_id).owner`.
- **Risk:** Low.
- **Test:** `tests/test_orders.gd::test_captured_town_cap_ignores_the_old_owners_armies`.

### P0-11. "Play again" started the new match paused — **fixed**

- **Where:** `scripts/ui/end_screen.gd:30-32`, `scripts/sim/game_state.gd:120-174`, `scripts/main.gd:97-98`.
- **Reproduce:** Win or lose, press Play again. `new_game()` does not reset `paused`, and `_on_match_ended()` set it true, so the fresh match opens frozen on "Resume". Pause menu Restart and Main menu New Game both set `paused = false`; only this path missed it.
- **Expected:** New match runs immediately.
- **Fix:** The Play again handler sets `Game.paused = false` after `new_game()`.
- **Risk:** Low.
- **Test:** Covered indirectly by the menu/Esc tests; no new assertion (the button changes scenes, which GUT cannot safely do inside a test).

---

## P1 — Balance problems

I did not retune the economy. These are evidence-based inconsistencies. Where the JSON
and docs disagree, the redesign spec wins (per `AGENTS.md`).

### P1-1. The GDD's Phase E1/E2 numbers are a balance generation behind the JSON

- **Where:** `docs/GDD.md:331-338`, `:359-361` (economy), `docs/GDD.md:36-45`, `:280-289` (units), `docs/GDD.md:84` (start state), against `data/economy.json:183-189,224-230,265-271,306-312,68-83,43-53` and `data/units.json`.
- **Evidence:** The GDD says Woodcutter 6/12/20, Farm 8/16/26, TH2 200 wood and a start of 20 gold / 6 footmen. The JSON has 10/16/26, 11/19/30, TH2 120 wood and a start of 30 gold / 4 footmen. The GDD pacing note ("7.5 wood/min, TH2 around 30 min") is the old curve; `tests/test_pacing.gd` expects TH2 at 12-15 min.
- **Suggested:** Update the GDD rows or mark them as a historical snapshot and point at `data/economy.json` / `data/units.json`. No balance change.
- **Status:** Not fixed; documentation-only and broad.

### P1-2. Market L4/L5 and the documented "3:2 at L5" swap are unreachable

- **Where:** `data/economy.json:646-649` (`market.max_level = 3`), `data/ai.json:141-172` (five rows of `max_offer_by_level` / `steps_by_level`), `docs/GDD.md:66-68,146,203-204`.
- **Evidence:** Trader level is `max(1, Market level)` (`scripts/sim/trade_board.gd:16-32`). Market stops at L3, so rows 4-5 (lot 4/5, max give 100/200) are dead data and the GDD's L5 text describes an unreachable state. Actual swap is 3:1, 2:1 at Market L3 (`data/ai.json:119-121`, `scripts/sim/trade.gd:8-15`).
- **Suggested:** Trim the tables and docs to 3 levels, or extend the Market to L5 in a dedicated economy pass. Do not change the economy here.
- **Status:** Not fixed; data/docs.

### P1-3. The fourth army cap is unreachable

- **Where:** `data/units.json:226-228` (`army_cap_max = 4`), `data/economy.json:504-507` (`barracks.max_level = 3`), `scripts/sim/game_state.gd:1219-1226`.
- **Evidence:** `army_cap = 2 + max(0, barracks - 3 + 1)` capped at 4. With Barracks max 3, real play caps at 3. `tests/test_orders.gd` reaches 4 only by calling `set_level("barracks", 4)`, which normal play forbids.
- **Suggested:** Decide whether a fourth army is intended. If not, set `army_cap_max` to 3 and update `docs/GDD.md:51` / `docs/REDESIGN_ARMIES_UI.md:10`; if yes, the Barracks needs a fourth level.
- **Status:** Not fixed; design decision.

### P1-4. `raid_burn_fields` is dead config and the docs disagree on 2 vs 3 fields

- **Where:** `data/units.json:233` (`raid_burn_fields: 2`), `scripts/sim/game_state.gd:2049,2103-2112` (uses `raid_max_fields` = 3 and burns each looted field), `scripts/sim/army.gd:35` ("burn up to 2"), `docs/GDD.md:53` vs `:347-348`.
- **Evidence:** No script reads `raid_burn_fields`. `tests/test_map_combat.gd:141-146` codifies 3 burned fields.
- **Suggested:** Pick one rule. If 2 is intended, cap `burn_fields` burns with `mini(looted, raid_burn_fields)` but keep 3 loot visits; if 3 is intended, delete the key and fix the comments.
- **Status:** Not fixed; behaviour change needs a design decision.

### P1-5. `trade_bias` is dead: all AI personalities trade at the same rate

- **Where:** `data/ai.json:38,64,89`; `scripts/sim/game_state.gd:1102,1120` uses only global `ai_offer_chance` / `ai_buy_chance`.
- **Evidence:** The GDD describes the Baron as trading a lot and the Merchant as a trade economy, but neither the offer nor the buy path reads the personality bias.
- **Suggested:** Wire `trade_bias` into the AI post/buy chance, or remove it and describe all AI as trading equally. Add a seeded test that the Merchant trades more than the Warlord.
- **Status:** Not fixed; AI balance.

### P1-6. The GDD's Exchange formula is wrong by 100x at the reference stock

- **Where:** `docs/GDD.md:69` says `mid = base x 20 / stock`; `docs/GDD.md:147` says `base x 20 / (stock / 100)`; code (`scripts/sim/exchange.gd:26-32`) and `tests/test_phase4_flow.gd:84-90` use `base x 2000 / stock`, so mid = base at the 2000 reference.
- **Suggested:** Fix the GDD §7 line to the §15 formula.
- **Status:** Not fixed; docs.

### P1-7. Wall-archer DPS ignored the raider's Blacksmith armour — **fixed**

- **Where:** `scripts/sim/outskirts.gd:140-160` passed `null` as the target town to `Military.combatant_stats`, so armour research never reduced incoming arrows; `scripts/sim/game_state.gd:2168-2175` now passes the raider's home town.
- **Evidence:** With armour tier 3 (+6), the DPS should fall; before the fix both calls returned the same value.
- **Fix:** Added an optional `target_town` parameter and passed `home`.
- **Risk:** Low; default `null` keeps old callers/tests working.
- **Test:** `tests/test_map_combat.gd::test_wall_archer_dps_uses_the_raiders_armour_research`.

### P1-8. `Trade.deficit()` never returned `""` — **fixed**

- **Where:** `scripts/sim/trade.gd:37-53`.
- **Evidence:** With every produced resource at cap, `deficit()` still returned `"wood"`. `TradeBoard.ai_offer()` then posted a surplus-for-surplus trade, and `AiController.fix_deficit()` never concluded that nothing was short.
- **Fix:** Return `""` when the lowest share is at least 0.999 of the cap.
- **Risk:** Low; `fix_deficit()` already falls back to `_missing_resource()`.
- **Test:** `tests/test_phase4_flow.gd::test_deficit_is_empty_when_every_store_is_full`.

### Other evidence-based balance notes (not changed)

- `max_soldiers_per_side` is applied per `Engagement.add_army` call, not per side (`scripts/sim/engagement.gd:162,183`), while `BattleSim.deploy` applies it to the whole side (`scripts/sim/battle_sim.gd:240`). Two armies on one side can exceed the 150-soldier cap. Needs a battle-sim change, so deferred.
- Capture leaves the captured town's trade offers and `pending_refunds` in place; the capturer can receive the old owner's escrow (`scripts/sim/war.gd:65-92`, `scripts/sim/game_state.gd:1005-1109`). Real but medium; needs a capture-side cleanup pass.
- The GDD road-meeting distance says 4 m in §14 but 25 m in §16 and the data (`data/units.json:261`); the code uses 25 m. Docs only.
- The GDD AI grace period says 5 min in §8/§15 but the JSON and §19 say 360 s; code uses 360. Docs only.
- `tests/test_ai_solvency.gd:51-58` dereferences `Game._first_town_of(owner)` before the `held <= 0` guard. The current seed keeps an AI alive, so it is latent; a future seed can crash the test.

---

## P2 — Quality-of-life ideas

The table records what I checked, what was missing, and what I did. Effort is for a
follow-up in this codebase, not the time spent here.

| # | Item | What was missing / awkward | Where | Suggested change | Effort | In this PR? |
|---|---|---|---|---|---|---|
| 1 | Hotkeys | No camera-reset/home key; `F` keeps the old zoom. | `scripts/world/camera_rig.gd`, `scripts/main.gd:135-145` | Bind `Home` to reset zoom to 110 and centre the capital; document it in Keybinds. | Quick | **Yes** |
| 2 | Hotkeys | Speed keys `1/2/3` changed speed but left the game paused, unlike the top-bar buttons. | `scripts/main.gd:167-176`, `scripts/ui/top_bar.gd:91-96` | `Game.paused = false` before `set_speed()`. | Quick | **Yes** |
| 3 | Hotkeys | Tooltips promised Enter in the army picker and New Game, but nothing bound it. | `scripts/ui/army_picker.gd:56`, `scripts/ui/new_game_panel.gd:49` | `_unhandled_input` Enter handlers (LineEdit keeps its own Enter). | Quick | **Yes** |
| 4 | Tooltips | Keybind list said right-click repeats "a visible button"; it only attacks/defends/halts with an army. | `scripts/ui/keybinds.gd:17` | Reworded to the real behaviour. | Quick | **Yes** |
| 5 | Tooltips | Diplomacy's Market swap tooltip said "2:1 at any Market (3:2 at L5)"; actual is 3:1 / 2:1 at L3. | `scripts/ui/diplomacy_panel.gd:98` | Corrected text. | Quick | **Yes** |
| 6 | Notifications | Build and repair completion were not logged or toasted; only training/research were. | `scripts/sim/game_state.gd:559-590` | Log `"<Building> L<n> complete"` / `"Repair complete: <Building>"` for the player. | Quick | **Yes** |
| 7 | Notifications | Grain/gold desertion was silent (signals existed, no UI listener). | `scripts/sim/game_state.gd:559-590`, `scripts/sim/economy.gd:138-162` | Aggregate deserters per tick and log one line, e.g. `"Ashford: 2 Footman deserted (grain or wages empty)"`. | Quick | **Yes** |
| 8 | Notifications | Toasts kept aging while hidden behind a modal, so events expired unseen. | `scripts/ui/toasts.gd:38-46`, `scripts/ui/match_ui.gd:496-497` | Freeze `_process` while `not visible`; resume on close. | Quick | **Yes** |
| 9 | Trade clarity | No expiry countdown anywhere; tiles vanished with only one log line. | `scripts/ui/trade_strip.gd:284-323`, `scripts/ui/place_trade_panel.gd:301` | `TradeBoard.expiry_left()` plus "Expires in mm:ss" in the tooltip and "offers expire after 90 s" in the Place panel. | Quick | **Yes** |
| 10 | Trade clarity | Place Trade's block reason was only in the disabled button's tooltip. | `scripts/ui/place_trade_panel.gd:404-419` | Visible red reason label under the summary (short of a resource, board full, too many offers, minimum lot). | Quick | **Yes** |
| 11 | Queue clarity | Build/training cancels refunded correctly after the P0-4 fix, but the queue could not show a finished build. | `scripts/ui/queue_chips.gd`, `scripts/sim/game_state.gd` | The build-completion log in #6 covers the missing feedback; chips already show progress and a cancel X. | Quick | **Yes** (logging) |
| 12 | Confirmations | Demolish (Backspace) and Break Alliance are one click; Restart/Quit discard the match with no confirm. | `scripts/ui/action_catalog.gd:487-489`, `scripts/ui/diplomacy_panel.gd:63`, `scripts/ui/pause_menu.gd:41-42` | One small reusable confirm popup with the refund/penalty preview. | Quick-medium | **No** — a new popup plus tests is more than a quick win; deferred |
| 13 | Camera | Panning continued behind modals and while paused, and arrow keys moved the map while a SpinBox had focus. | `scripts/world/camera_rig.gd:41-61` | Skip `_process` while `Game.paused` or a visible control has focus. | Quick | **Yes** |
| 14 | Camera | No follow mode for a marching army. | `scripts/world/camera_rig.gd`, `scripts/main.gd:142-150` | Add a follow target and an F/`double-F` toggle. | Medium | **No** — separate camera feature |
| 15 | Selection | Only own armies get a map ring; selected buildings/plots/towns and enemy armies get none. | `scripts/ui/match_ui.gd:459-476`, `scripts/world/town_visual.gd` | Draw a gold ring for the selected plot/site and pass enemy army ids too. | Medium | **No** — visual work that may conflict with Codex |
| 16 | Selection | A click on empty ground silently cancelled Attack/Raid targeting. | `scripts/ui/match_ui.gd:651-663` | Keep target mode on a grass click and re-show the hint. | Quick | **No** — deliberate behaviour change; deferred to avoid surprising test expectations |
| 17 | Overlay input | Map clicks selected/targeted through the empty space beside a centred modal, while the form still used its old target. | `scripts/main.gd:202-226`, `scripts/ui/match_ui.gd:116-118` | Early-return in `_unhandled_input` while `ui.overlay_open()`. | Quick | **Yes** |
| 18 | Route preview | The dotted route and ETA froze at the values from the moment of the order; it did not tick with the march. | `scripts/ui/match_ui.gd:494-505,686-693` | Refresh the route from the 0.25 s `refresh()` loop. | Quick | **Yes** |
| 19 | Idle armies | No idle-army badge or reminder; only the hidden Armies popup shows order names. | `scripts/ui/match_ui.gd:430-455` | A one-shot "Army idle" toast on arrival and an idle count on the Armies link. | Medium | **No** — notification design; deferred |
| 20 | Victory/defeat | No "Towns 1/3" HUD; the end screen is a small panel, has no reason line and leaves the command panel clickable behind it. | `scripts/ui/top_bar.gd:180-202`, `scripts/ui/end_screen.gd:48-58` | Add a towns-held chip, a full-screen dim and a result reason. | Medium | **No** — layout change; would conflict with the theme work |
| 21 | Tutorial | Hints said "Send army" without teaching New Army (N), and named a non-existent "Hold at town"; the Embassy sentence implied trade needed it. | `scripts/ui/tutorial.gd:4-13` | Mention New Army (N), use Defend Walls, clarify that the Embassy is only for alliances. | Quick | **Yes** |
| 22 | Queue layout | Queue chips are one unbounded row; ~18 chips can cover the minimap/trade strip. | `scripts/ui/match_ui.gd:68-74`, `scripts/ui/queue_chips.gd:47-63` | Flow/two rows or a "+N more" popup. | Medium | **No** — layout change |
| 23 | Save/settings | Settings persist, but matches do not; there is no Continue. | `scripts/core/settings.gd`, `scripts/ui/main_menu.gd:4-6` | Full Game serialization + Continue. | Large | **No** — explicitly out of scope |
| 24 | Unaffordable feedback | Build/Train show a disabled reason, but Place Trade hid it in a tooltip; the `MilitaryTab` "Max" button could try a zero batch. | `scripts/ui/place_trade_panel.gd`, `scripts/ui/military_tab.gd:136-140` | Visible reason (#10); disable Ctrl/zero attempts. | Quick | Place Trade **yes**; Max cleanup deferred |
| 25 | Army picker | The Burn fields checkbox stuck across opens and unchecking it did not turn burn off. | `scripts/ui/army_picker.gd:47-51,63-74,118-122` | Reset per open and always apply the checkbox value. | Quick | **Yes** |
| 26 | End screen | "Play again" started paused (P0-11). | `scripts/ui/end_screen.gd:30-32` | Clear paused after `new_game()`. | Quick | **Yes** |
| 27 | End screen | `stats["units_lost"]` omitted garrison losses in a siege. | `scripts/sim/game_state.gd:1996-2000` | Pass `e.losses_of(GARRISON_KEY)` into `_count_battle` when the player is the defender. | Quick | **Yes** |

---

## Out of scope for this PR (note only)

These areas are in flight or just landed; I did not change them.

- **Fog of war, intel L0-L5, advisor reports (PR #129):** `scripts/sim/intel.gd`,
  `scripts/sim/advisor_report.gd`, `scripts/ui/advisor_panel.gd`, related tests.
  Observation: `game_state.gd:_visible_road_nodes()` indexes
  `intel.territory_road_hops[level]` with a 3-element array. Today
  `map_wide_level == 3` short-circuits level 3 in the three callers, so it does not
  crash; raising `map_wide_level` or adding a Watchtower level would make it
  out-of-bounds. Deferred with the fog owner.
- **Army auto-reinforcement, recruit auto-join, walking out to a raiding army,
  "Spawn to" picker, faster parallel training (PR #130,
  `deepseek/army-reinforce`):** I did not rewrite spawn/training/queue-parallel
  logic. The Split-while-raiding guard (P0-8) is a refusal, not a new army feature,
  and does not touch training.
- **UI visual theme, button hover/select animations, sound assets, 3D/Blender
  models (Codex):** no theme, animation, SFX or `.glb` edits. New labels/tooltips
  use the existing `UiTheme` colours and controls.
- **Old issues/PRs #13, #15, #16, #1-#8 and art branches:** untouched.

---

## Already good

- **Economy core:** output by level, +25% outside plots, 0 while burned/under
  construction, storage caps, taxes 0/1/2, Hideout 15%, grain and gold upkeep and
  desertion for the garrison, tool bonuses, the 1x/2x/4x speed table.
- **Buildings:** plot caps 5/9/13, level caps, unique buildings, costs/times,
  repair 50%/half time, demolish refund and plot freeing. The new queue guard
  closes the one hole I found.
- **Trade board:** lot maths, trader levels/max offers, escrow, full-storage
  rejection, outbid replacement with refunds, board cap, expiry and pending
  refunds. It is careful about never clamping goods away; I reused that rule for
  build cancellations.
- **Orders:** path/ETA/slowest-unit speed, recall lock, split/merge, disband,
  raid/capture/siege as live Engagements, morale retreat, free hits, capture
  consequences. The only order bug I found was the Retreat lock (P0-2).
- **AI:** one controller per active rival, opening build order, deficit fixing,
  plot caps, gold reserve, attack-ratio choices, warning responses, trade. AI uses
  the same `Game` API as the player except the Embassy bypass that I fixed for
  alliances.
- **Combat:** deterministic seeded `BattleSim`, near/far tick parity, wall archer
  slots, breach, capture ring, siege-engine gate rule, damage/armour/research.
- **UI:** the 5x3 action grid, disabled reasons and rich tooltips, the queue bar
  and chips, the Esc chain, Settings persistence, minimap with frustum, warning
  banner with three responses, advisor archive in the Log, end screen stats.
- **Tests:** 30 test scripts, no skipped/pending/assert-free tests; strong coverage
  of economy, buildings, trade, orders, sieges, intel, AI solvency and UI wiring.
  The suite is green on this branch.

---

## Implemented in this PR

Bugs fixed:

1. Block a second queued upgrade on the same plot (P0-1) and add a guard test.
2. Allow manual Retreat from a live siege/battle (P0-2) and test it.
3. Reject zero/negative direct trades so relation cannot be farmed (P0-3).
4. Park refund overflow in `pending_refunds` instead of destroying it (P0-4).
5. Add gold to the Exchange valuation table so AI surplus-for-gold offers work;
   block gold-for-gold Exchange trades (P0-7).
6. Refuse Split while raiding (P0-8).
7. Abort a capture when the target becomes an ally during the march (P0-9).
8. Ignore the previous owner's armies in a captured town's army cap/names (P0-10).
9. Start Play again unpaused (P0-11).
10. Use the data wall-defence bonus in the attack outcome band instead of a
    hardcoded 25% (`scripts/ui/action_catalog.gd:573`).
11. Include garrison losses in the player's `units_lost` stat after a siege.
12. Pass the raider's Blacksmith armour into wall-archer DPS.
13. Make `Trade.deficit()` return `""` when all stores are full.

Quality of life added:

- Tour camera reset on `Home` (reset zoom + centre capital), listed in Keybinds.
- Speed keys `1/2/3` resume play like the top-bar speed buttons.
- Correct right-click description and Market-swap tooltip.
- Enter now really sends in the army picker and starts New Game (outside the seed field).
- Build/repair completion and unit desertion are logged and toasted.
- Toasts no longer age while hidden behind a modal.
- Trade tiles show an expiry countdown; the Place panel says offers last 90 s and
  shows its block reason inline.
- Burn fields resets each picker open and can be turned off.
- Map clicks no longer change the selection behind a modal/picker/pause menu.
- The selected army's route preview now updates with the march instead of freezing.
- The tutorial teaches New Army (N), uses the real banner button names and
  clarifies that the Embassy is only for alliances.
- Camera panning stops while paused or while a focused UI field is using the arrows.

Deferred (see the tables above): multi-town/captured-capital UI binding, away-unit
desertion, demolish/break-alliance confirmations, camera follow, selection rings,
idle-army alerts, queue-chip overflow, towns-held HUD/end-screen redesign, save
games, Market L4/L5 / army-cap-4 balance decisions, GDD number refresh.

## Tests

`./tools/run_tests.sh` (GUT 9.7.1, Godot 4.7.2): **322 tests, 322 passing**, 0
skipped. The three baseline failures on this machine were environmental
(`$HOME` is read-only, so `user://` could not be created); with a writable
`HOME` the untouched base commit is green too. This PR adds tests for the new
queue guard, retreat-in-siege, zero/negative trades, refund overflow, AI
gold offers, deficit-empty, split-while-raiding, captured-town cap, alliance
abort, wall-archer armour, picker burn reset, trade expiry countdown, toasts,
tutorial copy, speed-hotkey resume and Home camera reset.

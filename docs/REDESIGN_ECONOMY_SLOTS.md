# Lumbria: Economy & Build-Slot Redesign (Phases E1 to E3)
Author: Game Designer agent, from Super PantMan's design (29 Nov 2026). Builds on the PR #121 scale (start 50 of each resource; the starting treasury is **20 gold + 100 silver = 300 silver value**). The currency is **10 silver = 1 gold**, stored as two balances: `stock["gold"]` = whole gold coins and `stock["silver"]` = 0..100 silver coins (section 11). All values are per minute at 1x and are tunable starting values. **Implement after Phase D (#122) lands.** Put all values in `data/economy.json`.

## 1. Town Hall & slots
- Fixed plots per town: 6 INSIDE the walls and 10 OUTSIDE in the outskirts, 16 in total. **Outside plots accept ONLY raw production: Woodcutter, Quarry, Iron Mine and Farm.** **Inside plots accept everything EXCEPT those four**: Sawmill, Stonemason, Foundry, Mill, Market, Barracks, Archery Range, Siege Workshop, Blacksmith, Embassy, Watchtower and Storehouse. The Town Hall and the Wall don't use a plot.
- Buildable plots by Town Hall level: TH1 (early) 5, TH2 (mid) 9, TH3 (late) 13. With only 6 inside plots, a late-game town always has at least 7 buildings exposed outside.
- Outside plots give +25% output (fertile land) but can be raided. Inside plots are safe until the town is captured.
- No building can be a higher level than the Town Hall, so TH1 allows L1 buildings only.
- Demolishing is free, refunds 50% of the wood and stone, and frees the plot.
- TH2 costs 120W 90S 40I and takes 90s. TH3 costs 320W 260S 90I and takes 180s. Both are resource-only; no gold.
- Storage cap per resource: TH1 300, TH2 800, TH3 2000. A Storehouse adds +300 at L1, +700 at L2, +1500 at L3.
- The top bar shows plots used, e.g. "Plots 4/5".
- Nothing produces anything until its building exists, and the Town Hall itself produces nothing. The only flat income is taxes: 0 at TH1, 10 silver (1g)/min at TH2, 20 silver (2g)/min at TH3.

## 2. Resource buildings (output at L1 / L2 / L3; outside plots add 25%)
PRODUCTION buildings, the main income:
- Woodcutter: wood 10/16/26
- Quarry: stone 10/16/26
- Iron Mine: iron 7/12/20
- Farm: grain 11/19/30

ECONOMIC buildings give a little of their resource plus gold:
- Sawmill (wood), Stonemason (stone), Foundry (iron), Mill (grain).
- Each gives 2/4/6 of its resource (Foundry iron 1/2/4) plus 10/20/40 silver (1g/2g/4g) per minute.

Example: 2 Woodcutters plus 1 Sawmill at L1 give 22 wood and 10 silver (1g).

Costs (wood/stone/iron) and build times:
- Woodcutter L1: 15/10
- Quarry L1: 20/5
- Farm L1: 15/10
- Iron Mine L1: 20/15
- Every production building: L2 60/40/10, L3 150/120/50. Times are 20s (L1), 45s (L2) and 90s (L3).
- Every economic building: L1 30/25/5, L2 80/60/20, L3 180/150/60. Times are 30s, 60s and 120s.

## 3. Other buildings
All use a plot. L2 needs TH2 and L3 needs TH3. Costs are W/S/I; Phase E2 removed gold from every building cost.
- **Barracks:** L1 10/30 unlocks Footman and Spearman. L2 80/80/20 unlocks the Trained versions. L3 200/200/80 gives -25% train time and +1 army cap.
- **Archery Range:** L1 40/20 unlocks Bowman. L2 90/60/25 unlocks Crossbowman and Skilled Bowman. L3 200/150/80 unlocks Skilled Arbalest.
- **Siege Workshop** (needs TH2): L1 120/100/50 unlocks the Catapult. L2 (TH3) 250/200/100 unlocks the Siege Engine. Maximum level is 2.
- **Blacksmith:** weapons, armour and tools research tiers 1-3, one tier per Blacksmith level. L1 40/40/10, L2 100/100/40, L3 220/220/120.
- **Market:** L1 unlocks the trade board, Quick Swap and the Exchange; L2 adds price trends and larger limits, L3 adds Bulk Sell. L1 15/10 (10s), L2 80/50/10 (45s, TH2), L3 160/120/15 (90s, TH3).
- **Embassy** (needs TH2): alliance slots, 1 at L1 and 2 at L2. L1 80/80/20, L2 160/160/40.
- **Watchtower:** intel L1 to L3 (section 8). L1 40/60, L2 120/160/60, L3 250/300/140.
- **Storehouse:** L1 30/20, L2 70/50/10, L3 150/120/40. At L2 and above it also works as the Hideout, protecting 15% of stock from raids.
- **Wall** (no plot): L1 20/60, L2 40/200/40, L3 0/500/150.

## 4. Raids under the slot system
- Raiders loot from the town's stock, with the Hideout share protected.
- Every outside building they successfully raid is BURNED, with no toggle, at 8s per building. A tile counts as raided once the army spends `raid_burn_time_s` (8s) on it without being driven off; it burns even when the defender's stock is empty, and a burned building produces nothing until repaired.
- Repair costs 50% of the building's last upgrade cost in resources only (never gold), and takes **1.5x the old repair time**, i.e. 75% (`repair_time_share` 0.75) of the build time of its current level.
- Inside buildings are only lost when the town is captured, and a capture lowers every building by 1 level, down to a minimum of L1.

## 5. Game speed
The speeds are 1x, 2x and 4x (4x replaces 3x), on the 1, 2 and 3 keys.

## 6. Units
Currency costs are stated in the coin that fits the phase of the game (10 silver = 1 gold): **cheap early units cost silver** (`{"silver": 60}`), while **trained, skilled and siege units cost whole gold** (`{"gold": 20}` etc.). Purchasing power is unchanged from the old single-silver table (60s = 6g = 60 silver value). Upkeep is per minute: grain for every unit, plus silver wages for trained / skilled / siege units; wages stay exactly 1.5s/min (displayed as 2s) instead of being rounded in data. Combat stats stay as in GDD section 4. This table and its costs, upkeep, wages and train times live in `data/economy.json` under `"units"`; combat stats stay in `data/units.json`.

| Unit | Cost | Upkeep (per min) | Train |
|---|---|---|---|
| Footman | 60s + 2 iron | 0.2 grain | 4s |
| Spearman | 60s + 2 iron | 0.2 grain | 4s |
| Bowman | 60s + 2 wood | 0.2 grain | 5s |
| Trained Footman | 20g + 8 iron + 2 wood | 0.5 grain + 1s | 8s |
| Trained Spearman | 20g + 9 iron + 2 wood | 0.5 grain + 1s | 8s |
| Crossbowman | 24g + 10 iron + 5 wood | 0.5 grain + 1.5s | 9s |
| Skilled Bowman | 22g + 8 wood + 4 iron | 0.5 grain + 1.5s | 9s |
| Skilled Arbalest | 45g + 14 iron + 10 wood | 0.8 grain + 3s | 13s |
| Catapult | 50g + 15 wood + 15 stone + 10 iron | 1 grain + 3s | 20s |
| Siege Engine | 100g + 30 wood + 25 stone + 30 iron | 1.5 grain + 6s | 30s |

Every training building has parallel slots by level: Barracks and Archery Range 5 / 10 / 15, Siege Workshop 5 / 10 (data in each building's `effects.train_slots`). Each unit runs its own timer; queued units beyond the slot cap wait and start as soon as a slot frees. Finished units join the army chosen in the Train panel (or Garrison) as described in `docs/REDESIGN_ARMIES_UI.md`.

Shortfalls (intervals and the damage penalty are in `data/economy.json`):
- Grain at 0: one unit deserts every 10s, cheapest units first.
- Silver at 0: units that draw wages fight at -30% damage and no new units train. After 60s unpaid, one of them deserts every 15s. Cheap units draw no wages, so they do not desert from an empty treasury.

## 7. Silver/gold sinks and income
Silver buys soldiers; buildings and repairs are paid in resources. The sinks that remain are:
- Buying trained, skilled and siege units (silver/gold is the majority of their purchase price).
- Silver wages for trained, skilled and siege units.
- Buying resources at the Lumbria Exchange (the market buy price in silver).
- Selling surplus resources to the town-centre **Bank** (the Exchange sell side), which pays the market sell price in silver/gold (section 13).
- There is **no buyer/taker fee** any more: taking a trade-board lot earns the taker a Market-level bonus too (section 12 J).

Income arrives from:
- Economic buildings: Sawmill / Stonemason / Foundry / Mill give 10/20/40 silver (1g/2g/4g) per minute by level.
- Town Hall taxes: 10 silver (1g)/min at TH2, 20 silver (2g)/min at TH3.
- Selling surplus resources on the trade board: the ask plus a **seller bonus** of 20/25/30% of the market value at Market L1/L2/L3 when your offer is taken. Taking a lot also earns the taker a 10/13/16% bonus. Both are capped per rolling 60s (40/80/150s, section 12 J).
- Selling resources at the Exchange for the market sell price (spread 5/3/1% by Market level), plus L3 Bulk Sell at the mid price.
- Raid loot (resources and stolen silver).
- Guild trade: the neutral Lumbria Merchants' Guild keeps small offers on the board; taking one still earns your taker bonus.

Trade board rules (data in `data/ai.json` -> `trade.board` and `data/economy.json` -> `market.trader`): offers expire after 90/120/150s of game time at Market L1/L2/L3 and their unsold escrow is refunded. A better offer for the same give/want pair replaces worse offers; their escrow is refunded and the owner gets "Your trade was outbid". The board is capped at **14** live offers. A refund that does not fit in the store is parked on the town and credited as room appears, so goods are never clamped away.

Phase E2 deliberately removed the other gold sinks: there is no gold rush-build, repairs cost resources only, alliances cost no gold (no proposal fee or tribute), Blacksmith research costs no gold, Watchtower / intel research costs resources, Market and Embassy cost resources, and L3 buildings and TH3 cost resources. A small TH3 gold cost was not needed once the pacing was tuned.

## 8. Intel (the late-game investment)
An ADVISOR REPORT arrives every 10 in-game minutes, first at 10:00. It opens as a toast and a modal, and you can re-read it from the Log. It shows two leaderboards:
- ECONOMIC POWER: resource output per minute plus stock value divided by 10.
- MILITARY POWER: the summed cost value of all units.

The data is a snapshot from 5 minutes earlier.

There is now FOG OF WAR. Every town and road location is always known. You can always see your own territory, the outskirts of every town, and 1 road node beyond them.

| Level | Source | Reports | Warnings | Map |
|---|---|---|---|---|
| L0 | no Watchtower | your own rank only ("3rd of 4 in economy") | ETA plus or minus 50% | base visibility |
| L1 | Watchtower L1 | ranked names on both boards, no numbers | exact ETA and attacker's name | enemy armies on roads within 2 nodes of your territory |
| L2 | Watchtower L2 | scores as bands (Weak, Moderate, Strong, Dominant), plus the diplomacy web (who is allied with whom) | army size band | armies within 3 nodes |
| L3 | Watchtower L3 (needs TH3) | exact scores with trend arrows | composition, and whether it's a raid or a capture | armies map-wide, live |
| L4 | Spy Network: research at the Watchtower, 150 resources (E3), needs L3 | exact unit counts; each rival's Town Hall level, the buildings on their plots and an estimate of their stock | | click an enemy town to inspect it |
| L5 | Royal Cartographers: 250 resources (E3), needs L4 | reports every 5 minutes with live data, and AI intent ("The Warlord plans to raid Greywatch") | | |

Allies share their intel level with you. Each AI acts on its own intel level, which follows its Watchtower level.

## 9. Pacing target (1x, Normal)
- 0:00: start with 50 of each resource, **20 gold + 100 silver (300s value)**, 4 footmen and TH1 (0/5 plots). Build a Woodcutter and a Quarry outside, leaving 15 wood and 35 stone.
- 0:20: wood and stone start flowing at 12.5 per minute each (outside plots).
- About 1:30: build a Farm, so grain starts flowing.
- About 3:00: build an Iron Mine, so all four resources are flowing.
- About 4:30: build the Barracks. Plots are now 5/5, so you have to choose.
- By 5:00: train the first 3 to 4 cheap units. Four Footmen cost 240s (24g) + 8 iron, so the opening treasury covers them; the next choice is a Storehouse or an economic building.
- After TH2: add two Woodcutters, one Quarry outside and a Sawmill inside (economic buildings go inside now), then upgrade a Woodcutter and the Quarry before saving for TH3. The Sawmill plus TH2 taxes are the first sustained silver income; selling surplus on the trade board (seller + taker bonuses, section 12 J) supplements it.
- The AI grace period ends at 6:00.
- Target TH2 at 12 to 15 minutes, TH3 at 28 to 32 minutes, and a full match of about 45 minutes. The headless pacing test lands TH2 at about 12:20 (done 13:50) and TH3 at about 29:00 with that build order.

## 10. Build phases
- **E1, slots and economy** (Claude Opus, extended thinking)
  - Scope: data-driven building definitions in `data/economy.json`, the 6+10 plots per town, Town Hall levels with plot caps and level caps, production and economic outputs, the outside bonus, costs, build and upgrade, demolish, storage, the 0-production start, taxes, raid burn and repair under the new rules, the 1x/2x/4x speeds, and the AI economy rewritten to use plots.
  - UI: clicking a plot opens a Build grid, with disabled reasons such as "Plots 5/5" or "Needs Town Hall 2".
  - Acceptance: the 5-minute pacing plays out; plot and level caps are enforced; burned outside buildings stop producing; GUT tests cover outputs, caps, costs and demolish.
- **E2, units and gold** (DeepSeek, from the owner's 18:28 override)
  - Scope: the gold-heavy unit table in `data/economy.json` `"units"`, grain upkeep plus gold wages, the grain / gold shortfall rules, the smaller gold-sink list (units and Exchange only), no gold in buildings / repairs / alliances / research, trade-board expiry with safe refunds, outbidding and a data-driven board cap, the TH2/TH3 pacing tune, and AI military spending under the new costs.
  - Acceptance: tests cover the costs and train times, grain and gold upkeep, cheapest-first grain desertion, unpaid gold desertion / -30% damage / no training, the 5:00 and TH2/TH3 pacing windows, trade-board expiry / full-storage refund / outbid / cap, and an AI vs AI simulation that runs 45 minutes without bankrupting itself.
- **E3, intel and fog** (Claude Opus, extended thinking)
  - Scope: fog of war, intel levels 0 to 5, the advisor report with its 5-minute-old snapshot and the power formulas, the report modal and log entry, enemy town inspection, and the AI using intel.
  - Acceptance: each level reveals exactly what the table in section 8 says (covered by tests), and the first report arrives at 10:00 game time at every speed.

## 11. Market currency (gold and silver)
The treasury is **two balances**: `stock["gold"]` holds whole gold coins and `stock["silver"]` holds 0..100 silver coins. **10 silver = 1 gold.** Silver above 100 auto-converts in 10s -> 1g steps (`while silver > 100: silver -= 10; gold += 1`), so silver always ends in 0..100; gold is unbounded. Exactly 100 silver is allowed and does not convert. Every add/charge goes through `Treasury.add` / `Treasury.pay` so the rule is never bypassed. `Game.gold_of(town_id)` / `Game.silver_of(town_id)`, `Town.gold()` / `Town.silver()` and `Town.total_silver_value()` expose the balances. A new game starts at **20g + 100s** (300 silver value); old single-silver saves migrate with `Treasury.migrate_stock` (305 -> 30g 5s).

Display uses `Currency.format` (`0s`, `5s`, `1g`, `2g 5s`, `30g`):

| Silver | Display |
|---|---|
| 0 | `0s` |
| 5 | `5s` |
| 10 | `1g` |
| 25 | `2g 5s` |
| 300 | `30g` |
| -25 | `-2g 5s` |

Income and wages are float rates per minute, but the treasury only holds whole coins. `Economy.tick` accrues a fractional remainder on the town (`Town.gold_remainder`) and credits/charges whole silver of value as it crosses 1s; each credit is an `Treasury.add`, so the cap/conversion applies. Costs are expressed as `{"silver": 60}` or `{"gold": 20}` (or both), converted with `Treasury.cost_silver` (gold x 10 + silver). Payment spends silver first, then breaks gold coins (1g -> 10s) and keeps the change; a short treasury blocks the action with `Needs Xg Ys`. Instant costs round up (buy price, fee) and instant income rounds down (Exchange sell proceeds); trade bonuses round half-up. The top bar shows both balances and the net rate, e.g. `Gold 20  Silver 100` with `+1g`.

### Market prices
One shared `Market` object (`Game.market`) holds a price in silver per produced resource. Base prices live in `data/economy.json` -> `market.base_prices`:

| Resource | Base | Clamp band (0.7x to 1.5x) |
|---|---|---|
| Wood | 10s | 7s to 15s |
| Stone | 10s | 7s to 15s |
| Iron | 20s | 14s to 30s |
| Grain | 10s | 7s to 15s |

The top bar shows the price under each resource; trade-board tiles, bonuses and the Exchange all read the same price. Taking a board lot whose give side is a resource nudges that price up (you are buying); when your own offer is taken the give side is being sold, so its price drifts down. When the give side is gold, the want-side resource moves the opposite way. Exchange buys lift the price and Exchange sells lower it. AI-to-AI board lots are a reallocation between rivals and do not move the shared price. Each nudge is `0.2% x base per unit`, capped at `4% x base` per trade. A slow mean reversion (`10%` of the gap per minute) pulls prices back toward base, and every price is clamped to the band, so a busy board cannot stick at a cap forever.

### Trade-board bonuses (v2: no taker fee)
- **Seller bonus:** when your offer is taken you earn a share of the market value of the goods you sold (the give side): **20% / 25% / 30%** at Market L1 / L2 / L3, rounded half-up to whole silver. A lot worth under 3s can round to 0.
- **Taker bonus:** taking someone else's lot earns you **10% / 13% / 16%** of the market value of the goods you receive (the give side), by your Market level, rounded half-up. There is no fee.
- **Rolling cap:** each town's trade bonuses are capped per rolling 60s at **40s / 80s / 150s** by Market level. Bonus beyond the cap is 0 and the UI shows "bonus capped". The cap applies to seller and taker bonuses together.
- If give or want is `gold`, only the commodity side is valued; a gold-for-gold lot has no bonus. Resource-for-resource values the give side.
- Expired, cancelled and outbid offers refund escrow only: no bonus.
- The bonuses are credited to the seller's and taker's treasuries in whole silver; the player sees a toast/log line such as `Sold 10 wood for 10 stone (+2g)` or `Bought 10 wood for 10 stone (+1g)`.

### Exchange
The Exchange spread is **5% / 3% / 1%** at Market L1 / L2 / L3 around the shared market mid, now in silver. A direct buy costs the market buy price (ceil to whole silver) and a direct sell pays the market sell price (floor to whole silver); there is no extra trade-board bonus on an Exchange sale. Base prices come only from the `market` block in `data/economy.json`; `data/ai.json` no longer carries `trade.exchange_base`. At Market L3 the Exchange also unlocks **Bulk Sell**: up to 50 of one resource at the mid price (no spread), once per 60s.

### Market tiers (L1 to L3)
A Market is cheap and purchased early: **L1 is 15 wood + 10 stone and takes 10s at Town Hall 1**, so it is affordable from the opening 50/50 stock with plenty left. It uses an inside plot and stays unique. **L1 unlocks essentially all trading**: posting and taking trade-board offers, the Exchange, Quick Swap, bonuses and price drift from your trades. **L2 adds the price-trend view and better caps; L3 adds Bulk Sell and the top caps/spread.**

| | Market L1 | Market L2 | Market L3 |
|---|---|---|---|
| Cost | 15 wood, 10 stone | 80 wood, 50 stone, 10 iron | 160 wood, 120 stone, 15 iron |
| Build time | 10s | 45s | 90s |
| Town Hall needed | 1 | 2 | 3 |
| Max offer size | 30 | 80 | 200 |
| Open offers per owner | 3 | 5 | 7 |
| Trade amount steps | 1, 5 | 1, 5, 10 | 1, 5, 50 |
| Offer lifetime | 90s | 120s | 150s |
| Exchange spread | 5% | 3% | 1% |
| Exchange volume per minute | 40 | 100 | 250 |
| Seller bonus | 20% | 25% | 30% |
| Taker bonus | 10% | 13% | 16% |
| Trade-bonus cap per 60s | 40s | 80s | 150s |
| Lot size (both sides) | 1 | 2 | 3 |

- `trader_level` **is the Market level, 0 when none is built**. With no Market the player and the AI cannot post offers, take lots, Quick Swap or buy/sell at the Exchange; the block reason is `Build a Market`. The top bar still shows the shared world prices so you can plan.
- **Exchange volume** is a rolling 60s window per town: buy units plus sell units count against the Market-level allowance, and a trade over the remaining allowance is rejected with `Exchange volume used (N/min)`. Without a Market the allowance is 0. The AI obeys the same cap.
- The tier values are data-driven in `data/economy.json` -> `market.trader` and `market.trade_rewards`. There are exactly **three rows**, and anything above L3 clamps to the top real tier.
- Quick Swap stays 3:1 at every Market level and 2:1 at L3. It is not a new L2/L3 feature.
- The neutral **Lumbria Merchants' Guild** owner is not a town: it cannot be raided, needs no Market and keeps up to 4 small live offers (5-10 unit lots near market price) refreshed at game start and every 20s, lifetime 90s. Taking a guild lot still needs your Market L1 and earns your taker bonus; the guild earns no bonus and has infinite stock.

### AI
The AI uses the same treasury, prices, bonus rules, Exchange prices and unit costs. It must build a Market before it posts, takes, swaps or uses the Exchange, and the same Market-level caps apply to it. Every personality keeps a Market in its opening / build weights, and the Market is built around 3:00. Its reserve thresholds were scaled x10 (`gold_reserve_min` 120s, `gold_low` 150s, board `ai_gold_low` 150s). It only takes a lot when it can pay the want side, and it counts its own taker bonus against the rolling cap.

## 12. Raids & Market v2

This section supersedes the raid and trade numbers above where they differ. All tunables live in `data/economy.json` (raid, send-cost and market keys) or `data/ai.json` (AI board behaviour).

### A. Raids always punish
- Every outer tile a raider successfully spends **8s** on (`raid_burn_time_s`) is **burned**, with no toggle. A tile is successful once the 8s completes without the raider being driven off; it burns even when the defender's stock is empty, and burns even when the raider's carry is full or the field yields 0 loot.
- A burned building produces 0 until repaired (`Economy.plot_output` returns {}), and its level does not count for effects until repaired.
- `Army.burn_fields` is a deprecated save/UI field only. The sim never reads it and the Burn Fields button/checkbox is gone.
- Carry no longer ends a raid before its first tile. The army visits every target tile in order (burning each), taking only what fits. Silver ignores carry.

### B. Repair time
`repair_time_share` is **0.75** (1.5x the old 0.5): a repair takes 75% of the build time of the building's current level. Repair cost stays 50% of the last upgrade cost, resources only, never silver.

### C. Gold theft
- On each raided tile a raider steals **8% of the defender's current treasury** (`raid_gold.share_per_tile`), rounded down.
- A town visit can steal at most **3 tiles' worth** (`raid_gold.max_tiles_per_visit` = 3): the per-visit cap is `floor(treasury_at_arrival x 0.08 x 3 x reward)`. Theft never takes the treasury below 0.
- Gold theft is scaled by the defender's raid reward % (D) and ignores carry capacity.

### D. Raid reward %
- Per owner (player or AI faction), `reward` starts at 100%.
- Each raid suffered (one per raiding army arriving at one of that owner's towns, i.e. one per town visit) adds an event. In the rolling **300s** window: `reward = max(20, 100 - 20 x raids_suffered_in_last_300s)`. Old events age out automatically and the reward recovers. The arriving raid uses the reward evaluated just before its own event is recorded, so the first raid earns 100% and later visits in the window earn less; this keeps `raid_preview` honest.
- Resource and gold loot are multiplied by `reward / 100` when each tile is looted. A multi-town raid drops the reward once per town visited, not once per tile.
- `Game.raid_reward_pct(owner)` and `Game.raid_preview(from_town, target_town, units, tiles)` are public. The preview returns `{reward_pct, expected_loot (resources + gold), send_cost_silver}`. The enemy town info text shows the reward %, and the raid picker shows expected loot vs the silver cost.

### E. Send cost (silver then gold, non-refundable)
`data/economy.json` -> `army_send_cost`:
- RAID: **20s base + 2s per unit**.
- CAPTURE (attack / conquer): **15g base + 5s per unit** (the same 150s + 5s; data states `{"gold": 15}` / `{"silver": 5}`).
- Paid through `Treasury` from the sending town at launch (silver first, then gold), never refunded (recall, defeat or disband included). If short, send/order is blocked with `Needs Xg Ys` (`Currency.format`).
- Reinforcements walking to an army already on a raid pay nothing. DEFEND, HALT, RETURN and INTERCEPT orders are free.

### F. Multi-target raids
- A raid order may hold **1 to 5** targets, each `{town_id, plot}`. Plots must be outer plots of rival towns; targets may span several towns. The army visits them in order, walks the roads between towns, then goes home. The send cost is paid once at launch.
- The raid reward drops once per town visited. The army still burns every listed tile even if carry is full, then returns with what it could carry.
- `Game.send_raid(from_town, targets, units)` / `Game.issue_raid(army_id, targets)` are the multi-target API. The old single-target `send_army` / `issue_order(RAID, town)` keeps working: it picks that town's richest tiles (up to `raid_max_fields` = 3), exactly as before, and all of them are now burned.
- Minimal UI: the raid picker has a `+ Add tile` toggle that appends the target town's next outer plot to the list (max 5) and shows the list with total send cost and expected loot. The map's target mode still sends the first click's town; the list is edited in the picker.

### G. Archers defend the outskirts
- Bowman, Crossbowman, Skilled Bowman and Skilled Arbalest in the **garrison**, in **DEFEND_WALLS** armies and in **DEFEND_OUTSKIRTS** armies fire continuously at raiders anywhere in the town's outskirts ring. No Wall is required.
- Each Wall level gives **+15%** archer damage (`wall_archer_damage_per_level`); there is no archer-slot cap for this outskirts fire. Damage uses the existing `wall_archer_dps` maths: mean hit minus armour, accuracy / interval, x `wall_archer_efficiency` (0.35).
- DEFEND_OUTSKIRTS armies still engage raiders in melee as before; their archers fire on top of that. A raid with no defending archers loses no units to arrows.
- Garrison bowmen fire at raiders on all 10 outer plots, not only the inner 0-20m.

### H. Placement
- **Outside: raw production only** (Woodcutter, Quarry, Iron Mine, Farm). Block reason: `Raw production only outside the walls`.
- **Inside: everything except those four** (economic buildings, Market, Barracks, Archery Range, Siege Workshop, Blacksmith, Embassy, Watchtower, Storehouse). Block reason: `Production goes outside the walls`.
- Every building in `data/economy.json` declares `"zone": "outside"` (the four raw producers) or `"zone": "inside"` (everything else). Enforced by `Town.zone_of`, `Town.can_place` / `plot_allows_building`, `Town.build_block_reason`, `Game.request_build`, the AI build planner, `Town.set_level` placement and the Build tab (`Town.allowed_buildings_for_plot` is the one list the UI uses).

### I. AI
- The AI pays the same send costs, obeys the same burn/repair/gold/reward rules and can send single-town multi-tile raid lists.
- When choosing raid targets it values expected loot at market prices plus stolen silver, multiplies by the target's reward %, subtracts the send cost, and skips targets whose score is <= 0. It prefers high-reward, high-value targets.
- When an AI town has suffered **>= 2** raids in the last 300s it prioritises training bowmen and keeps them in the garrison (they are excluded from the strike force while the pressure lasts).
- Each personality builds a Market around 3:00, sells surplus to the Bank (same prices and caps as the player) and posts/takes offers when it has a surplus.

### J. Market v2
- **L1:** 15 wood + 10 stone, 10s, Town Hall 1. L2 80/50/10 (45s, TH2) and L3 160/120/15 (90s, TH3).
- **No taker fee.** Seller bonus by seller's Market level: **20% / 25% / 30%**. Taker bonus by taker's Market level: **10% / 13% / 16%**. Both round half-up and are based on the same market value as before (commodity side if one side is silver/gold, else the give side).
- **Bonus cap per town per rolling 60s:** L1 **40s**, L2 **80s**, L3 **150s**. Bonus past the cap is 0 and shown as `bonus capped`.
- **Board scaling:** max offer **30 / 80 / 200**, open offers per owner **3 / 5 / 7**, lot size **1 / 2 / 3**, offer lifetime **90s / 120s / 150s**, Exchange spread **5% / 3% / 1%**, Exchange volume **40 / 100 / 250** per minute. Board cap **14**.
- **L2 price trends:** `Market.trend(resource)` returns the % change over the last 120s; the top bar shows a small arrow + % beside each price when the player has Market L2.
- **L3 Bulk Sell:** sell up to **50** of one resource at the market **mid** price (no spread), once per 60s per town.
- **Lumbria Merchants' Guild:** owner `guild`, not a town, cannot be raided, needs no Market, infinite stock and earns no bonus. At game start and every 20s it tops up to **4** live offers, each a 5-10 unit resource-for-resource or resource-for-silver lot near market price, lifetime 90s. Taking a guild lot needs Market L1 and earns the taker's bonus.
- **Data:** `market.trader` (limits), `market.trade_rewards` (bonuses/caps/window), `market.exchange_spread_by_level`, `market.trend_window_s`, `market.bulk_sell`, `market.guild`; AI board chance/cap in `data/ai.json` -> `trade.board`.
- **Tune:** an active Market L1 trader earns roughly **20-40s/min** from bonuses (inside the 40s rolling cap), and the section 9 pacing windows (TH2 12-15 min, TH3 28-32 min) still hold.

## 13. Bank & coins

The Bank is the owner's 21:40 addition. It is **unlocked by Market L1**, lives in the **town centre** (a selectable action/button on the town overview, no new plot and no new building id), and **is the Exchange sell side**: it stands ready to BUY wood, stone, iron and grain at the market **sell price** (mid x (1 - spread / 2), floored to whole silver). It therefore shares the Market-level spread (`5% / 3% / 1%`) and the per-town rolling Exchange volume cap (`40 / 100 / 250` units per 60s) with the Exchange. Selling to the Bank uses `Exchange.sell`, so the price drift, volume events and town signals are identical.

| Resource | Base mid | Bank L1 price | Bank L2 price | Bank L3 price |
|---|---|---|---|---|
| Wood | 10s | 9s | 9s | 9s |
| Stone | 10s | 9s | 9s | 9s |
| Iron | 20s | 19s | 19s | 19s |
| Grain | 10s | 9s | 9s | 9s |

(Prices are per unit at the current mid, clamped by the section 11 band; the floor makes the 3% / 1% spreads collapse to the same whole silver at these bases. Prices rise and fall with the shared market.)

Bank rules:
- No Market -> block reason `Build a Market`; the Bank panel and button are disabled.
- The Bank lists one row per resource with its standing price and **Sell 1 / 5 / 10 / Max** buttons. Max is `min(stock, Exchange volume left)`.
- Proceeds are credited through `Treasury.add`, so they stack into the 0..100 silver balance and auto-convert to gold above 100.
- The AI uses `Game.ai_bank_sell` on the same rules and caps: above a 40-unit resource reserve it sells the surplus to the Bank before posting on the trade board.
- The trade board's `gold` side remains **silver value** (a 1-gold ask on the board is 1s), so board prices and old tests keep their meaning; the Bank is the way to turn resources into actual gold coins.

Coin rules (section 11):
- `stock["gold"]` = whole gold coins, `stock["silver"]` = 0..100 silver.
- On add: `while silver > 100: silver -= 10; gold += 1` (large deposits convert in one step with the same result). From 0g 95s, `+20s -> 2g 95s`; from 1g 95s, `+20s -> 3g 95s`; from empty, `+1000s -> 90g 100s`.
- Exactly 100s stays 100s; the next silver converts 10s.
- Pay: use silver first, then break as many 1g coins as needed; the change stays in silver. A 3g 45s treasury paying 60s becomes 1g 5s. A short treasury blocks with `Needs Xg Ys` and moves nothing.
- New game/start: 20g + 100s = 300s value. Migration helper: `Treasury.migrate_stock`.

## Assumptions
- Capture lowers buildings by at most 1 level, down to L1.
- A Storehouse at L2 or higher works as the Hideout, protecting 15% of stock from raids.

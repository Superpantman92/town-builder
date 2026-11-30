# Lumbria: Economy & Build-Slot Redesign (Phases E1 to E3)
Author: Game Designer agent, from Super PantMan's design (29 Nov 2026). Builds on the PR #121 scale (start 50 of each resource; the starting treasury is **20 gold + 100 silver = 300 silver value**). The currency is **10 silver = 1 gold**, stored as two balances: `stock["gold"]` = whole gold coins and `stock["silver"]` = 0..100 silver coins (section 11). All values are per minute at 1x and are tunable starting values. **Implement after Phase D (#122) lands.** Put all values in `data/economy.json`.

## 1. Town Hall & slots
- Fixed plots per town: 8 INSIDE the walls and 12 OUTSIDE in the outskirts, 20 in total. Outside plots accept only raw production (Woodcutter, Quarry, Iron Mine, Farm); every other building is inside-only (data: `zone` per building in data/economy.json). The Town Hall and the Wall don't use a plot.
- Buildable plots by Town Hall level: TH1 (early) 7, TH2 (mid) 11, TH3 (late) 15. With only 8 inside plots, a late-game town always has at least 7 buildings exposed outside.
- Outside plots give +25% output (fertile land) but can be raided. Inside plots are safe until the town is captured.
- No building can be a higher level than the Town Hall, so TH1 allows L1 buildings only.
- Demolishing is free, refunds 50% of the wood and stone, and frees the plot.
- TH2 costs 192W 144S 64I and takes 180s. TH3 costs 512W 416S 144I and takes 360s. Both are resource-only; no gold.
- Storage cap per resource: TH1 300, TH2 800, TH3 2000. A Storehouse adds +300 at L1, +700 at L2, +1500 at L3.
- The top bar shows plots used, e.g. "Plots 4/7".
- Nothing produces anything until its building exists, and the Town Hall itself produces nothing. The only flat income is taxes: 0 at TH1, 10 silver/min at TH2, 20 silver/min at TH3 (the balance pass undid the old +25%).
- The 8 inside and 12 outside plot positions are generated from the ring counts, so the visual rings and outskirts spread the extra plots evenly (no fixed 16-plot table).

## 2. Resource buildings (output at L1 / L2 / L3; outside plots add 25%)
PRODUCTION buildings, the main income:
- Woodcutter: wood 10/16/26
- Quarry: stone 10/16/26
- Iron Mine: iron 7/12/20
- Farm: grain 11/19/30

ECONOMIC buildings give a little of their resource plus gold:
- Sawmill (wood), Stonemason (stone), Foundry (iron), Mill (grain).
- Each gives 2/4/6 of its resource (Foundry iron 1/2/4) plus 10/20/40 silver per minute (the balance pass put the old +25% back to the documented 10/20/40).

Example: 2 Woodcutters plus 1 Sawmill at L1 give 22 wood and 10 silver.

Costs (wood/stone/iron) and build times:
- Woodcutter L1: 15/10
- Quarry L1: 20/5
- Farm L1: 15/10
- Iron Mine L1: 20/15
- Every production building: L2 90/60/15, L3 240/192/80. Times are 20s (L1), 67.5s (L2) and 153s (L3).
- Every economic building: L1 30/25/5, L2 120/90/30, L3 288/240/96. Times are 30s, 90s and 204s.
- L1 costs and times are unchanged by the balance pass so the opening still plays; L2 costs x1.5 / times x1.5 and L3 costs x1.6 / times x1.7.

## 3. Other buildings
All use a plot. L2 needs TH2 and L3 needs TH3. Costs are W/S/I; Phase E2 removed gold from every building cost. L1 is unchanged; L2 and L3 follow the balance-pass multipliers (section 14.2).
- **Barracks:** L1 10/30 unlocks Footman, Spearman and Slinger. L2 120/120/30 unlocks the Trained versions. L3 320/320/128 gives -25% train time and +1 army cap.
- **Archery Range:** L1 40/20 unlocks Bowman. L2 135/90/38 unlocks Crossbowman and Skilled Bowman. L3 320/240/128 unlocks Skilled Arbalest.
- **Siege Workshop** (needs TH2): L1 120/100/50 unlocks the Catapult. L2 (TH3) 375/300/150 unlocks the Siege Engine. Maximum level is 2.
- **Blacksmith:** weapons, armour and tools research tiers 1-3, one tier per Blacksmith level. L1 40/40/10, L2 150/150/60, L3 352/352/192.
- **Market:** L1 unlocks the trade board, Quick Swap and the Exchange; L2 adds price trends and larger limits, L3 adds Bulk Sell. L1 15/10 (10s), L2 120/75/15 (67.5s, TH2), L3 256/192/24 (153s, TH3).
- **Embassy** (needs TH2): alliance slots, 1 at L1 and 2 at L2. L1 80/80/20, L2 240/240/60.
- **Watchtower:** intel L1 to L3 (section 8). L1 40/60, L2 180/240/90, L3 400/480/224.
- **Storehouse:** L1 30/20, L2 105/75/15, L3 240/192/64. At L2 and above it also works as the Hideout, protecting 15% of stock from raids.
- **Wall** (no plot): L1 20/60, L2 60/300/60, L3 0/800/240.

## 4. Raids under the slot system
- Raiders loot from the town's stock, with the Hideout share protected.
- Every outside building they successfully raid is BURNED, with no toggle, at 8s per building. A tile counts as raided once the army spends `raid_burn_time_s` (8s) on it without being driven off; it burns even when the defender's stock is empty, and a burned building produces nothing until repaired.
- Repair costs 50% of the building's last upgrade cost in resources only (never gold). Its downtime is derived from the defender's Town Hall: total = the NEXT Town Hall level's build time (section 12 L), split 60% smoulder + 40% repair.
- A burned tile smoulders for 60% of that downtime, during which repair cannot start; the repair then takes the remaining 40%. With the current data a TH1 town is offline for **180s (108s + 72s)**, a TH2 or TH3 town for **360s (216s + 144s)**.
- Inside buildings are only lost when the town is captured, and a capture lowers every building by 1 level, down to a minimum of L1.

## 5. Game speed
The speeds are 1x, 2x and 4x (4x replaces 3x), on the 1, 2 and 3 keys.

## 6. Units
Currency costs are stated in the coin that fits the phase of the game (10 silver = 1 gold): **cheap early units cost silver**, while **trained, skilled and siege units cost whole gold**. The balance pass set the early silver prices and multiplied the trained/skilled/siege gold price by 1.25 (rounded to the next whole gold, half up); resource add-ons are unchanged. Combat stats stay as in GDD section 4. This table and its costs, upkeep, wages and train times live in `data/economy.json` under `"units"`; combat stats stay in `data/units.json`.

| Unit | Cost | Upkeep (per min) | Train | Requires |
|---|---|---|---|---|
| Footman | 70s + 3 iron | 0.6 grain | 4s | Barracks 1 |
| Spearman | 70s + 2 wood + 2 iron | 0.6 grain | 4s | Barracks 1 |
| Slinger | 30s + 3 stone | 0.6 grain | 4s | Barracks 1 |
| Bowman | 50s + 3 wood | 0.6 grain | 5s | Archery Range 1 |
| Trained Footman | 25g + 8 iron + 2 wood | 1.2 grain + 1s | 8s | Barracks 2 |
| Trained Spearman | 25g + 9 iron + 2 wood | 1.2 grain + 1s | 8s | Barracks 2 |
| Crossbowman | 30g + 10 iron + 5 wood | 1.2 grain + 1.5s | 9s | Archery Range 2 |
| Skilled Bowman | 28g + 8 wood + 4 iron | 1.2 grain + 1.5s | 9s | Archery Range 2 |
| Skilled Arbalest | 56g + 14 iron + 10 wood | 1.5 grain + 3s | 13s | Archery Range 3 |
| Catapult | 63g + 15 wood + 15 stone + 10 iron | 2 grain + 3s | 20s | Siege Workshop 1 |
| Siege Engine | 125g + 30 wood + 25 stone + 30 iron | 3 grain + 6s | 30s | Siege Workshop 2 |

The **Slinger** is the cheap early ranged unit: HP 70, damage 6-8, range 16 m, accuracy 50%, 1.5 s attack interval, speed 6, carry 2. It is `class: "ranged"` (an archer type for wall / outskirts fire) and reuses the Bowman model tinted for its owner.

Every training building has parallel slots by level: Barracks and Archery Range 5 / 10 / 15, Siege Workshop 5 / 10 (data in each building's `effects.train_slots`). Each unit runs its own timer; queued units beyond the slot cap wait and start as soon as a slot frees. Finished units join the army chosen in the Train panel (or Garrison) as described in `docs/REDESIGN_ARMIES_UI.md`.

Grain upkeep is charged per unit per minute for the **garrison and every army in the field**: units away from home stay on their home town's `away` books, so `Economy.upkeep(town)` and `Economy.tick` make them eat the home town's grain. A 20-unit cheap army costs 12 grain/min (20 x 0.6); a mixed army costs more. This is deliberate: grain producers can sell the surplus to army owners for gold on the trade board / at the Bank.

Shortfalls (intervals and the damage penalty are in `data/economy.json`):
- Grain at 0: one unit deserts every 10s, cheapest units first (unchanged).
- Silver at 0: units that draw wages fight at -30% damage and no new units train. After 60s unpaid, one of them deserts every 15s. Cheap units draw no wages, so they do not desert from an empty treasury.

## 7. Silver/gold sinks and income
Silver buys soldiers; buildings and repairs are paid in resources. The sinks that remain are:
- Buying trained, skilled and siege units (silver/gold is the majority of their purchase price).
- Silver wages for trained, skilled and siege units.
- Buying resources at the Bank (130% of the market mid, rounded up per unit).
- Selling surplus resources to the town-centre **Bank** (the Exchange's cheap sell side), which pays 45% of the market mid in silver/gold (section 13).
- There is **no buyer/taker fee** any more: taking a trade-board lot earns the taker a Market-level bonus too (section 12 J).

Income arrives from:
- Economic buildings: Sawmill / Stonemason / Foundry / Mill give 10/20/40 silver per minute by level (+25% on an outside plot, though economic buildings are inside).
- Town Hall taxes: 10 silver/min at TH2, 20 silver/min at TH3 (the balance pass undid the old +25%).
- Selling surplus resources on the trade board: the ask plus a **seller bonus** of 20/25/30% of the market value at Market L1/L2/L3 when your offer is taken. Taking a lot also earns the taker a 10/13/16% bonus. Both are capped per rolling 60s (40/80/150s, section 12 J).
- Selling resources at the Exchange for the market sell price (spread 5/3/1% by Market level), plus L3 Bulk Sell at the mid price.
- Raid loot (resources and stolen silver).
- The Bank's occasional discounted offer: 20 units of the global-surplus resource at 70% of market price, up to 10 units per town (section 12 J / 13). The Merchants' Guild no longer posts regular offers.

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
- 0:00: start with 50 of each resource, **20 gold + 100 silver (300s value)**, 4 footmen and TH1 (0/7 plots). Build a Woodcutter and a Quarry outside, leaving 15 wood and 35 stone.
- 0:20: wood and stone start flowing at 12.5 per minute each (outside plots).
- About 1:30: build a Farm, so grain starts flowing.
- About 3:00: build an Iron Mine, so all four resources are flowing.
- About 4:30: build the Barracks. Plots are now 5/7, so there is a little room, but the Town Hall still has to come next.
- By 5:00: train the first 3 to 4 cheap units. Four Footmen cost 280s (28g) + 12 iron, so the opening treasury covers them and leaves 20s; a Slinger is only 30s + 3 stone. The next choice is a Storehouse or an economic building.
- Around 11:00: add a second Woodcutter on the spare TH1 plot. It pays back in about 1.5 minutes and pulls TH2 into the target window.
- After TH2 (7 plots -> 11): add two Woodcutters, two Quarries outside and a Sawmill inside (economic buildings go inside now), filling all 11 plots, then save for TH3. Under the new x1.5 / x1.6 upgrade costs an L1 producer pays back in 1-2 minutes while an L2 upgrade takes about 12, so the test saves for TH3 instead of upgrading. The Sawmill plus TH2 taxes are the first sustained silver income; selling surplus grain to army owners on the trade board (seller + taker bonuses, section 12 J) supplements it.
- The AI grace period ends at 6:00.
- Target TH2 completion at **15 to 19 minutes**, TH3 completion at **33 to 40 minutes**, and a full match of about **50 minutes**. The headless pacing test starts TH2 at about 15:20 (done about 18:20) and TH3 at about 30:20 (done about 36:20) with that build order; the exact figures are printed by the test.
- The AI vs AI 45-minute simulation must still keep at least two rivals alive, with no mass gold-wage desertion and no farm-owning town starving its army.

## 10. Build phases
- **E1, slots and economy** (Claude Opus, extended thinking)
  - Scope: data-driven building definitions in `data/economy.json`, the 8+12 plots per town, Town Hall levels with plot caps and level caps, production and economic outputs, the outside bonus, costs, build and upgrade, demolish, storage, the 0-production start, taxes, raid burn and repair under the new rules, the 1x/2x/4x speeds, and the AI economy rewritten to use plots.
  - UI: clicking a plot opens a Build grid, with disabled reasons such as "Plots 7/7" or "Needs Town Hall 2".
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
The Exchange spread is **5% / 3% / 1%** at Market L1 / L2 / L3 around the shared market mid, now in silver. Buying is the Bank's single **130%** price (ceil per unit; the old Exchange buy path routes to `Game.bank_buy`), while a direct sell still pays the market sell price (floor to whole silver); there is no extra trade-board bonus on an Exchange sale. Base prices come only from the `market` block in `data/economy.json`; `data/ai.json` no longer carries `trade.exchange_base`. At Market L3 the Exchange also unlocks **Bulk Sell**: up to 50 of one resource at the mid price (no spread), once per 60s.

### Market tiers (L1 to L3)
A Market is cheap and purchased early: **L1 is 15 wood + 10 stone and takes 10s at Town Hall 1**, so it is affordable from the opening 50/50 stock with plenty left. It uses an inside plot and stays unique. **L1 unlocks essentially all trading**: posting and taking trade-board offers, the Exchange, Quick Swap, bonuses and price drift from your trades. **L2 adds the price-trend view and better caps; L3 adds Bulk Sell and the top caps/spread.**

| | Market L1 | Market L2 | Market L3 |
|---|---|---|---|
| Cost | 15 wood, 10 stone | 120 wood, 75 stone, 15 iron | 256 wood, 192 stone, 24 iron |
| Build time | 10s | 67.5s | 153s |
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
- The neutral **Lumbria Merchants' Guild** owner is not a town: it cannot be raided, needs no Market and **no longer posts regular offers**. The only neutral lot is the Bank's occasional discounted offer (section 12 J / 13), which needs Market L1 to take.

### AI
The AI uses the same treasury, prices, bonus rules, Exchange prices and unit costs. It must build a Market before it posts, takes, swaps or uses the Exchange, and the same Market-level caps apply to it. Every personality keeps a Market in its opening / build weights; the Market is built by about **2:30**, and AI surplus offers start from **~1:30** once it exists. Its reserve thresholds were scaled x10 (`gold_reserve_min` 120s, `gold_low` 150s, board `ai_gold_low` 150s). It only takes a lot when it can pay the want side, and it counts its own taker bonus against the rolling cap.

## 12. Raids & Market v3

This section supersedes the raid and trade numbers above where they differ. All tunables live in `data/economy.json` (raid, send-cost and market keys) or `data/ai.json` (AI board behaviour).

### A. Raids always punish
- Every outer tile a raider successfully spends **8s** on (`raid_burn_time_s`) is **burned**, with no toggle. A tile is successful once the 8s completes without the raider being driven off; it burns even when the defender's stock is empty, and burns even when the raider's carry is full or the field yields 0 loot.
- A burned building produces 0 until repaired (`Economy.plot_output` returns {}), and its level does not count for effects until repaired.
- `Army.burn_fields` is a deprecated save/UI field only. The sim never reads it and the Burn Fields button/checkbox is gone.
- Carry no longer ends a raid before its first tile. The army visits every target tile in order (burning each), taking only what fits. Silver/gold ignores carry.
- A raided tile is **not** instantly repairable: it smoulders for 60% of the town's raid downtime, then repairs for the remaining 40% (section 12 L).

### B. Repair time
Repair time comes from the same derived downtime as the smoulder (section 12 L), not from the burned building's build time. `Economy.raid_repair_s(town)` is **40%** of `raid_downtime_s(town)`; with the current TH data that is **36s at TH1** and **72s at TH2/TH3**. Repair cost stays 50% of the last upgrade cost, resources only, never silver.

### C. Per-tile gold payout
- Each successfully raided tile pays **40s base + 8% of the defender's current treasury**, all floored and then scaled by the defender's raid reward % (D): `floor((40 + floor(treasury x 0.08)) x reward/100)`. Data: `raid_tile_payout: {base_silver: 40, defender_share: 0.08}`.
- The 8% part is **taken from the defender** (never below 0; the same reward-scaled share). The 40s base is **created** and is still paid when the defender is broke; at reward 20% a broke tile pays `floor(40 x 0.2) = 8s`.
- The payout is carried by the raiding army as `Army.loot["gold"]` (silver value; ignores carry), and is banked into the home treasury **only on arrival home**. A destroyed army does not bank it (existing recovery rules apply to the dropped loot).
- There is **no per-visit or max-3-tiles gold cap**. Every tile has its own payout, so a longer raid always pays more.

### D. Raid reward %
- Per owner (player or AI faction), `reward` starts at 100%.
- Each raid suffered (one per raiding army arriving at one of that owner's towns, i.e. one per town visit) adds an event. In the rolling **300s** window: `reward = max(20, 100 - 20 x raids_suffered_in_last_300s)`. Old events age out automatically and the reward recovers. The arriving raid uses the reward evaluated just before its own event is recorded, so the first raid earns 100% and later visits in the window earn less; this keeps `raid_preview` honest.
- Resource and per-tile gold payouts are multiplied by `reward / 100`. A multi-town raid drops the reward once per town visited, not once per tile.
- `Game.raid_reward_pct(owner)` and `Game.raid_preview(from_town, target_town, units, tiles)` are public. The preview returns `{reward_pct, expected_loot (resources + gold), send_cost_silver}`. The enemy town info text shows the reward %, and the raid picker shows expected loot vs the silver cost.

### E. Send cost (silver then gold, non-refundable)
`data/economy.json` -> `army_send_cost`:
- RAID: **20s base + 2s per unit**.
- CAPTURE (attack / conquer): **15g base + 5s per unit** (the same 150s + 5s; data states `{"gold": 15}` / `{"silver": 5}`).
- Paid through `Treasury` from the sending town at launch (silver first, then gold), never refunded (recall, defeat or disband included). If short, send/order is blocked with `Needs Xg Ys` (`Currency.format`).
- Reinforcements walking to an army already on a raid pay nothing. DEFEND, HALT, RETURN and INTERCEPT orders are free.

### F. Multi-target and continuous raids
- A raid order may name **1 to 5** tiles, each `{town_id, plot}`. Plots must be outer plots of rival towns; targets may span several towns and are visited first, in order. The send cost is paid once at launch.
- After the named list for a town, the army keeps raiding **every remaining unburned outer tile of that town**, one after another, still burning each. When that town has no tiles left it walks to the next named town and does the same; then it goes home. There is no effective `raid_max_fields` cap (the data key is set to 99).
- The raid reward drops once per town visited. The army still burns every tile even when carry is full, then returns with what it could carry.
- `Game.send_raid(from_town, targets, units)` / `Game.issue_raid(army_id, targets)` are the explicit multi-target API. The old single-target `send_army` / `issue_order(RAID, town)` also raids every available tile.
- **Recall:** selecting/clicking one of your raiding armies calls `Game.recall_army(id)`: it stops, leaves the outskirts and heads home with its loot; arrival banks it. The `Recall` command button does the same. A returning army just keeps returning.
- Minimal UI: the raid picker has a `+ Add tile` toggle that appends the target town's next outer plot to the list (max 5) and shows the list with total send cost and expected loot. The map's target mode still sends the first click's town; the list is edited in the picker. A small label over each army shows captured gold (`+12g 5s`).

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
- Each personality builds a Market by about **2:30** (the opening is Woodcutter, Quarry, Market, Farm, Barracks), sells surplus to the Bank (same prices and caps as the player) and posts/takes offers. AI towns put their first surplus offer up from **~1:30** once a Market exists, then use the normal board chance.
- The AI uses the same Bank offer: at most one active, 70% price, 240s cooldown and **10 units per town** per offer. With no Market it cannot take one.

### J. Market v2
- **L1:** 15 wood + 10 stone, 10s, Town Hall 1. L2 120/75/15 (67.5s, TH2) and L3 256/192/24 (153s, TH3).
- **No taker fee.** Seller bonus by seller's Market level: **20% / 25% / 30%**. Taker bonus by taker's Market level: **10% / 13% / 16%**. Both round half-up and are based on the same market value as before (commodity side if one side is silver/gold, else the give side).
- **Bonus cap per town per rolling 60s:** L1 **40s**, L2 **80s**, L3 **150s**. Bonus past the cap is 0 and shown as `bonus capped`.
- **Board scaling:** max offer **30 / 80 / 200**, open offers per owner **3 / 5 / 7**, lot size **1 / 2 / 3**, offer lifetime **90s / 120s / 150s**, Exchange spread **5% / 3% / 1%**, Exchange volume **40 / 100 / 250** per minute. Board cap **14**.
- **L2 price trends:** `Market.trend(resource)` returns the % change over the last 120s; the top bar shows a small arrow + % beside each price when the player has Market L2.
- **L3 Bulk Sell:** sell up to **50** of one resource at the market **mid** price (no spread), once per 60s per town.
- **No normal guild / Bank offers:** the Lumbria Merchants' Guild **never posts regular offers** any more; neither does the Bank. The only neutral lot is the Bank's single discounted offer below.
- **Bank discounted offer:** the Bank occasionally posts **one** resource-for-silver lot: **20 units** of the global-surplus resource (the produced resource with the most total stock across towns relative to its base price, i.e. the lowest current market price ratio) at **70% of the market mid**, sold in **5-unit** lots. Rules: at most **1 active**; lifetime **90s**; cooldown **240s** game time between posts; first at **2:00**; **10 units per player/town** per offer; needs Market L1 to take; no trade bonus on top (the discount is the deal). Data: `market.bank_offer`.
- **Data:** `market.trader` (limits), `market.trade_rewards` (bonuses/caps/window), `market.exchange_spread_by_level`, `market.trend_window_s`, `market.bulk_sell`, `market.bank`, `market.bank_offer`; AI board chance/cap in `data/ai.json` -> `trade.board`.
- **Tune:** an active Market L1 trader earns roughly **20-40s/min** from bonuses (inside the 40s rolling cap), and the section 9 pacing windows (TH2 15-19 min, TH3 33-40 min) still hold.

### K. Sim signals (banners)
`Game` (the `GameState` autoload) emits these for UI banners, for the player and the AI alike:
- `raid_incoming(target_town_id, army_id)` and `capture_incoming(target_town_id, army_id)`: emitted **once** when a hostile army is sent marching on that town (any town).
- `raid_launched(army_id, targets)` and `capture_launched(army_id, target_town_id)`: emitted when the army is actually sent; `targets` is the explicit `{town_id, plot}` list (it may be empty for the legacy single-target API, which then raids every available tile).
- `tile_raided(town_id, plot, gold_silver)`: emitted after each successfully raided tile; `gold_silver` is that tile's whole payout (created base + stolen defender share).

### L. Raid downtime (smoulder + repair)
Data: `raid_downtime: {match: "town_hall_next_level", mult: 1.0, smoulder_share: 0.6}` in `data/economy.json`. `Economy.raid_downtime_s(town)` is the single sim helper; `Town.repair_time`, `Town.burn_plot` and the AI all use it.
- **Total downtime** = `mult` x the build time (`levels[n].time`) of the defender town's **NEXT** Town Hall level (current + 1). At the max Town Hall level it uses the max level's time. It is game time at 1x and is multiplied by the normal game-speed rules like every other timer.
- **Split:** smoulder = `smoulder_share` x total (no repair may start); repair = the remaining (1 - `smoulder_share`) x total, and the repair job's duration is exactly that. Re-burn resets the smoulder timer using the current value. Repair cost is unchanged (50% of the last upgrade cost, resources only).
- **Current values:** TH1 -> **180s total** (108s smoulder + 72s repair, from TH2's 180s build time); TH2 -> **360s total** (216s + 144s, from TH3's 360s); TH3 (max) -> **360s total** (216s + 144s, the max level's 360s).
- `Town.repair_block_reason` returns `Still smouldering (m:ss)` and `Town.repair_plot` refuses during the smoulder; the AI obeys the same rule. `Town.tile_downtime_left(plot)` returns smoulder left + repair left for the UI.
- If the Town Hall data changes, downtime follows it (there is no separate smoulder or repair constant).

## 13. Bank & coins

The Bank is the owner's 21:40 addition, extended at 23:03 to **sell every produced resource as well as buy it**. It is **unlocked by Market L1**, lives in the **town centre** (a selectable action/button on the town overview, no new plot and no new building id), and uses the per-town rolling Exchange volume cap (`40 / 100 / 250` units per 60s) for both directions. It is always available with Market L1; only the volume cap can pause it.

Prices per unit at the current mid (they rise and fall with the shared market):

| Resource | Base mid | We buy at (45%, floored) | We sell at (130%, rounded up) |
|---|---|---|---|
| Wood | 10s | 4s | 13s |
| Stone | 10s | 4s | 13s |
| Iron | 20s | 9s | 26s |
| Grain | 10s | 4s | 13s |

The poor 45% buy-from-you rate is deliberate: the Bank is the quick, always-open liquidation backstop; the trade board pays more. The **130% sell-to-you markup** (`market.bank.buy_markup: 1.30`) is the one buy price in the game: the old Exchange buy path now routes to `Game.bank_buy`, so there is no cheaper 5%-spread buy. Buying pays through `Treasury.pay` (silver first, then whole gold coins are broken).

Bank rules:
- No Market -> block reason `Build a Market`; the Bank panel and button are disabled. Buying also needs room in the store: a full store is blocked with `Storage full for <resource>`, and a request larger than the room fills only the room and charges for that amount. Buy and sell units share the rolling Exchange volume cap; a trade over the remaining allowance is blocked with `Exchange volume used (N/min)`.
- The Bank price board is **one row per resource**: icon/name | **We buy at** (`Game.bank_sell_price(res)`, 45%) | **We sell at** (`Game.bank_buy_price(res)`, 130%) | your stock | **Sell 1 / 5 / 10 / All / Max** | **Buy 1 / 5 / 10**. Both prices use `Currency.format` (e.g. `1g 3s`). The panel refreshes live.
- `Game.bank_buy(town_id, res, amount)` buys at the marked-up price and returns a bool; `Game.bank_buy_price(res)` / `Game.bank_sell_price(res)` expose the two standing prices. `Game.bank_buy_block_reason` gives the UI reason. Proceeds and costs go through `Treasury`, so the 0..100 silver balance converts above 100 and payments spend silver first.
- `Game.bank_sell(town_id, res, amount)` stays the per-resource sell-to-Bank API; proceeds are credited through `Treasury.add`.
- **Sell surplus** (`Game.bank_sell_surplus(town_id)`) sells everything above a reserve of `max(50, 25% of that resource's storage cap)` per resource, stopping when the volume window is used up. **Sell surplus grain** (`Game.bank_sell_surplus_grain_units(town_id)`) is the one-click grain version: its reserve additionally keeps **at least 2 minutes of the town's current grain upkeep** (`market.bank.grain_reserve_upkeep_minutes: 2.0`), so a sale never starves the army. `Game.bank_surplus_amount(town_id, res)` exposes the reserve maths.
- The Bank panel has a prominent **Sell surplus grain** button beside the all-resource **Sell surplus** button. A second one-click **Sell grain** button sits on the top bar next to the grain chip, so the common sale needs no modal.
- The AI uses `Game.ai_bank_sell` on the same 45% price and volume cap: above its 40-unit resource reserve it sells the surplus to the Bank before posting on the trade board. It may also use `Game.ai_bank_buy` when it is short of a resource and rich in coin (`ai_bank_buy_reserve` 150s, at most 20 units at a time), obeying the same 130% price, storage and volume caps. It obeys the Bank offer caps below.
- The Bank does **not** post normal offers. It posts one occasional discounted offer instead (section 12 J): 20 units of the global-surplus resource in 5-unit lots at 70% of market, first at 2:00, 90s lifetime, 240s cooldown, max one active, 10 units per town.
- The trade board's `gold` side remains **silver value** (a 1-gold ask on the board is 1s), so board prices and old tests keep their meaning; the Bank is the way to turn resources into actual gold coins.

Coin rules (section 11):
- `stock["gold"]` = whole gold coins, `stock["silver"]` = 0..100 silver.
- On add: `while silver > 100: silver -= 10; gold += 1` (large deposits convert in one step with the same result). From 0g 95s, `+20s -> 2g 95s`; from 1g 95s, `+20s -> 3g 95s`; from empty, `+1000s -> 90g 100s`.
- Exactly 100s stays 100s; the next silver converts 10s.
- Pay: use silver first, then break as many 1g coins as needed; the change stays in silver. A 3g 45s treasury paying 60s becomes 1g 5s. A short treasury blocks with `Needs Xg Ys` and moves nothing.
- New game/start: 20g + 100s = 300s value. Migration helper: `Treasury.migrate_stock`.

## 14. Balance pass (owner playtest follow-up #6)
Date: after the raids / Bank / raid-downtime work on `deepseek/raids-market`. All values live in `data/economy.json` (units, buildings, plots, outputs), with combat stats in `data/units.json` and AI tuning in `data/ai.json`; this section is the summary of that pass.

### 14.1 Army grain upkeep (grain glut fix)
`Economy.upkeep(town)` already sums both `town.units` (garrison) and `town.away` (field armies), and `Economy.tick` charges it from the home town's grain. The balance pass only changed the per-unit numbers, so armies away from home now eat meaningfully and grain can no longer pile up for free.

| Tier | Units | Grain/min each |
|---|---|---|
| Cheap | Footman, Spearman, Slinger, Bowman | 0.6 |
| Trained / skilled | Trained Footman, Trained Spearman, Crossbowman, Skilled Bowman | 1.2 |
| Skilled Arbalest | Skilled Arbalest | 1.5 |
| Siege | Catapult / Siege Engine | 2.0 / 3.0 |

A 20-unit cheap army eats **12 grain/min**; 20 trained units eat 24; a 20-unit mixed siege army eats much more. Grain at 0 still deserts one unit every 10s, cheapest first. Grain producers can now sell that surplus to army owners for gold (trade board / Bank), and AI towns keep a **2-minute grain reserve** before posting a grain offer.

### 14.2 Upgrades are slower and dearer
| Target | Cost | Time |
|---|---|---|
| TH2 | 192W 144S 64I (x1.6) | 180s (x2, was 90s) |
| TH3 | 512W 416S 144I (x1.6) | 360s (x2, was 180s) |
| Building L2 | x1.5 of the old L2 cost (rounded to whole resources) | x1.5 of the old L2 time |
| Building L3 | x1.6 of the old L3 cost (rounded) | x1.7 of the old L3 time |
| L1 | unchanged | unchanged |

Raid downtime stays **derived** from the next Town Hall build time (`raid_downtime.match = town_hall_next_level`, `mult = 1.0`, 60% smoulder / 40% repair): TH1 -> **180s** (108 + 72), TH2/TH3 -> **360s** (216 + 144). Do not hardcode those totals; edit the Town Hall time and the derivation follows.

### 14.3 More plots
- 8 INSIDE + 12 OUTSIDE = **20 plots per town** (`data/economy.json` `plots`).
- Town Hall `plot_cap` is **7 / 11 / 15** at TH1 / TH2 / TH3.
- The town visual and `Outskirts.field_position` spread plots by ring count, so the extra inside and outside plots are placed evenly on their existing rings; no code assumes a 16-plot town any more (tests assert 20 and the zoning of every extra plot).

### 14.4 Slinger
New early ranged unit: **30s + 3 stone**, **4s** train, **Barracks L1**, **0.6 grain/min**. Stats are 70% of the Bowman's attack (6-8 vs 8-12), 80% of its range (16 m vs 20 m), same 70 HP; `class: "ranged"` so it counts for wall / outskirts archer fire. It appears in the Train panel, uses the Bowman model (owner-tinted), is in `Defs.unit_order`, and the AI trains it as cheap early ranged.

### 14.5 Unit costs and income
| Unit | Old | New |
|---|---|---|
| Footman | 60s + 2 iron | **70s + 3 iron** |
| Spearman | 60s + 2 iron | **70s + 2 wood + 2 iron** |
| Bowman | 60s + 2 wood | **50s + 3 wood** |
| Slinger | - | **30s + 3 stone** |
| Trained Footman | 20g | **25g** (+2 wood +8 iron unchanged) |
| Trained Spearman | 20g | **25g** (+2 wood +9 iron) |
| Crossbowman | 24g | **30g** (+5 wood +10 iron) |
| Skilled Bowman | 22g | **28g** (+8 wood +4 iron) |
| Skilled Arbalest | 45g | **56g** (+10 wood +14 iron) |
| Catapult | 50g | **63g** (+15 wood +15 stone +10 iron) |
| Siege Engine | 100g | **125g** (+30 wood +25 stone +30 iron) |

Trained / skilled / siege gold prices are the old value x1.25, rounded half-up to whole gold; resource add-ons are unchanged. Income is back to **10/20/40 silver** for the four economic buildings and **10/20** taxes at TH2/TH3. The Bank sell side stays at **45%**, trade bonus caps stay **40/80/150s**, and the raid tile payout stays **40s base + 8%** of the defender's treasury, so raiding remains the big gold source.

### 14.6 AI
- Grain training thresholds now scale with the 0.6 base upkeep (`grain_train_threshold` 0.6, `batch_grain_divisor` 0.6), so the AI does not train units its farms cannot feed.
- `fix_deficit` still prioritises grain when its net rate is low and builds / upgrades Farms; `ai_bank_buy` may buy up to **20** grain at a time when it is short and coin-rich.
- Grain-rich AI towns now post **grain-for-gold** offers on the trade board even when every store is full, but never below a **2-minute grain reserve** (`ai.json economy.grain_sell_reserve_minutes`).
- The AI train weights include the Slinger as cheap early ranged.

### 14.7 Pacing and tests
The windows are **TH2 15-19 min**, **TH3 33-40 min**, match about **50 min**; the 45-minute AI-vs-AI solvency test still runs without a mass desertion. `tests/test_balance_pass.gd` covers the Slinger, garrison and field-army grain upkeep, the 20-unit 12+/min threshold, TH2/TH3 and L2/L3 values, plot caps and zoning, the unit cost table, income values and the downtime derivation.

### 14.8 Not implemented: population upkeep
Population is owned by another PR (currently 0.5 grain/min per citizen, +2% production per citizen). This pass deliberately does not add or edit a `population` block. To make a big population eat a LOT of grain relative to the new army upkeep, the proposal is **2.0 grain/min per citizen**: four times the current rate and 3.3x a cheap soldier's 0.6. A 100-citizen town would eat **200 grain/min**, over 16x a 20-unit army's 12, so a Farm L1 outside (13.75 grain/min) feeds only about 7 citizens; 20 citizens already eat 40 grain/min, more than three 20-unit armies. If that is too harsh, **1.5 grain/min per citizen** still makes 100 citizens eat 150 grain/min (12.5x the 20-unit army) and is 2.5x a cheap soldier.

## Assumptions
- Capture lowers buildings by at most 1 level, down to L1.
- A Storehouse at L2 or higher works as the Hideout, protecting 15% of stock from raids.

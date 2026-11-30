# Lumbria: Economy & Build-Slot Redesign (Phases E1 to E3)
Author: Game Designer agent, from Super PantMan's design (29 Nov 2026). Builds on the PR #121 scale (start 50 of each resource; the starting treasury is **30 whole gold**). Gold is the **only currency**, stored as whole gold in `stock["gold"]` (sections 11, 13 and 15). Per-minute rates and per-unit market prices may be fractional gold internally, but every instant payment or credit is whole gold. All values are per minute at 1x and are tunable starting values. **Implement after Phase D (#122) lands.** Put all values in `data/economy.json`.

## 1. Town Hall & slots
- Fixed plots per town: 8 INSIDE the walls and 12 OUTSIDE in the outskirts, 20 in total. Outside plots accept only raw production (Woodcutter, Quarry, Iron Mine, Farm); every other building is inside-only (data: `zone` per building in data/economy.json). The Town Hall and the Wall don't use a plot.
- Buildable plots by Town Hall level: TH1 (early) 7, TH2 (mid) 11, TH3 (late) 15. With only 8 inside plots, a late-game town always has at least 7 buildings exposed outside.
- Outside plots give +25% output (fertile land) but can be raided. Inside plots are safe until the town is captured.
- No building can be a higher level than the Town Hall, so TH1 allows L1 buildings only.
- Demolishing is free, refunds 50% of the wood and stone, and frees the plot.
- TH2 costs **384W 288S 128I + 30g** and takes 180s. TH3 costs **1024W 832S 288I + 80g** and takes 360s.
- Storage cap per resource: **TH1 500, TH2 1200, TH3 2000** (raised so the new TH2/TH3 resource costs fit). A Storehouse adds +300 at L1, +700 at L2, +1500 at L3.
- The top bar shows plots used, e.g. "Plots 4/7".
- Nothing produces anything until its building exists, and the Town Hall itself produces nothing. The only flat income is taxes: 0 at TH1, **1g/min at TH2, 2g/min at TH3**.
- The 8 inside and 12 outside plot positions are generated from the ring counts, so the visual rings and outskirts spread the extra plots evenly (no fixed 16-plot table).

## 2. Resource buildings (output at L1 / L2 / L3; outside plots add 25%)
PRODUCTION buildings, the main income:
- Woodcutter: wood 10/16/26
- Quarry: stone 10/16/26
- Iron Mine: iron 7/12/20
- Farm: grain 11/19/30

ECONOMIC buildings give a little of their resource plus gold:
- Sawmill (wood), Stonemason (stone), Foundry (iron), Mill (grain).
- Each gives 2/4/6 of its resource (Foundry iron 1/2/4) plus **1/2/4 gold per minute**.

Example: 2 Woodcutters plus 1 Sawmill at L1 give 22 wood and 1 gold.

Costs (wood/stone/iron) and build times:
- Woodcutter L1: 15/10
- Quarry L1: 20/5
- Farm L1: 15/10
- Iron Mine L1: 20/15
- Every production building: L2 **135/90/23 + 5g**, L3 **384/307/128 + 15g**. Times are 20s (L1), 67.5s (L2) and 153s (L3).
- Every economic building: L1 30/25/5, L2 **180/135/45 + 5g**, L3 **461/384/154 + 15g**. Times are 30s, 90s and 204s.
- L1 costs and times are unchanged by balance pass 2 so the opening still plays; L2 costs x1.5 again and L3 costs x1.6 again, each plus gold. Times are unchanged from the previous pass.

## 3. Other buildings
All use a plot except the Wall. L2 needs TH2 and L3 needs TH3 (the Wall has its own gates in section 15). Costs are W/S/I, plus **5g at L2 and 15g at L3**; the Wall costs stone + gold. L1 is unchanged; L2 and L3 resources are the previous pass x1.5 / x1.6 again (section 14.2).
- **Military** (issue #158: replaces the Barracks and the Archery Range; GDD §24): L1 10/30 unlocks Footman, Spearman, Slinger and Bowman. L2 180/180/45 +5g unlocks Trained Footman, Trained Spearman, Skilled Bowman and the Military Intelligence research. L3 512/512/205 +15g unlocks Crossbowman, -25% train time and +1 army cap. L4 900/900/400 +30g (TH3) unlocks Skilled Arbalest and +1 army cap.
- **Siege Workshop** (needs TH2): L1 120/100/50 unlocks the Catapult. L2 (TH3) 563/450/225 +5g unlocks the Siege Engine. Maximum level is 2.
- **Blacksmith:** weapons, armour and tools research tiers 1-3, one tier per Blacksmith level. L1 40/40/10, L2 225/225/90 +5g, L3 563/563/307 +15g.
- **Market:** L1 unlocks the trade board, Quick Swap and the Exchange; L2 adds price trends and larger limits, L3 adds Bulk Sell. L1 15/10 (10s), L2 180/113/23 +5g (67.5s, TH2), L3 410/307/38 +15g (153s, TH3).
- **Embassy** (needs TH2) grants 1 alliance slot at L1 and 2 at L2. L1 costs 35/35/10 and L2 costs 360/360/90 +5g.
- **Watchtower:** intel L1 to L3 (section 8). L1 40/60, L2 270/360/135 +5g, L3 640/768/358 +15g.
- **Storehouse:** L1 30/20, L2 158/113/23 +5g, L3 384/307/102 +15g. At L2 and above it also works as the Hideout, protecting 15% of stock from raids.
- **Wall** (no plot): five levels, bought from the town centre. L1 60 stone +2g (30s), L2 200 stone +10g (60s), L3 500 stone +25g (120s, TH2), L4 900 stone +50g (180s, TH3), L5 1500 stone +80g (240s, TH3). Defender bonus +15/30/50/75/100%; each level also gives +15% outskirts archer damage.

## 4. Raids under the slot system
- Raiders loot from the town's stock, with the Hideout share protected.
- Every outside building they successfully raid is BURNED, with no toggle, at 8s per building. A tile counts as raided once the army spends `raid_burn_time_s` (8s) on it without being driven off; it burns even when the defender's stock is empty, and a burned building produces nothing until repaired.
- Repair costs 50% of the building's last upgrade cost in resources only (never gold). Its downtime is derived from the defender's Town Hall: total = the NEXT Town Hall level's build time (section 12 L), split 60% smoulder + 40% repair.
- A burned tile smoulders for 60% of that downtime, during which repair cannot start; the repair then takes the remaining 40%. With the current data a TH1 town is offline for **180s (108s + 72s)**, a TH2 or TH3 town for **360s (216s + 144s)**.
- Inside buildings are only lost when the town is captured, and a capture lowers every building by 1 level, down to a minimum of L1.

## 5. Game speed
The speeds are 1x, 2x and 4x (4x replaces 3x), on the 1, 2 and 3 keys.

## 6. Units
Gold is the only currency. Every unit cost is stated in **whole gold** plus resources; the old silver prices are divided by 10 and rounded half up to whole gold. Trained, skilled and siege units keep their previous whole-gold prices. Combat stats stay as in GDD section 4. This table and its costs, upkeep, wages and train times live in `data/economy.json` under `"units"`; combat stats stay in `data/units.json`.

| Unit | Cost | Upkeep (per min) | Train | Requires |
|---|---|---|---|---|
| Footman | **7g** + 3 iron | 0.6 grain | 4s | Military 1 |
| Spearman | **7g** + 2 wood + 2 iron | 0.6 grain | 4s | Military 1 |
| Slinger | **3g** + 3 stone | 0.6 grain | 4s | Military 1 |
| Bowman | **5g** + 3 wood | 0.6 grain | 5s | Military 1 |
| Trained Footman | 25g + 8 iron + 2 wood | 1.2 grain + 1g | 8s | Military 2 |
| Trained Spearman | 25g + 9 iron + 2 wood | 1.2 grain + 1g | 8s | Military 2 |
| Crossbowman | 30g + 10 iron + 5 wood | 1.2 grain + 1.5g | 9s | Military 3 |
| Skilled Bowman | 28g + 8 wood + 4 iron | 1.2 grain + 1.5g | 9s | Military 2 |
| Skilled Arbalest | 56g + 14 iron + 10 wood | 1.5 grain + 3g | 13s | Military 4 |
| Catapult | 63g + 15 wood + 15 stone + 10 iron | 2 grain + 3g | 20s | Siege Workshop 1 |
| Siege Engine | 125g + 30 wood + 25 stone + 30 iron | 3 grain + 6g | 30s | Siege Workshop 2 |

The **Slinger** is the cheap early ranged unit: HP 70, damage 6-8, range 16 m, accuracy 50%, 1.5 s attack interval, speed 6, carry 2. It is `class: "ranged"` (an archer type for wall / outskirts fire) and reuses the Bowman model tinted for its owner.

Every training building has parallel slots by level: Military 8 / 14 / 20 / 26 (one shared queue for every ground unit), Siege Workshop 5 / 10 (data in each building's `effects.train_slots`). Each unit runs its own timer; queued units beyond the slot cap wait and start as soon as a slot frees. Finished units join the army chosen in the Train panel (or Garrison) as described in `docs/REDESIGN_ARMIES_UI.md`.

Grain upkeep is charged per unit per minute for the **garrison and every army in the field**: units away from home stay on their home town's `away` books, so `Economy.upkeep(town)` and `Economy.tick` make them eat the home town's grain. A 20-unit cheap army costs 12 grain/min (20 x 0.6); a mixed army costs more. This is deliberate: grain producers can sell the surplus to army owners for gold on the trade board / at the Bank.

Shortfalls (intervals and the damage penalty are in `data/economy.json`):
- Grain at 0: one unit deserts every 10s, cheapest units first (unchanged).
- Gold at 0: units that draw wages fight at -30% damage and no new units train. After 60s unpaid, one of them deserts every 15s. Cheap units draw no wages, so they do not desert from an empty treasury.

## 7. Gold sinks, income and trade-board shape
Gold buys soldiers, buildings and the occasional Bank purchase; repairs still cost resources only. The sinks are:
- Cheap, trained, skilled and siege unit purchase prices (gold is the majority of the price).
- Gold wages for trained, skilled and siege units.
- Building upgrades: **5g at L2 and 15g at L3**, the Town Hall (30g/80g) and the Wall (2/10/25/50/80g).
- Buying resources at the Bank (130% of the market mid, whole total rounded up).
- Selling surplus resources to the town-centre **Bank** (the Exchange's cheap sell side), which pays 45% of the market mid, whole total floored (section 13).
- There is **no buyer/taker fee**: taking a trade-board lot earns the taker a Market-level bonus too (section 15).

Income arrives from:
- Economic buildings: Sawmill / Stonemason / Foundry / Mill give **1/2/4 gold per minute** by level (+25% on an outside plot, though economic buildings are inside).
- Town Hall taxes: **1g/min at TH2, 2g/min at TH3**.
- Selling surplus resources on the trade board: the ask plus a **seller bonus** of 20/25/30% of the market value at Market L1/L2/L3 when your offer is taken. Taking a lot also earns the taker a 10/13/16% bonus. Both are capped per rolling 60s at **4/8/15g** (section 15).
- Selling resources at the Exchange for the market sell price (spread 5/3/1% by Market level), plus L3 Bulk Sell at the mid price.
- Raid loot (resources and stolen gold).
- The Bank's occasional discounted offer: 20 units of the global-surplus resource at 70% of market price, up to 10 units per town (section 12 J / 13). The Merchants' Guild no longer posts regular offers.

Trade-board shape (data in `data/ai.json` -> `trade.board` and `data/economy.json` -> `market.trader`): **player and AI offers never expire**; the rare Bank discount offer keeps its 90s lifetime and the AI withdraws its own offers after 5 minutes. A better offer for the same give/accepts pair replaces worse offers; their escrow is refunded and the owner gets "Your trade was outbid". The board is capped at **30** live offers and each owner may keep **3/4/5** (2 base + 1 per Market level). A refund that does not fit in the store is parked on the town and credited as room appears, so goods are never clamped away. Multi-accept offers, Take All and the Bank matchmaker are in section 15.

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
- 0:00: start with 50 of each resource, **30 whole gold**, 4 footmen and TH1 (0/7 plots). Build a Woodcutter and a Quarry outside, leaving 15 wood and 35 stone.
- 0:20: wood and stone start flowing at 12.5 per minute each (outside plots).
- About 1:30: build a Farm, so grain starts flowing.
- About 3:00: build an Iron Mine, so all four resources are flowing.
- About 4:30: a second Woodcutter and Quarry, then the Market, fill TH1's seven plots. The old Barracks-first opening can still train four Footmen (28g) but then cannot afford TH2, so the pacing order saves the 30g for the Town Hall and banks surplus grain later.
- **TH2**: **384W 288S 128I + 30g**, 180s. The headless order starts TH2 at about **14:00** and completes it at about **17:00**; the target window is **17-22 minutes** for a less rushed order.
- After TH2 (7 plots -> 11): add the Market, one Woodcutter and two Quarries (or the equivalent mix), upgrade the Iron Mine to L2, and sell surplus grain to the Bank at 45% to fund TH3's 80g. Grain sales do not consume the TH3 wood/stone stock.
- **TH3**: **1024W 832S 288I + 80g**, 360s. The headless order starts it at about **39:30** and completes it at about **45:30**; the target is about **35-45 minutes**, and the test asserts **38-46 minutes** for the actual order.
- A full match is about **50-55 minutes**. The AI grace period ends at 6:00.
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

## 11. Gold currency
> **Superseded by section 16 (Market v3):** the single nudged global price, the 20/25/30% and 10/13/16% trade bonuses, the Exchange spread/volume and the L2 trend / L3 Bulk Sell below describe the old system. Gold-only treasury rules, whole-gold rounding and the one-balance design still stand.

The treasury is **one balance**: `stock["gold"]` holds whole gold and is unbounded. There is **no silver**, no 100-silver cap, no 10s -> 1g conversion and no second coin. Every add/charge goes through `Treasury.add` / `Treasury.pay`, so the rule is never bypassed. `Game.gold_of(town_id)` and `Town.gold()` expose the balance. A new game starts at **30g**.

Display uses `Currency.format` (`0g`, `5g`, `30g`, `-25g`). A fractional market price uses `Currency.format_price` (e.g. `0.45g`, `1g`, `2g`). `Currency.format_rate(1.0)` is `+1g`.

Income and wages are float rates per minute, but the treasury only holds whole gold. `Economy.tick` accrues a fractional remainder on the town (`Town.gold_remainder`) and credits/charges whole gold as it crosses 1g; each credit is a `Treasury.add`. Instant costs and buys are whole-gold totals rounded up (`Treasury.cost_gold`, `Bank.buy_cost`), instant income and sells are whole-gold totals rounded down (`Bank.sell_gain`, Exchange sell, Bulk Sell), and trade bonuses round half up (`Currency.round_half_up`). Costs are expressed as `{"gold": N}` plus resource keys; there is no `"silver"` key. A short treasury blocks with `Needs Ng`. The top bar shows one **Gold** balance and the net rate, e.g. `Gold 30` with `+1g`.

### Market prices
One shared `Market` object (`Game.market`) holds a price in **gold per produced resource**. Base prices live in `data/economy.json` -> `market.base_prices`:

| Resource | Base | Clamp band (0.7x to 1.5x) |
|---|---|---|
| Wood | 1.0g | 0.7g to 1.5g |
| Stone | 1.0g | 0.7g to 1.5g |
| Iron | 2.0g | 1.4g to 3.0g |
| Grain | 1.0g | 0.7g to 1.5g |

The top bar shows the price under each resource; trade-board tiles, bonuses and the Exchange all read the same price. Taking a board lot whose give side is a resource nudges that price up (you are buying); when your own offer is taken the give side is being sold, so its price drifts down. When the give side is gold, the want-side resource moves the opposite way. Exchange buys lift the price and Exchange sells lower it. AI-to-AI board lots are a reallocation between rivals and do not move the shared price. Each nudge is `0.2% x base per unit`, capped at `4% x base` per trade. A slow mean reversion (`10%` of the gap per minute) pulls prices back toward base, and every price is clamped to the band.

### Trade-board bonuses
- **Seller bonus:** when your offer is taken you earn a share of the market value of the goods you sold (the give side): **20% / 25% / 30%** at Market L1 / L2 / L3, rounded half-up to whole gold.
- **Taker bonus:** taking someone else's lot earns you **10% / 13% / 16%** of the market value of the goods you receive, by your Market level, rounded half-up. There is no fee.
- **Rolling cap:** each town's trade bonuses are capped per rolling 60s at **4g / 8g / 15g** by Market level. Bonus beyond the cap is 0 and the UI shows "bonus capped". The cap applies to seller and taker bonuses together, including both sides of a Bank match.
- If give or an accept is `gold`, gold counts at 1g per unit; a gold-for-gold lot has no bonus. Resource-for-resource values the goods on each side.

### Exchange
The Exchange spread is **5% / 3% / 1%** at Market L1 / L2 / L3 around the shared market mid. Buying is the Bank's single **130%** price (whole total rounded up; the old Exchange buy path routes to `Game.bank_buy`), while a direct sell pays the market sell price (whole total floored); there is no extra trade-board bonus on an Exchange sale. At Market L3 the Exchange also unlocks **Bulk Sell**: up to 50 of one resource at the mid price (no spread), once per 60s.

### Market tiers (L1 to L3)
A Market is cheap and purchased early: **L1 is 15 wood + 10 stone and takes 10s at Town Hall 1**. It uses an inside plot and stays unique. **L1 unlocks essentially all trading**; **L2 adds the price-trend view and better caps; L3 adds Bulk Sell and the top caps/spread.**

| | Market L1 | Market L2 | Market L3 |
|---|---|---|---|
| Cost | 15 wood, 10 stone | 180 wood, 113 stone, 23 iron + 5g | 410 wood, 307 stone, 38 iron + 15g |
| Build time | 10s | 67.5s | 153s |
| Town Hall needed | 1 | 2 | 3 |
| Max offer size | **25** | **250** | **1000** |
| Open offers per owner | **3** | **4** | **5** |
| Offer lifetime | none | none | none |
| Exchange spread | 5% | 3% | 1% |
| Exchange volume per minute | 40 | 100 | 250 |
| Seller bonus | 20% | 25% | 30% |
| Taker bonus | 10% | 13% | 16% |
| Trade-bonus cap per 60s | **4g** | **8g** | **15g** |

- `trader_level` **is the Market level, 0 when none is built**. With no Market the player and the AI cannot post offers, take lots, Quick Swap or buy/sell at the Exchange; the block reason is `Build a Market`.
- **Exchange volume** is a rolling 60s window per town: buy units plus sell units count against the allowance, and a trade over the remaining allowance is rejected with `Exchange volume used (N/min)`. The AI obeys the same cap.
- The tier values are data-driven in `data/economy.json` -> `market.trader` and `market.trade_rewards`. There are exactly **three rows**, and anything above L3 clamps to the top real tier.
- Quick Swap stays 3:1 at every Market level and 2:1 at L3. It is not a new L2/L3 feature.
- The neutral **Lumbria Merchants' Guild** owner is not a town: it cannot be raided, needs no Market and **no longer posts regular offers**. The only neutral lot is the Bank's occasional discounted offer (section 12 J / 13), which needs Market L1 to take.

### AI
The AI uses the same treasury, prices, bonus rules, Exchange prices and unit costs. It must build a Market before it posts, takes, swaps or uses the Exchange, and the same Market-level caps apply to it. Every personality keeps a Market in its opening / build weights; the Market is built by about **2:30**, and AI surplus offers start from **~1:30** once it exists. Its gold reserves are scaled to the gold-only economy (`gold_reserve_min` 12g, `gold_low` 15g, board `ai_gold_low` 15g, Bank buy reserve 15g), while its Bank surplus reserve stays **40 resource units** so it can repair burned farms.

## 12. Raids & Market v3

This section supersedes the raid and trade numbers above where they differ. All tunables live in `data/economy.json` (raid, send-cost and market keys) or `data/ai.json` (AI board behaviour).

### A. Raids always punish
- Every outer tile a raider successfully spends **8s** on (`raid_burn_time_s`) is **burned**, with no toggle. A tile is successful once the 8s completes without the raider being driven off; it burns even when the defender's stock is empty, and burns even when the raider's carry is full or the field yields 0 loot.
- A burned building produces 0 until repaired (`Economy.plot_output` returns {}), and its level does not count for effects until repaired.
- `Army.burn_fields` is a deprecated save/UI field only. The sim never reads it and the Burn Fields button/checkbox is gone.
- Carry no longer ends a raid before its first tile. The army visits every target tile in order (burning each), taking only what fits. Gold ignores carry.
- A raided tile is **not** instantly repairable: it smoulders for 60% of the town's raid downtime, then repairs for the remaining 40% (section 12 L).

### B. Repair time
Repair time comes from the same derived downtime as the smoulder (section 12 L), not from the burned building's build time. `Economy.raid_repair_s(town)` is **40%** of `raid_downtime_s(town)`; with the current TH data that is **72s at TH1** and **144s at TH2/TH3**. Repair cost stays 50% of the last upgrade cost, resources only, never gold.

### C. Per-tile gold payout
- Each successfully raided tile pays **4g base + 8% of the defender's current gold**, all floored and then scaled by the defender's raid reward % (D): `floor((4 + floor(treasury x 0.08)) x reward/100)`. Data: `raid_tile_payout: {base_gold: 4, defender_share: 0.08}`.
- The 8% part is **taken from the defender** (never below 0; the same reward-scaled share). The 4g base is **created** and is still paid when the defender is broke; at reward 20% a broke tile pays `floor(4 x 0.2) = 0g` (the floor of the scaled total).
- The payout is carried by the raiding army as `Army.loot["gold"]` (whole gold; ignores carry), and is banked into the home treasury **only on arrival home**. A destroyed army does not bank it.
- There is **no per-visit or max-3-tiles gold cap**. Every tile has its own payout, so a longer raid always pays more.

### D. Raid reward %
- Per owner (player or AI faction), `reward` starts at 100%.
- Each raid suffered adds an event. In the rolling **300s** window: `reward = max(20, 100 - 20 x raids_suffered_in_last_300s)`. Old events age out automatically.
- Resource and per-tile gold payouts are multiplied by `reward / 100`. A multi-town raid drops the reward once per town visited, not once per tile.
- `Game.raid_reward_pct(owner)` and `Game.raid_preview(from_town, target_town, units, tiles)` are public. The preview returns `{reward_pct, expected_loot (resources + gold), send_cost_gold}`.

### E. Send cost (gold, non-refundable)
`data/economy.json` -> `army_send_cost`:
- RAID: **2g base + 0.2g per unit** (`1g per 5 units`), whole total **rounded up**.
- CAPTURE (attack / conquer): **15g base + 0.5g per unit**, whole total **rounded up**.
- Paid through `Treasury` from the sending town at launch, never refunded (recall, defeat or disband included). If short, send/order is blocked with `Needs Ng` (`Currency.format`).
- Reinforcements walking to an army already on a raid pay nothing. DEFEND, HALT, RETURN and INTERCEPT orders are free.

### F. Multi-target and continuous raids
- A raid order may name **1 to 5** tiles, each `{town_id, plot}`. Plots must be outer plots of rival towns; targets may span several towns and are visited first, in order. The send cost is paid once at launch.
- After the named list for a town, the army keeps raiding **every remaining unburned outer tile of that town**, one after another, still burning each. When that town has no tiles left it walks to the next named town and does the same; then it goes home.
- The raid reward drops once per town visited. The army still burns every tile even when carry is full, then returns with what it could carry.
- `Game.send_raid(from_town, targets, units)` / `Game.issue_raid(army_id, targets)` are the explicit multi-target API. The old single-target `send_army` / `issue_order(RAID, town)` also raids every available tile.
- **Recall:** `Game.recall_army(id)` stops the raid and heads home with its loot; arrival banks it.

### G. Archers defend the outskirts
- Bowman, Crossbowman, Skilled Bowman and Skilled Arbalest in the **garrison**, in **DEFEND_WALLS** armies and in **DEFEND_OUTSKIRTS** armies fire continuously at raiders anywhere in the town's outskirts ring. No Wall is required.
- Each Wall level gives **+15%** archer damage (`wall_archer_damage_per_level`); there is no archer-slot cap for this outskirts fire. Damage uses the existing `wall_archer_dps` maths: mean hit minus armour, accuracy / interval, x `wall_archer_efficiency` (0.35).
- DEFEND_OUTSKIRTS armies still engage raiders in melee as before; their archers fire on top of that. A raid with no defending archers loses no units to arrows.

### H. Placement
- **Outside: raw production only** (Woodcutter, Quarry, Iron Mine, Farm). Block reason: `Raw production only outside the walls`.
- **Inside: everything except those four** (economic buildings, Market, Military, Siege Workshop, Blacksmith, Embassy, Watchtower, Storehouse). Block reason: `Production goes outside the walls`.
- Every building declares `"zone": "outside"` or `"zone": "inside"`; the Town Hall and Wall skip plots. Enforced by `Town.zone_of`, `Town.can_place`, `Town.build_block_reason`, `Game.request_build`, the AI build planner and the Build tab.

### I. AI
- The AI pays the same send costs, obeys the same burn/repair/gold/reward rules and can send single-town multi-tile raid lists.
- When choosing raid targets it values expected loot at market prices plus stolen gold, multiplies by the target's reward %, subtracts the send cost, and skips targets whose score is <= 0.
- When an AI town has suffered **>= 2** raids in the last 300s it prioritises training bowmen, keeps them in the garrison and upgrades its **Wall** before other discretionary building.
- Each personality builds a Market by about **2:30**, sells surplus to the Bank (same prices and caps as the player) and posts/takes offers. AI towns put their first surplus offer up from **~1:30** once a Market exists.
- The AI stops discretionary building while a burned plot still needs a repair it cannot pay for, so wood and stone pile up for the repair instead of starving the town.
- The AI uses the same Bank offer: at most one active, 70% price, 240s cooldown and **10 units per town** per offer.

### J. Market v3
> **Superseded by section 16.** The trade-board bonus shares, gold accepts, AI stale offers, Exchange spread/volume, L2 trends and the discounted Bank offer below no longer apply. Raids, walls, zoning, army upkeep, unit costs and the both-parties bonus concept remain.

Section 15 is the full spec. The headline numbers:
- **No taker fee.** Seller bonus 20/25/30%; taker bonus 10/13/16%; both round half-up and are capped at **4/8/15g** per town per rolling 60s.
- **Board scaling:** max offer **25 / 250 / 1000**, open offers per owner **3 / 4 / 5**, board cap **30**, no expiry for player/AI offers (AI stale after 5 min), Exchange spread 5/3/1%, Exchange volume 40/100/250 per minute.
- **Multi-accept offers:** give one resource, accept one or more resources (or gold) with an amount wanted per lot.
- **Bank matchmaker:** when a new offer is posted or every 5s, compatible offers between different owners are matched automatically at the older offer's ratio; both parties get their bonuses and the player log says `Bank matched your trade with X`.
- **Take All:** one action takes every remaining lot the taker can afford/fit, with bonuses per lot and the same rolling cap.
- **L2 price trends**, **L3 Bulk Sell**, and the single discounted Bank offer (20 units in 5-unit lots at 70% of market, 90s lifetime, 240s cooldown, 10 units per town) are unchanged.

### K. Sim signals (banners)
`Game` emits these for UI banners, for the player and the AI alike:
- `raid_incoming(target_town_id, army_id)` and `capture_incoming(target_town_id, army_id)`: emitted **once** when a hostile army is sent marching on that town.
- `raid_launched(army_id, targets)` and `capture_launched(army_id, target_town_id)`.
- `tile_raided(town_id, plot, gold)`: emitted after each successfully raided tile; `gold` is that tile's whole payout (created base + stolen defender share).

### L. Raid downtime (smoulder + repair)
Data: `raid_downtime: {match: "town_hall_next_level", mult: 1.0, smoulder_share: 0.6}`. `Economy.raid_downtime_s(town)` is the single sim helper.
- **Total downtime** = `mult` x the build time of the defender's **NEXT** Town Hall level. At the max Town Hall level it uses the max level's time.
- **Split:** smoulder = 60% of total; repair = 40%. Re-burn resets the smoulder timer. Repair cost is 50% of the last upgrade cost, resources only.
- **Current values:** TH1 -> **180s** (108s + 72s, from TH2's 180s build time); TH2 -> **360s** (216s + 144s, from TH3's 360s); TH3 (max) -> **360s**.

## 13. Bank & gold
> **Superseded by section 16 D.** The 45% / 130% price pair, Exchange volume cap and the occasional 70% discounted offer are removed. The Bank is now only the fallback buyer (1g per 8 units) plus the "any price" fallback seller (1.5g/unit). The gold-only rules in this section still stand.

The Bank is the owner's 21:40 addition, extended at 23:03 and converted to gold in balance pass 2. It is **unlocked by Market L1**, lives in the **town centre** (a selectable action/button on the town overview, no plot and no building id), and uses the per-town rolling Exchange volume cap (`40 / 100 / 250` units per 60s) for both directions.

Prices per unit at the current mid (they rise and fall with the shared market):

| Resource | Base mid | We buy at (45%) | We sell at (130%) |
|---|---|---|---|
| Wood | 1.0g | 0.45g/unit -> 10 units pay 4g | 1.3g/unit -> 1 unit costs 2g |
| Stone | 1.0g | 0.45g/unit | 1.3g/unit |
| Iron | 2.0g | 0.9g/unit -> 10 units pay 9g | 2.6g/unit -> 1 unit costs 3g |
| Grain | 1.0g | 0.45g/unit | 1.3g/unit |

The poor 45% buy-from-you rate is deliberate: the Bank is the quick, always-open liquidation backstop; the trade board pays more. The **130% sell-to-you markup** (`market.bank.buy_markup: 1.30`) is the one buy price in the game. Both directions work in **whole-gold totals**: selling floors `total x 45%`, buying ceils `total x 130%`. Buying pays through `Treasury.pay`.

Bank rules:
- No Market -> `Build a Market`. Buying also needs room: a full store is blocked with `Storage full for <resource>`, and a request larger than the room fills only the room and charges for that amount. Buy and sell units share the rolling Exchange volume cap.
- The price board is one row per resource: icon/name | **We buy at** | **We sell at** | stock | **Sell 5 / 10 / 25 / Max / All** | **Buy 1 / 5 / 10**. The quick-sell amounts are chosen so each button yields at least **1g** at the current price; `Max`/`All` are disabled when they would pay 0g.
- `Game.bank_buy(town_id, res, amount)` buys at the marked-up price; `Game.bank_buy_price(res)` / `Game.bank_sell_price(res)` expose the two standing per-unit prices; `Game.bank_gain(town_id, res, amount)` gives the floored whole-gold sale value.
- **Sell surplus** (`Game.bank_sell_surplus(town_id)`) sells everything above `max(50, 25% of that resource's storage cap)`, stopping at the volume cap. **Sell surplus grain** additionally keeps at least **2 minutes of the town's current grain upkeep**. A one-click **Sell grain** button sits on the top bar next to the grain chip.
- The AI uses the same Bank. Its sell reserve stays **40 resource units** (not gold) so it can repair burned farms; it may buy up to 20 shortfall units when rich in gold (15g reserve).
- The Bank does **not** post normal offers. It posts one occasional discounted offer (section 12 J / 15).

Gold rules (section 11): `stock["gold"]` is whole, unbounded gold; `Treasury.add` / `Treasury.pay` are the only path; a new game starts at **30g**; instant costs/buys round up, instant income/sells round down, bonuses round half up; there is no cap and no conversion.

## 14. Balance pass 2 (gold only)

Date: follow-up #7 on `deepseek/raids-market`, after the raids / Bank / raid-downtime work. All values live in `data/economy.json` (units, buildings, plots, outputs, market), with combat stats in `data/units.json` and AI tuning in `data/ai.json`. Section 15 is the full gold-only and trade-v3 spec.

### 14.1 Gold is the only currency
> **Bank prices superseded by section 16 D.** The Bank now pays 1g per 8 units (floored) and only sells through the 1.5g/unit "any price" fallback. Gold-only rules, whole-gold rounding, unit costs, send costs and raid payouts below still stand.

`stock["gold"]` holds whole gold; there is no silver key, cap or conversion. The starting treasury is **30g**. Unit costs are whole gold (old silver / 10, rounded half up), building upgrades add **5g at L2 and 15g at L3**, TH2/TH3 add **30g/80g**, the Wall adds 2/10/25/50/80g, raid send costs are **2g + 0.2g/unit** and capture **15g + 0.5g/unit** (whole total rounded up), raid tiles pay **4g + 8%** of defender gold. Per-minute income, taxes, wages and trade-bonus caps stay fractional gold internally with the existing remainder accumulator.

### 14.2 Upgrades are dearer again
| Target | Cost | Time |
|---|---|---|
| TH2 | **384W 288S 128I + 30g** (x2 again) | 180s (unchanged) |
| TH3 | **1024W 832S 288I + 80g** (x2 again) | 360s (unchanged) |
| Building L2 | previous L2 x1.5 again, rounded to whole resources, **+5g** | unchanged from the previous pass |
| Building L3 | previous L3 x1.6 again, rounded, **+15g** | unchanged from the previous pass |
| L1 | unchanged | unchanged |

The TH1 storage cap is raised to **500** and TH2 to **1200** so the 384/288/1024/832 resource costs fit in the store. Raid downtime stays derived from the next Town Hall build time (`raid_downtime.match = town_hall_next_level`, `mult = 1.0`, 60% smoulder / 40% repair): TH1 -> **180s** (108 + 72), TH2/TH3 -> **360s** (216 + 144).

### 14.3 More plots
- 8 INSIDE + 12 OUTSIDE = **20 plots per town**.
- Town Hall `plot_cap` is **7 / 11 / 15** at TH1 / TH2 / TH3.
- The town visual and `Outskirts.field_position` spread plots by ring count.

### 14.4 Slinger
**3g + 3 stone**, **4s** train, **Military L1**, **0.6 grain/min**. Stats are 70% of the Bowman's attack (6-8 vs 8-12), 80% of its range (16 m vs 20 m), same 70 HP; `class: "ranged"` so it counts for wall / outskirts archer fire.

### 14.5 Unit costs and income
| Unit | Old silver | New gold |
|---|---|---|
| Footman | 70s + 3 iron | **7g + 3 iron** |
| Spearman | 70s + 2 wood + 2 iron | **7g + 2 wood + 2 iron** |
| Bowman | 50s + 3 wood | **5g + 3 wood** |
| Slinger | 30s + 3 stone | **3g + 3 stone** |
| Trained Footman | 25g | **25g** (+2 wood +8 iron) |
| Trained Spearman | 25g | **25g** (+2 wood +9 iron) |
| Crossbowman | 30g | **30g** (+5 wood +10 iron) |
| Skilled Bowman | 28g | **28g** (+8 wood +4 iron) |
| Skilled Arbalest | 56g | **56g** (+10 wood +14 iron) |
| Catapult | 63g | **63g** (+15 wood +15 stone +10 iron) |
| Siege Engine | 125g | **125g** (+30 wood +25 stone +30 iron) |

Economic income is **1/2/4 gold per minute**, taxes **1/2 gold per minute** at TH2/TH3, Bank sell stays **45%** of the whole total, trade bonus caps are **4/8/15g** per rolling 60s, and the raid tile payout is **4g base + 8%** of the defender's gold.

### 14.6 AI
- Gold reserves are scaled to the gold-only economy: `gold_reserve_min` 12g, `gold_low` 15g, `ai_bank_buy_reserve` 15g, board `ai_gold_low` 15g.
- The AI's Bank sell reserve stays **40 resource units**, not 4, so it can pay for burned-farm repairs.
- Grain-rich AI towns post grain-for-gold offers but never below a **2-minute grain reserve**.
- The AI stops discretionary building while a burned plot still needs a repair it cannot pay for.
- Under **>= 2 raids in 300s** an AI trains bowmen, keeps them home and upgrades its **Wall** next.
- The AI train weights include the Slinger as cheap early ranged.

### 14.7 Pacing and tests
The headless pacing order starts TH2 at about **14-15 min** and completes it at about **17 min**; TH3 starts at about **39:30** and completes at about **45:30**. The test windows are **13-18 min** for the TH2 start, **16-22 min** for TH2 completion and **38-46 min** for TH3 completion, with the documented targets **TH2 17-22 min** and **TH3 35-45 min**. The 45-minute AI-vs-AI solvency test still keeps at least two rivals alive, with no gold-wage mass desertion and no farm-owning town wiped out. `tests/test_balance_pass.gd` covers the dearer costs, unit table, income and downtime; `tests/test_gold_only.gd`, `tests/test_trade_v3.gd` and `tests/test_walls.gd` cover this pass directly.

### 14.8 Not implemented: population upkeep
Population is owned by another PR. This pass deliberately does not add or edit a `population` block.

## 15. Gold only & trade v3
> **Superseded by section 16 F where it conflicts.** Resource-for-resource is now mandatory (no gold on either side), offers never expire (including AI offers), and the bonus shares are 10/12/15% seller and 5/6/8% taker with a 1g minimum at 5g value. Gold-only currency, caps, slots, Take 1/Take all and Bank matchmaking remain.

### 15.1 Currency and rounding
- **Gold is the only currency.** `stock["gold"]` is whole, unbounded gold. `stock["silver"]`, the 100-silver cap, the 10s -> 1g conversion and `Treasury.migrate_stock` are gone. `Game.silver_of`, `Town.silver`, `Town.total_silver_value`, `Treasury.silver`, `Treasury.total_silver`, `Treasury.cost_silver`, `Currency.silver_per_gold` and `TradeBoard.bonus_silver` are deleted.
- `Treasury.add` / `Treasury.pay` are the single path. `Treasury.cost_gold` rounds half up, with a minimum of 1g for any non-zero gold cost.
- `Currency.format(N)` is `"Ng"` (`0g`, `5g`, `-25g`); `Currency.format_price` shows a fractional market price (`0.45g`, `1g`, `2g`); `Currency.format_rate` is `+1g` / `-2g`.
- Instant costs and buys are whole-gold totals rounded **up** (`Treasury.cost_gold`, `Bank.buy_cost`, send costs); instant income and sells are whole-gold totals rounded **down** (`Bank.sell_gain`, Exchange sell, Bulk Sell); trade bonuses round **half up**.
- Per-minute rates (income, taxes, wages, bonus caps) and per-unit market prices stay fractional gold internally. `Town.gold_remainder` carries the fraction across `Economy.tick`.
- The top bar has one **Gold** node and the net rate; there is no Silver node.
- Re-priced with 1g = the old 10 silver: Footman 7g + 3 iron, Spearman 7g + 2 wood + 2 iron, Bowman 5g + 3 wood, Slinger 3g + 3 stone; trained/skilled/siege 25/25/30/28/56/63/125g. Buildings L2 +5g, L3 +15g; TH2 30g, TH3 80g. Starting treasury 30g.

### 15.2 Trade-board offers
- **Market offer caps:** L1 **25**, L2 **250**, L3 **1000** units of the give resource per offer (smaller allowed).
- **Owner slots:** 2 base + 1 per Market level => **3 / 4 / 5**. **Board cap 30.**
- **No expiry** for player or AI offers. The AI withdraws its own offers older than **5 minutes**; the rare Bank discount offer keeps its **90s** lifetime.
- **Outbidding/replacement stays:** a better offer for the same give/accepts replaces worse offers, refunds their escrow and logs `Your trade was outbid`.
- **Old API stays:** `Game.place_trade_offer(town_id, give, want, ratio, give_amount)` still posts a single-accept offer. `Game.place_trade_offer_multi(town_id, give, give_amount, accepts)` is the v3 API.
- **Multi-accept offers:** `offer["accepts"]` is an array of `{res, per_lot}`. A taker may pay any one accepted resource (or gold) and the sim picks the first one it can afford/fit. Gold accepts are whole gold per lot.
- **Take one vs Take All:** `Game.take_trade_lot(offer_id, taker_town_id)` takes one lot. `Game.take_trade_all(offer_id, taker_town_id) -> int` takes every remaining lot the taker can afford and fit in one action, with bonuses computed per lot and the rolling cap. The strip has a **Take all** button on every rival tile.
- **Escrow:** the give side leaves the seller at posting; cancelling/outbidding refunds it, parking any overflow in `pending_refunds` until room appears.

### 15.3 Bank matchmaker
- When a new offer is posted, and every **5s** of game time, the Bank scans for compatible offers between **different owners**. Each must accept what the other gives; Bank/guild offers and same-owner pairs are never matched.
- The **poster-older offer's ratio** decides the exchange. The overlapping whole-lot amount is limited by both escrows, both stores and the available lots. The two escrows move to the other town.
- **Both parties get their bonuses:** each is a seller of its own goods and a taker of what it receives, with the 20/25/30% and 10/13/16% shares and the 4/8/15g rolling cap. Market prices nudge only when the player is involved.
- The player log says **`Bank matched your trade with <town>`** and names the goods exchanged.

### 15.4 Walls
- The Wall is a five-level town-centre building with **no plot**, data-driven in `data/economy.json` -> buildings[id=wall] with `levels` and `effects.defender_bonus`.
- Costs/times: L1 60 stone +2g (30s), L2 200 stone +10g (60s), L3 500 stone +25g (120s, TH2), L4 900 stone +50g (180s, TH3), L5 1500 stone +80g (240s, TH3). L1/L2 work at TH1.
- Defender bonus **+15% / +30% / +50% / +75% / +100%** to armour and accuracy (accuracy still capped at 0.95). Wall HP is 1500/3000/5000/7000/9000 at L1-L5. Each level also gives **+15% outskirts archer damage**.
- The town-centre Build panel shows the Wall card with its next cost/time and an **Upgrade Wall** button. The AI upgrades the Wall next when it has suffered >= 2 raids in 300s.

### 15.5 Tests
- `tests/test_gold_only.gd`: no silver key/API, whole-gold treasury, formatting/rounding, unit/building/market gold prices, send costs, raid payout, Bank totals, fractional remainder.
- `tests/test_trade_v3.gd`: Take All, affordability/fit, 25/250/1000 caps, multi-accept manual takes, matchmaker compatibility/bonuses/log, incompatible and same-owner non-matches, no expiry, slots 3/4/5, board cap 30, multi outbidding.
- `tests/test_walls.gd`: five levels/costs/times, TH gates, defender bonus in combat, archer damage, Build panel Upgrade Wall and the AI raid response.
- Existing tests were updated in place (not deleted) for the new numbers.

## 16. Market v3 (order book)

Date: follow-up #8 on `deepseek/raids-market`, after balance pass 2. This section is the owner's 00:39 redesign and supersedes the trade-board / Bank-offer parts of sections 11-15 where they conflict. Gold remains the only currency. Raids, zoning, walls, army upkeep, unit costs and the both-parties trade bonus stay. No `population` block is touched.

### 16 A. Every town has a standing ask from minute one
- Wood, stone, iron and grain each have one ASK per town: **N units for 1 gold**. N is clamped to **1..5** in integer steps, default **3**.
- The town sells only stock above its **reserve**. The default reserve is `max(50, 25% of the storage cap)`. Grain also keeps `>= 2 minutes` of the town's current grain upkeep. A player-set reserve can be higher or lower; a reserve below 0 restores the automatic value.
- No Market is needed to set an ask or to buy.
- Sim: `Game.set_ask(town_id, res, ratio, reserve := -1)` and `Game.ask_of(town_id, res)` return `{ratio, reserve, stock, available, automatic_reserve, ...}`. Data: `data/economy.json` -> `order_book` (`default_ratio` 3, `ratio_min` 1, `ratio_max` 5, reserve keys).

### 16 B. The global order book sets the rate
- All towns' asks form one book. The **market rate** is the cheapest ask with stock: **highest N** (lowest gold per unit). Ties break on the larger available pile, then the lower town id.
- `Game.market_rate(res)` -> `{ratio, seller_town_id, seller_name, available, reserve}`. With no stock `ratio` is 0 and the seller is empty.
- `Game.market_value(res, units)` values a side as `units / current market ratio` (fallback 3:1 when the book is dry).

### 16 C. Buying
- `Game.buy_resource(town_id, res, amount, max_ratio_bid)` fills from the cheapest seller(s) first. It cannot buy from the buyer's own town and never exceeds the buyer's storage room.
- A seller at N:1 charges `1/N` gold per unit. A bid limit **L** accepts sellers with `1/N <= 1/L`, i.e. **N >= L**. `L <= 0` means **any price**.
- Each seller fill is whole units and a whole-gold total: `ceil(units / N)` gold moves from the buyer to that seller. A partial fill that would cost more than the buyer's gold is trimmed.
- If the book cannot fill the request and the buyer chose **any price**, the Bank sells the remainder at **1.5g per unit**, whole total `ceil(units x 1.5)`. A finite bid never pays this fallback (1.5g/unit is worse than every ask).
- Returns `{bought, gold_spent, fills:[{seller_town_id, seller_name, ratio, units, gold, bank}]}`. The player log reads `Bank matched: bought 15 wood from X for 5g`.
- No Market is needed.

### 16 D. Bank fallback buyer and "List surplus"
- `Game.bank_sell(town_id, res, amount)` is always possible: no Market, no volume cap. It pays **1g per 8 units, floored** (`market.bank.fallback_buy_ratio` 8), e.g. 10 units -> 1g, 7 units -> 0g.
- One-click **Sell surplus** sells every resource above its reserve through this fallback; **Sell surplus grain** does the same for grain only. Both keep the reserve rule above.
- **List surplus** only sets standing asks from the surplus (no goods move). The per-resource popover's List surplus lists that resource; the Bank panel lists all four.
- **Removed:** the rare discounted Bank offer (90s lifetime, 240s cadence, 70% price, 10 units per town) and its data, code and tests. It does not fit the order book.

### 16 E. Standing-ask sales are automatic
- When a buyer calls `buy_resource`, the ask fills immediately. There are no timers or idle ticks for sales.
- AI towns refresh their asks every **30s** based on surplus: a big surplus is listed cheap (4:1 or 5:1), a shortage is priced high (1:1 or 2:1), otherwise 3:1. They buy deficits with gold through `buy_resource` at a sensible bid and post/accept player-to-player resource offers.
- Data: `order_book.ai_ask_interval_s` 30, `ai_big_surplus` 200, `ai_medium_surplus` 100, `ai_small_surplus` 40, `ai_buy_bid` 3, `ai_buy_max` 20, `ai_buy_gold_reserve` 15.

### 16 F. Player-to-player trades
- **Market L1 is required to post and to take.** All offers are **resource-for-resource only**: gold on either side is rejected with `Resource-for-resource only`.
- Max give size per offer by Market level: **25 / 250 / 1000**. Active slots per owner: **2 + Market level** = **3 / 4 / 5**. Offers have **no expiry**, for the player or the AI.
- Take one lot (`Game.take_trade_lot`) or every remaining lot (`Game.take_trade_all`). The give side is escrowed at posting and refunded on cancel/outbid.
- The Bank matchmaker from task 7 stays: a new offer and a 5s scan match compatible offers between different owners at the older offer's ratio; both parties earn their bonus.
- Bonuses on completion, by each party's Market level, use the traded value of the **give side** at the current order-book rate:
  - seller **10% / 12% / 15%** (L1/L2/L3);
  - taker **5% / 6% / 8%**.
  - Round **half up** to whole gold. If the value is at least **5g** and the rounded bonus is 0, pay **1g**.
  - Each town's rolling **60s** cap is **4 / 8 / 15g** for seller and taker bonuses together.
- `Game.trade_completed(offer_id, seller_town_id, taker_town_id, seller_bonus, taker_bonus)` fires for manual lots and Bank matches.

### 16 G. UI (minimal, functional)
- **Top bar resource chips:** hover/click opens a small sell popover with a 1..5 slider (`N wood = 1g`), a drawn mini sparkline instead of a text arrow (green rising near 1:1 = dear, you earn more per unit but sell slower; amber at 3:1; red falling near 5:1 = cheap, sells fast; the colour interpolates across the range), the reserve, **List surplus** and the current market rate/seller/available. The popover closes on mouse-leave (small grace delay) or Esc.
- **Gold chip:** hover/click opens the buy popover, one row per resource with the cheapest ask, seller and available, **Buy at market** (one click at that best ask, with the ratio on the button), amount spin + 1/5/10/25 quick buttons, bid slider 1..5, **Any price** (allows the Bank fallback) and Buy. Results toast.
- **Trade strip:** a header shows current buy prices, then posted trades as `You GIVE` / `You GET` / who / bonus, with **Take 1** and **Take all**. Completing a player trade plays `Sfx.trade()` and shows `Trade complete! +Ng` or `Took N lots` in green/gold with a short coin sparkle; errors stay red.
- **Place Trade panel:** resource-for-resource only; give resource + amount, accepted resource(s) + amount per lot; validates Market level, caps, slots and storage. Gold is not offered in either picker.

### 16 H. Data, tuning and tests
- `data/economy.json` -> `order_book`: ask default/clamp, reserves, AI ask/buy tuning.
- `data/economy.json` -> `market`: `trader` caps/slots/steps, `trade_rewards` shares/cap/minimum, `bank.fallback_buy_ratio` 8 and `bank.fallback_sell_gold_per_unit` 1.5.
- `tests/test_order_book.gd`: cheapest-seller rate and tie-breaks, ratio clamp, reserves, multi-seller whole-gold fills, bid limit, storage/self rules, empty-book fallback, 8:1 Bank sale, no-Market asks/buys, List surplus.
- `tests/test_market_v3.gd`: Market gating, gold rejection, 25/250/1000 caps, 3/4/5 slots, no expiry, Take 1/all, both-party bonuses + 1g minimum + 60s cap + signal, matchmaker, AI asks/buys/trades, removed discount data/code.

## Assumptions
- Capture lowers buildings by at most 1 level, down to L1.
- A Storehouse at L2 or higher works as the Hideout, protecting 15% of stock from raids.

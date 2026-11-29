# Lumbria: Economy & Build-Slot Redesign (Phases E1 to E3)
Author: Game Designer agent, from Super PantMan's design (29 Nov 2026). Builds on the PR #121 scale (start 50 of each resource; the starting treasury is 30 gold = 300 silver). The currency is **10 silver = 1 gold**, stored as integer silver in `stock["gold"]`. All values are per minute at 1x and are tunable starting values. **Implement after Phase D (#122) lands.** Put all values in `data/economy.json`.

## 1. Town Hall & slots
- Fixed plots per town: 6 INSIDE the walls and 10 OUTSIDE in the outskirts, 16 in total. Plots are zoned (issue #139): raw-material production (`kind` "production": Woodcutter, Quarry, Iron Mine, Farm) goes OUTSIDE only; economic buildings (Sawmill, Stonemason, Foundry, Mill) and every other civic plot building (Market, Barracks, Archery Range, Siege Workshop, Blacksmith, Embassy, Watchtower, Storehouse) go INSIDE the walls only. `Town.build_block_reason` enforces it ("Outside only" / "Inside the walls only"); buildings already on the wrong side stay until demolished. The Town Hall and the Wall don't use a plot.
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
- **Market:** L1 unlocks the trade board, Quick Swap and the Exchange; L2 and L3 only raise the amounts you can trade. L1 20/15 (15s), L2 80/50/10 (45s, TH2), L3 160/120/15 (90s, TH3).
- **Embassy** (needs TH2): alliance slots, 1 at L1 and 2 at L2. L1 80/80/20, L2 160/160/40.
- **Watchtower:** intel L1 to L3 (section 8). L1 40/60, L2 120/160/60, L3 250/300/140.
- **Storehouse:** L1 30/20, L2 70/50/10, L3 150/120/40. At L2 and above it also works as the Hideout, protecting 15% of stock from raids.
- **Wall** (no plot): L1 20/60, L2 40/200/40, L3 0/500/150.

## 4. Raids under the slot system
- Raiders loot from the town's stock, with the Hideout share protected.
- They can BURN outside buildings only, at 8s per building. A burned building produces nothing until repaired.
- Repair costs 50% of the building's last upgrade cost in resources only (never gold), and takes half its build time.
- Inside buildings are only lost when the town is captured, and a capture lowers every building by 1 level, down to a minimum of L1.

## 5. Game speed
The speeds are 1x, 2x and 4x (4x replaces 3x), on the 1, 2 and 3 keys.

## 6. Units
Silver is the main currency for buying soldiers (10 silver = 1 gold). Cheap units cost 60s (6g) plus a little iron or wood; trained, skilled and siege units scale up with silver still the majority of the price and only a modest resource add-on. Upkeep is per minute: grain for every unit, plus silver wages for trained / skilled / siege units; wages stay exactly 1.5s/min (displayed as 2s) instead of being rounded in data. Combat stats stay as in GDD section 4. This table and its costs, upkeep, wages and train times live in `data/economy.json` under `"units"`; combat stats stay in `data/units.json`.

| Unit | Cost | Upkeep (per min) | Train |
|---|---|---|---|
| Footman | 60s (6g) + 2 iron | 0.2 grain | 4s |
| Spearman | 60s (6g) + 2 iron | 0.2 grain | 4s |
| Bowman | 60s (6g) + 2 wood | 0.2 grain | 5s |
| Trained Footman | 200s (20g) + 8 iron + 2 wood | 0.5 grain + 1s | 8s |
| Trained Spearman | 200s (20g) + 9 iron + 2 wood | 0.5 grain + 1s | 8s |
| Crossbowman | 240s (24g) + 10 iron + 5 wood | 0.5 grain + 1.5s | 9s |
| Skilled Bowman | 220s (22g) + 8 wood + 4 iron | 0.5 grain + 1.5s | 9s |
| Skilled Arbalest | 450s (45g) + 14 iron + 10 wood | 0.8 grain + 3s | 13s |
| Catapult | 500s (50g) + 15 wood + 15 stone + 10 iron | 1 grain + 3s | 20s |
| Siege Engine | 1000s (100g) + 30 wood + 25 stone + 30 iron | 1.5 grain + 6s | 30s |

Every training building has parallel slots by level: Barracks and Archery Range 5 / 10 / 15, Siege Workshop 5 / 10 (data in each building's `effects.train_slots`). Each unit runs its own timer; queued units beyond the slot cap wait and start as soon as a slot frees. Finished units join the army chosen in the Train panel (or Garrison) as described in `docs/REDESIGN_ARMIES_UI.md`.

Shortfalls (intervals and the damage penalty are in `data/economy.json`):
- Grain at 0: one unit deserts every 10s, cheapest units first.
- Silver at 0: units that draw wages fight at -30% damage and no new units train. After 60s unpaid, one of them deserts every 15s. Cheap units draw no wages, so they do not desert from an empty treasury.

## 7. Silver/gold sinks and income
Silver buys soldiers; buildings and repairs are paid in resources. The sinks that remain are:
- Buying trained, skilled and siege units (silver/gold is the majority of their purchase price).
- Silver wages for trained, skilled and siege units.
- Buying resources at the Lumbria Exchange (the market buy price in silver).
- The 5% buyer fee when taking a trade-board lot.

Income arrives from:
- Economic buildings: Sawmill / Stonemason / Foundry / Mill give 10/20/40 silver (1g/2g/4g) per minute by level.
- Town Hall taxes: 10 silver (1g)/min at TH2, 20 silver (2g)/min at TH3.
- Selling surplus resources on the trade board: the ask plus a 10% market-value bonus when your offer is taken (needs a Market; L1 unlocks trading, a higher Market raises the amounts).
- Selling resources at the Exchange for the market sell price.
- Raid loot.

Trade board rules (data in `data/ai.json` -> `trade.board`): offers expire after 90s of game time and their unsold escrow is refunded. A better offer for the same give/want pair replaces worse offers; their escrow is refunded and the owner gets "Your trade was outbid". The board is capped at 8 live offers. A refund that does not fit in the store is parked on the town and credited as room appears, so goods are never clamped away.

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
- 0:00: start with 50 of each resource, 300 silver (30g), 4 footmen and TH1 (0/5 plots). Build a Woodcutter and a Quarry outside, leaving 15 wood and 35 stone.
- 0:20: wood and stone start flowing at 12.5 per minute each (outside plots).
- About 1:30: build a Farm, so grain starts flowing.
- About 3:00: build an Iron Mine, so all four resources are flowing.
- About 4:30: build the Barracks. Plots are now 5/5, so you have to choose.
- By 5:00: train the first 3 to 4 cheap units. Four Footmen cost 240s (24g) + 8 iron, so the opening treasury covers them; the next choice is a Storehouse or an economic building.
- After TH2: add two Woodcutters, one Quarry and a Sawmill on the four new plots, then upgrade a Woodcutter and the Quarry before saving for TH3. The Sawmill plus TH2 taxes are the first sustained silver income; selling surplus on the trade board (with its 10% bonus) supplements it.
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
The treasury is **integer silver** in the existing `stock["gold"]` key. **10 silver = 1 gold.** Every old gold amount was multiplied by 10 so purchasing power is unchanged, then displayed as gold+silver by `Currency.format`:

| Silver | Display |
|---|---|
| 0 | `0s` |
| 5 | `5s` |
| 10 | `1g` |
| 25 | `2g 5s` |
| 300 | `30g` |
| -25 | `-2g 5s` |

Income and wages are float rates per minute, but the treasury only holds whole silver. `Economy.tick` accrues a fractional remainder on the town (`Town.gold_remainder`) and credits/charges whole silver as it crosses 1s. Instant costs round up (buy price, trade fee) and instant income rounds down (Exchange sell proceeds); trade bonuses round half-up. The top bar shows the treasury and net rate, e.g. `30g +1g` or `2g 5s +10s`.

### Market prices
One shared `Market` object (`Game.market`) holds a price in silver per produced resource. Base prices live in `data/economy.json` -> `market.base_prices`:

| Resource | Base | Clamp band (0.7x to 1.5x) |
|---|---|---|
| Wood | 10s | 7s to 15s |
| Stone | 10s | 7s to 15s |
| Iron | 20s | 14s to 30s |
| Grain | 10s | 7s to 15s |

The top bar shows the price under each resource; trade-board tiles, fees/bonuses and the Exchange all read the same price. Taking a board lot whose give side is a resource nudges that price up (you are buying); when your own offer is taken the give side is being sold, so its price drifts down. When the give side is gold, the want-side resource moves the opposite way. Exchange buys lift the price and Exchange sells lower it. AI-to-AI board lots are a reallocation between rivals and do not move the shared price. Each nudge is `0.2% x base per unit`, capped at `4% x base` per trade. A slow mean reversion (`10%` of the gap per minute) pulls prices back toward base, and every price is clamped to the band, so a busy board cannot stick at a cap forever.

### Trade-board bonus and fee
- **Seller bonus:** when your offer is taken you earn **10%** of the market value of the goods you sold (the give side), rounded half-up to whole silver. A lot worth under 5s can round to 0.
- **Buyer fee:** taking someone else's lot costs **5%** of the market value of the goods you receive (the give side), rounded up to whole silver. If you cannot pay the fee the whole lot is rejected and nothing moves.
- If give or want is `gold`, only the commodity side is valued; a gold-for-gold lot has no bonus or fee. Resource-for-resource values the give side.
- Expired, cancelled and outbid offers refund escrow only: no bonus, no fee.
- The seller bonus is credited to the seller's treasury in whole silver; the player sees a toast/log line such as `Sold 10 wood for 10 stone (+1g)` or `Bought 10 wood for 10 stone (fee 5s)`.

### Exchange
The Exchange keeps its 5% spread around the shared market mid, now in silver. A direct buy costs the market buy price (ceil to whole silver) and a direct sell pays the market sell price (floor to whole silver); there is no extra 10% trade-board bonus on an Exchange sale. Base prices come only from the `market` block in `data/economy.json`; `data/ai.json` no longer carries `trade.exchange_base`.

### Market tiers (L1 to L3)
A Market is cheap and purchased early: **L1 is 20 wood + 15 stone and takes 15s at Town Hall 1**, so it is affordable from the opening 50/50 stock with plenty left. It uses a plot and stays unique. **L1 unlocks essentially all trading**: posting and taking trade-board offers, the Exchange, Quick Swap, fees/bonuses and price drift from your trades. **L2 and L3 only raise quantitative limits**; they do not unlock new kinds of trade.

| | Market L1 | Market L2 | Market L3 |
|---|---|---|---|
| Cost | 20 wood, 15 stone | 80 wood, 50 stone, 10 iron | 160 wood, 120 stone, 15 iron |
| Build time | 15s | 45s | 90s |
| Town Hall needed | 1 | 2 | 3 |
| Max offer size | 20 | 50 | 150 |
| Open offers per owner | 2 | 3 | 4 |
| Trade amount steps | 1, 5 | 1, 5, 10 | 1, 5, 50 |
| Exchange volume per minute | 30 | 80 | 200 |
| Lot size (both sides) | 1 | 2 | 3 |

- `trader_level` **is the Market level, 0 when none is built** (no more `max(1, level)`). With no Market the player and the AI cannot post offers, take lots, Quick Swap or buy/sell at the Exchange; the block reason is `Build a Market`. The top bar still shows the shared world prices so you can plan.
- **Exchange volume** is a rolling 60s window per town: buy units plus sell units count against the Market-level allowance, and a trade over the remaining allowance is rejected with `Exchange volume used (N/min)`. Without a Market the allowance is 0. The AI obeys the same cap.
- The tier values are data-driven in `data/economy.json` -> `market.trader`. There are exactly **three rows**; the unreachable L4/L5 `max_offer_by_level` and `steps_by_level` rows were deleted, and `max_offers_per_owner` is now per level rather than a flat 2. `TradeBoard.trader_level`/`max_offer`/`max_offers_per_owner`/`steps` clamp anything above L3 to the top real tier.
- Quick Swap stays 3:1 at every Market level and 2:1 at L3. It is not a new L2/L3 feature.

### AI
The AI uses the same treasury, prices, fee/bonus rules, Exchange prices and unit costs. It must build a Market before it posts, takes, swaps or uses the Exchange, and the same Market-level caps apply to it. Every personality keeps a Market in its build weights (the Merchant wants it most, the Baron and Warlord also weight one) so rivals that want to trade can unlock it. Its reserve thresholds were scaled x10 (`gold_reserve_min` 120s, `gold_low` 150s, board `ai_gold_low` 150s), and it checks the 5% fee before taking a lot so it cannot overdraw.

## Assumptions
- Capture lowers buildings by at most 1 level, down to L1.
- A Storehouse at L2 or higher works as the Hideout, protecting 15% of stock from raids.

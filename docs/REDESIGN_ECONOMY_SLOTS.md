# Lumbria: Economy & Build-Slot Redesign (Phases E1 to E3)
Author: Game Designer agent, from Super PantMan's design (29 Nov 2026). Builds on the PR #121 scale (start 50 of each resource, 20 gold). All values are per minute at 1x and are tunable starting values. **Implement after Phase D (#122) lands.** Put all values in `data/economy.json`.

## 1. Town Hall & slots
- Fixed plots per town: 6 INSIDE the walls and 10 OUTSIDE in the outskirts, 16 in total. Any building can go on any plot. The Town Hall and the Wall don't use a plot.
- Buildable plots by Town Hall level: TH1 (early) 5, TH2 (mid) 9, TH3 (late) 13. With only 6 inside plots, a late-game town always has at least 7 buildings exposed outside.
- Outside plots give +25% output (fertile land) but can be raided. Inside plots are safe until the town is captured.
- No building can be a higher level than the Town Hall, so TH1 allows L1 buildings only.
- Demolishing is free, refunds 50% of the wood and stone, and frees the plot.
- TH2 costs 200W 150S 40I and takes 90s. TH3 costs 500W 400S 120I 100G and takes 180s.
- Storage cap per resource: TH1 300, TH2 800, TH3 2000. A Storehouse adds +300 at L1, +700 at L2, +1500 at L3.
- The top bar shows plots used, e.g. "Plots 4/5".
- Nothing produces anything until its building exists, and the Town Hall itself produces nothing. The only flat income is taxes: 0 at TH1, 1 gold/min at TH2, 2 gold/min at TH3.

## 2. Resource buildings (output at L1 / L2 / L3; outside plots add 25%)
PRODUCTION buildings, the main income:
- Woodcutter: wood 6/12/20
- Quarry: stone 6/12/20
- Iron Mine: iron 4/8/14
- Farm: grain 8/16/26

ECONOMIC buildings give a little of their resource plus gold:
- Sawmill (wood), Stonemason (stone), Foundry (iron), Mill (grain).
- Each gives 2/4/6 of its resource (Foundry iron 1/2/4) plus gold 1/2/4.

Example: 2 Woodcutters plus 1 Sawmill at L1 give 14 wood and 1 gold.

Costs (wood/stone/iron/gold) and build times:
- Woodcutter L1: 15/10
- Quarry L1: 20/5
- Farm L1: 15/10
- Iron Mine L1: 20/15
- Every production building: L2 60/40/10, L3 150/120/40/30. Times are 20s (L1), 45s (L2) and 90s (L3).
- Every economic building: L1 30/25/5, L2 80/60/20, L3 180/150/50/40. Times are 30s, 60s and 120s.

## 3. Other buildings
All use a plot. L2 needs TH2 and L3 needs TH3. Costs are W/S/I/G.
- **Barracks:** L1 30/30 unlocks Footman and Spearman. L2 80/80/20 unlocks the Trained versions. L3 200/200/60/40 gives -25% train time and +1 army cap.
- **Archery Range:** L1 40/20 unlocks Bowman. L2 90/60/25 unlocks Crossbowman and Skilled Bowman. L3 200/150/60/40 unlocks Skilled Arbalest.
- **Siege Workshop** (needs TH2): L1 120/100/40/20 unlocks the Catapult. L2 (TH3) 250/200/80/60 unlocks the Siege Engine. Maximum level is 2.
- **Blacksmith:** weapons, armour and tools research tiers 1-3, one tier per Blacksmith level. L1 40/40/10, L2 100/100/30/20, L3 220/220/80/60.
- **Market:** Quick Swap at 3:1 (2:1 at L3), plus Exchange access. L1 50/30, L2 120/80/0/20, L3 250/180/0/60.
- **Embassy** (needs TH2): alliance slots, 1 at L1 and 2 at L2. L1 80/80/0/30, L2 160/160/0/80.
- **Watchtower:** intel L1 to L3 (section 8). L1 40/60, L2 120/160/40/40, L3 250/300/80/120.
- **Storehouse:** L1 30/20, L2 70/50/10, L3 150/120/30/20. At L2 and above it also works as the Hideout, protecting 15% of stock from raids.
- **Wall** (no plot): L1 20/60, L2 40/200/40, L3 0/500/120/60.

## 4. Raids under the slot system
- Raiders loot from the town's stock, with the Hideout share protected.
- They can BURN outside buildings only, at 8s per building. A burned building produces nothing until repaired.
- Repair costs 50% of the building's last upgrade cost, gold included, and takes half its build time.
- Inside buildings are only lost when the town is captured, and a capture lowers every building by 1 level, down to a minimum of L1.

## 5. Game speed
The speeds are 1x, 2x and 4x (4x replaces 3x), on the 1, 2 and 3 keys.

## 6. Units
Costs are grain / iron / wood / stone / gold. Upkeep is per minute. Combat stats stay as in GDD section 4. Cheap units cost about 1/10 of the elites.

| Unit | Cost | Upkeep | Train |
|---|---|---|---|
| Footman | 6 / 2 | 0.2 grain | 8s |
| Spearman | 6 / 3 | 0.2 grain | 8s |
| Bowman | 8 / 2 | 0.2 grain | 10s |
| Trained Footman | 15 / 10 / 0 / 0 / 8 | 0.5 grain + 0.1 gold | 15s |
| Trained Spearman | 15 / 12 / 0 / 0 / 8 | 0.5 grain + 0.1 gold | 15s |
| Crossbowman | 12 / 15 / 10 / 0 / 10 | 0.5 grain + 0.15 gold | 18s |
| Skilled Bowman | 15 / 8 / 15 / 0 / 15 | 0.5 grain + 0.15 gold | 18s |
| Skilled Arbalest | 25 / 30 / 20 / 0 / 30 | 0.8 grain + 0.3 gold | 25s |
| Catapult | 0 / 20 / 40 / 30 / 25 | 1 grain + 0.3 gold | 40s |
| Siege Engine | 0 / 60 / 100 / 60 / 60 | 1.5 grain + 0.6 gold | 60s |

Shortfalls:
- Grain at 0: one unit deserts every 10s, cheapest units first.
- Gold at 0: units that draw wages fight at -30% damage and no new units train. After 60s unpaid, one of them deserts every 15s.

## 7. Gold sinks
Gold income comes from economic buildings (1 to 4 each), taxes at TH2 and TH3, raid loot, and Market and Exchange sales. The sinks:
- Skilled and siege units, both purchase and wages.
- L3 building upgrades and TH3.
- Watchtower L2 and L3, plus the intel research (section 8).
- Repairing burned buildings.
- Alliances: 30 gold to propose, plus 1 gold per minute tribute to each ally (relations drop 5 per minute while it goes unpaid).
- Rush construction: 1 gold per 5 seconds remaining, then the job finishes instantly.
- Buying at the Exchange.
- Blacksmith tier 3 research: 40 gold each.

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
| L4 | Spy Network: research at the Watchtower, 150 gold, needs L3 | exact unit counts; each rival's Town Hall level, the buildings on their plots and an estimate of their stock | | click an enemy town to inspect it |
| L5 | Royal Cartographers: 250 gold, needs L4 | reports every 5 minutes with live data, and AI intent ("The Warlord plans to raid Greywatch") | | |

Allies share their intel level with you. Each AI acts on its own intel level, which follows its Watchtower level.

## 9. Pacing target for the first 5 minutes (1x, Normal)
- 0:00: start with 50 of each resource, 20 gold, 4 footmen and TH1 (0/5 plots). Build a Woodcutter and a Quarry outside, leaving 15 wood and 35 stone.
- 0:20: wood and stone start flowing at 7.5 per minute each.
- About 1:30: build a Farm, so grain starts flowing.
- About 3:00: build an Iron Mine, so all four resources are flowing.
- About 4:30: build the Barracks. Plots are now 5/5, so you have to choose.
- By 5:00: train the first 3 to 4 cheap units. The next choice is a Storehouse or an economic building.
- The AI grace period ends at 6:00.
- Target TH2 at around 12 to 15 minutes, TH3 at around 28 to 32 minutes, and a full match of about 45 minutes.

## 10. Build phases
- **E1, slots and economy** (Claude Opus, extended thinking)
  - Scope: data-driven building definitions in `data/economy.json`, the 6+10 plots per town, Town Hall levels with plot caps and level caps, production and economic outputs, the outside bonus, costs, build and upgrade, demolish, storage, the 0-production start, taxes, raid burn and repair under the new rules, the 1x/2x/4x speeds, and the AI economy rewritten to use plots.
  - UI: clicking a plot opens a Build grid, with disabled reasons such as "Plots 5/5" or "Needs Town Hall 2".
  - Acceptance: the 5-minute pacing plays out; plot and level caps are enforced; burned outside buildings stop producing; GUT tests cover outputs, caps, costs and demolish.
- **E2, units and gold** (Claude Opus with extended thinking, or Sonnet with low thinking if E1 sets the patterns cleanly)
  - Scope: the unit table, grain and gold upkeep, the shortfall rules, all the gold sinks, Blacksmith tier costs, and AI military spending under the new costs.
  - Acceptance: tests cover the costs, wages, desertion and rush maths; an AI vs AI simulation runs 45 minutes without bankrupting itself.
- **E3, intel and fog** (Claude Opus, extended thinking)
  - Scope: fog of war, intel levels 0 to 5, the advisor report with its 5-minute-old snapshot and the power formulas, the report modal and log entry, enemy town inspection, and the AI using intel.
  - Acceptance: each level reveals exactly what the table in section 8 says (covered by tests), and the first report arrives at 10:00 game time at every speed.

## Assumptions
- Capture lowers buildings by at most 1 level, down to L1.
- A Storehouse at L2 or higher works as the Hideout, protecting 15% of stock from raids.

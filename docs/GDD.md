# Lumbria: Crowns & Roads — GDD (Game Designer, prototype values, tune later)

> Armies, orders, map combat and UI are redesigned in [docs/REDESIGN_ARMIES_UI.md](REDESIGN_ARMIES_UI.md); economy, build slots, currency, market prices and unit costs are redesigned in [docs/REDESIGN_ECONOMY_SLOTS.md](REDESIGN_ECONOMY_SLOTS.md). Where they differ, those docs win.

## 1. Pillars
- Cosy but cutthroat town economy; every upgrade matters.
- Armies march along real roads; you can see them coming; timing is the game.
- TABS-lite battles: readable, a bit chaotic, fun to watch.
- Trade and alliances (Catan feel) matter as much as swords.
- 30–45 min matches. Player + 3 AI towns; hold 3 towns to win.

## 2. Resources
> **Superseded by Phase E1** (section 19 and `docs/REDESIGN_ECONOMY_SLOTS.md`): plots, Town Hall caps, no Houses / Warehouse / Granary / pop. Sections 2, 3 and 18.1-18.2 are kept as history.

Wood, Stone, Iron, Grain + Gold. Warehouse (wood/stone/iron) and Granary (grain) have caps; Gold uncapped in Treasury.
50/50 rule: half of each resource from OUTER fields (outside walls, 8 plots, 2 per resource: Woodcutter, Quarry, Iron Mine, Farm; L1–10; 1.6/min at L1, x1.35 per level; raidable/burnable), half from INNER workshops (Sawmill, Masonry, Foundry, Mill; L1–5; each level adds output = average of its two fields, capped by level; safe unless town falls).
Grain upkeep per unit; at 0 grain one random unit deserts every 10 s.
Gold: taxes 0.1 gold / 10 pop / min (x1.2 if grain surplus positive); Market/Exchange sales; raid loot. Spent on elite units, upgrades, alliances.
Tools (Blacksmith tiers 1–3): Axes +15/30/45% wood; Picks same for stone & iron; Ploughs same for grain.

## 3. Buildings (inside walls)
Cost = base x 1.6^level; build time = 12 s x 1.5^level. One build queue (+1 at Town Hall 3).
- Town Hall L1–5: caps other buildings at TH level x2; +10% build speed/level.
- Houses L1–10: +20 pop cap/level; each building level costs 2 pop.
- Warehouse & Granary L1–10: cap 80 x 1.4^level. Hideout (Warehouse L3+) protects 15% of stock from raids.
- Wall L0–5: HP 0/1500/3000/5000/7500/10000; defenders +10%/level armour and ranged accuracy; L3+ only Siege Engine can breach.
- Military L1–4 (replaces the Barracks and Archery Range, §24): footman, spearman, slinger, bowman L1; trained footman/spearman, skilled bowman and crossbowman L2; skilled arbalest L4.
- Siege Workshop L1–2: catapult L1, siege engine L2; needs the Town Hall at its max level (TH3).
- Blacksmith L1–3: Weapons (+10% dmg/tier), Armour (+2/tier), Tools.
- Watchtower L0–4: intel (sec 6).
- Market L1–3: L1 unlocks the trade board, Market swaps and the Exchange; L2 adds price trends and larger limits, L3 adds Bulk Sell. Buildable at Town Hall 1 (L1 15 wood + 10 stone, 10s).
- Embassy L1–3: alliances, 1/2/2 ally slots.

## 4. Units (cost W/S/I/G + gold, upkeep grain/min, HP, armour, damage, range, accuracy, speed m/s, carry, train time, req)
- Footman 0/0/2/0 +5g, 0.6, 100, 2, 11–15, melee, -, 5, 4, 4s, Military 1
- Trained Footman 6/3/6/2 +1g, 0.1, 140, 4, 14–18, melee, -, 5, 5, 30s, Barracks 3
- Spearman 2/0/1/0 +5g, 0.6, 110, 3, 10–14 reach 2 m, strikes first, x2 vs siege, 5, 3, 4s, Military 1
- Trained Spearman 7/2/7/2 +1g, 0.1, 150, 5, 13–17 reach 2 m, x2 vs siege, 5, 4, 32s, Barracks 3
- Bowman 4/0/0/0 +7g, 0.6, 75, 0, 8–12, 20 m, 58%, 6, 2, 5s, Military 1
- Skilled Bowman 8/0/4/2 +1g, 0.1, 80, 1, 10–14, 24 m, 70%, 6, 3, 30s, Range 3
- Crossbowman 4/0/4/0 +10g, 1.2, 90, 3, 18–24 every 2.4 s, 18 m, 72%, 4.5, 3, 6s, Military 2 (ignores 40% armour)
- Skilled Arbalest 7/2/11/2 +2g, 0.2, 110, 4, 26–34 every 3 s ignores 50% armour, 22 m, 80%, 4, 3, 40s, Range 4
- Short-range Catapult 3/3/3/0 +5g, 2.0, 200, 2, 60 to units (2 m splash, falloff, max 4 hit) or 150 to walls/buildings, 30 m, 40%, 3, 0, 8s, Siege 1; can't breach walls L3+ alone
- Siege Engine (covered ram) 20/16/20/0 +40g, 3.0, 450, 8, 300 to walls/gates/buildings only, melee, 2.5, 0, 20s, Siege 2
Combat: damage = uniform roll - armour (min 1). Real projectiles; a miss deviates and can hit someone else. Units target nearest enemy. Spears beat melee charge, archers beat slow units, catapults beat clumps, melee beats archers once closed. Wall defenders +25% range, -50% ranged damage taken. Gate HP = 40% of wall HP, default breach point. Combat v2 counter matrix, free volleys, stances and battle reports: section 23 (`data/combat.json`).

## 5. Marches, raids, captures
Road graph: 4 towns (one per quadrant), 2 neutral forts at crossroads, central Lumbria Exchange (neutral market). Army speed = slowest unit; ETA = path length / speed.
Send: pick units + mode RAID or CAPTURE. Recall allowed until 75% of path covered.
Armies (redesign Phase A): trained units wait in the GARRISON; New Army takes units from it into a named army ("1st Army"...) that forms up in the town square. Army cap per town 2, +1 per Military level from L3 (L3 = 3, L4 = 4, max 4). Orders: ATTACK, RAID (auto RETURN with loot), DEFEND OUTSKIRTS (outskirts defenders fight arrivals first, no wall bonus), DEFEND WALLS (joins the garrison behind the walls; idle armies in the square do too), RETURN, HALT (holds on the road, defends in road meetings), RETREAT (x1.2 march speed). No order change once an ATTACK/RAID march passes 75%. Marching column 2 abreast, 1.5 m spacing.
Defender on warning: MEET ON ROAD (pick intercept node, no walls; win = outskirts safe) or HOLD AT TOWN (wall bonus, outskirts exposed; a raid never assaults walls; raiders plunder fields while wall archers shoot those in range).
Raid result (attacker wins or town holds inside): loot stock up to total carry (not the 15% Hideout share), steal 8% of the current treasury per raided tile (max 3 tiles per town visit; silver ignores carry, never negative), scaled by the owner's raid reward %. EVERY successfully raided outer tile (8 s without being driven off) burns, even when its stock is empty; burned = 0 output until repaired at 50% of the last upgrade cost. Repair downtime equals the defender's next Town Hall build time, split 60% smoulder + 40% repair (TH1 54s + 36s, TH2/TH3 108s + 72s). Survivors walk home with loot.
Capture: breach gate/wall, defeat garrison, hold Town Hall square with >=10 units for 60 s (banner raise; defender may counterattack). Success: town is yours, every building -1 level, stock halved.
Forts: neutral, 20 units, L2 wall, no economy. Owner gets +10% production, forward base. Don't count toward win.

## 6. Military intelligence (Watchtower)
- L0: "Attack incoming!" with ETA ±50%.
- L1: exact ETA + attacker identity.
- L2: relative size band (Smaller/Similar/Larger/Overwhelming vs your garrison).
- L3: composition (infantry/ranged/siege %) + mode (Raid/Capture).
- L4 (Spy Network research at a Watchtower L3): exact unit counts; each rival's Town Hall level, plot buildings and an estimate of their stock; click an enemy town to inspect it. Army sight stays map-wide (from L3).
- L5 (Royal Cartographers research, needs Spy Network): advisor reports every 5 minutes with live data and AI intent lines.
Allies share intel at their own level (including L4 / L5 research). See section 20.

## 7. Trade and alliances

**Issue #232: one Market screen.** Players trade on a single Market screen (Trade button, the Market building, or any top-bar resource chip). One row per resource: you have X, Sell 10 price, Buy 10 price, [Sell 10] [Buy 10]. Nothing scrolls.

1. Open the Market and press Sell 10 to turn spare goods into gold at once.
2. Press Buy 10 to spend gold; the goods arrive by cart from a lord's town.
3. Prices move: plenty makes a resource cheap, shortage makes it dear.

Numbers (`data/economy.json` → `market.desk`): lot 10; Sell pays `sell_share` 0.5 of the order-book going rate, never below the Bank's 1g per 8 units. Buy fills from the cheapest lord asks (by caravan), then the Bank at 1.5g/unit. The AI and the human-like bot use the same `Game.market_sell` / `Game.market_buy`. The order book, Bank and trade board stay underneath; a lord's board offer reaches the player as a single line with Accept / Decline (LordFeed `DealRow`). Place Trade, the Bank tab, the offer strip and the chip popovers are removed.
- Trade board (open Market → Trade, or press K to place an offer): Place Trade opens a panel with "I'll give" and "Give me" resource pickers. It needs a Market; the trader level is the Market level (0 with no Market, where posting and taking are blocked with "Build a Market"). L1 lot size 1, steps 1/5, max offer 30 and 3 open offers (90 s); L2 lot size 2, steps 1/5/10, max offer 80 and 5 offers (120 s); L3 lot size 3, steps 1/5/50, max offer 200 and 7 offers (150 s). The lot size is applied to BOTH sides of the ratio. Ratios are 1:1, 2:1, 1:2, 3:1, 1:3, 3:2 and 2:3 (give:want). Offers are rounded down to whole lots; there is no remainder lot. The give side is escrowed when posted, so it cannot be spent twice, and cancelling refunds the unsold lots. One click on a rival offer buys exactly one lot; a click on your own offer withdraws it. If the buyer's store (or the seller's store for the payment) cannot hold a whole lot, the lot is rejected and nothing is charged. When a lot sells the seller earns 20/25/30% of its market value in silver by Market level; taking a lot earns the taker 10/13/16% (no fee). Both bonuses share a rolling 60 s cap per town of 40 s / 80 s / 150 s; past the cap the bonus is 0. The neutral Lumbria Merchants' Guild keeps up to 4 small 5-10 unit offers on the board (refreshed every 20 s, 90 s lifetime, infinite stock); taking one needs Market L1 and earns the taker bonus, the guild earns nothing. AI rivals post fair-ish surplus-for-deficit offers and buy lots once they have built a Market (around 3:00).
- Direct Market offers: post to AI towns (e.g. 20 wood for 10 iron); AI accepts if it matches its deficit and isn't hostile. Needs a Market. 2 merchants per Market level, 50 carry each; merchants walk roads.
- Fixed swap at any Market: 3:1 any resource, 2:1 at Market L3. No Market means no swap.
- Lumbria Exchange: needs a Market. Buy/sell produced resources at the shared market mid in silver (10 silver = 1 gold), with a 5/3/1% spread at Market L1/L2/L3: buy rounds up, sell rounds down. Each town may buy+sell only its Market's volume per game minute (L1 40, L2 100, L3 250; a rolling 60s window, 0 without a Market) and is blocked with "Exchange volume used" when spent. L2 unlocks a 120 s price-trend view; L3 unlocks Bulk Sell (up to 50 of one resource at the mid price, no spread, once per 60s). Base prices in `data/economy.json` `market`: wood 10s, stone 10s, iron 20s, grain 10s, clamped 0.7–1.5x base and mean-reverting toward base. Buying fills only the room left in the store and charges only that amount.
- Bank (town centre, Market L1): the Exchange sell side. It posts a standing BUY price per resource (the Exchange sell price), lists Sell 1/5/10/Max buttons in a small panel, and shares the Market spread and the rolling Exchange volume cap. It occupies no plot. The AI uses the same Bank and caps.
- Coins: the treasury is two balances, whole gold and 0..100 silver (10 silver = 1 gold). Silver above 100 auto-converts in 10s -> 1g steps, so silver ends in 0..100; gold is unbounded. Payment spends silver first, then breaks gold coins and keeps the change; a short treasury blocks with "Needs Xg Ys". Early units and RAID sends are silver-priced; trained/skilled/siege units and CAPTURE sends are gold-priced at the same purchasing power. The top bar shows Gold and Silver separately plus the net rate. New games start at 20g + 100s (300s value).

## 7b. Alliances
Propose at Embassy for 10 gold; slots 1/2/2 by Embassy level. AI relations -100..+100, accepts at >= +30. Fair trade +5, gift +1 per 5 resources, raiding that AI -50. Allies can't attack each other, share intel at their Watchtower level, can send reinforcements along roads that defend as your own. Raiding an ally breaks the alliance and drops all AI relations with you by 60.

## 8. AI rivals
- The Baron (blue): turtle builder; rushes walls + Watchtower, trades a lot, attacks only with overwhelming odds.
- The Warlord (red): early raider; targets weakest/least-defended town, burns fields, rarely allies.
- The Merchant (gold): trade economy; allies easily, mixed armies, goes after neutral forts.
Loop every 15 s: 1) fix biggest economic deficit, keep grain surplus positive; 2) spend on personality priorities; 3) target by power ratio (own army / target's estimated defence): raid if > 1.05 or target outskirts undefended; capture if > 1.7 and has siege; 4) when warned: meet on road if own army >= attacker estimate, else hold at town.
Difficulty (data/difficulty.json, section 27) multiplies AI production 0.75 / 0.9 / 1.15 and scales AI aggression, starting troops and event harshness. No AI attacks the player in its grace period (Easy 10 min, Normal 6, Hard 4; balance round 6).
(Note: player's team is blue in art; give the Baron a different colour in-game if it clashes, e.g. purple/green.)

## 9. Win condition and start
Win: control 3 of 4 towns (capital counts; forts don't). Lose: capital falls while holding no other town. AI towns can capture each other and the player.
Start: Town Hall 1, Wall 0, Barracks 1, Warehouse 1, Granary 1, 2 Houses, all 8 fields L1, workshops L0, 50 of each resource, 20 gold, 6 footmen.

## 10. Art direction
Warm stylised low-poly medieval, 3/4 isometric camera. Grey crenellated stone walls, square towers, gatehouse, blue banners; timber houses with red-tile roofs; palisades, pines, bushes; dirt battlefields, stone bridges. Chunky readable units: player blue, enemies rust/brown. Arrows visibly in flight, catapult smoke, small fires on hits.

Modelled production sites fit their 7 m pads and feature pines and log piles, a terraced stone pit, a timbered mine entrance with rails, and rows of wheat. Economic and civic buildings use warm stone, timber, and tile with visible tools and work areas. The Town Hall sets the 5,000-triangle building budget. Modular stone panels, square piers and gate states stay below 1,200 triangles each. Wall spans fit nominal 5 m panels to the existing rings, corner and gatehouse piers scale from a 2.4 m shaft width and 4.7 m overall height, and gates scale from a 2.8 m door height.

Footmen, spearmen and bowmen use a single owner-tinted surface, with a 750-triangle budget per figure. Combat formations use a 0.25 LOD bias to switch to their imported lower-detail meshes closer to the camera. Modelled battle figures cast shadows within 60 m of the camera. The 3.2 m army banner scales to the strategic token.

## 11. Suggested phases
P1 map/roads/economy skeleton; P2 buildings/upgrades/build queue/HUD; P3 training, road marching, TABS-lite combat; P4 raids/captures/walls/warnings/intel/recall; P5 AI/Market/Exchange/alliances; P6 win/lose flow, balance, polish.

## Assumptions to confirm with Super PantMan
Only towns count toward win (not forts); resources wood/stone/iron/grain + gold; AI can capture player's town.

## 12. Prototype numbers added in phase 1
Data lives in `data/*.json`; these are the values picked where the sections above leave a gap.
- Base costs (W/S/I/G, gold 0), cost = base x 1.6^current level: Town Hall 8/8/6/4; Houses 6/4/1/3; Warehouse 6/6/3/1; Granary 6/4/2/1; Hideout 6/10/4/2; Wall 10/15/6/3; Barracks 10/8/9/4; Archery Range 12/6/7/4; Siege Workshop 15/15/12/6; Blacksmith 8/10/15/4; Watchtower 10/12/4/3; Market 6/4/3/4; Embassy 12/12/6/8; Sawmill 6/10/6/4; Masonry 12/4/6/4; Foundry 11/9/3/5; Mill 10/8/6/2; Woodcutter 3/4/4/2; Quarry 4/2/4/2; Iron Mine 5/4/2/2; Farm 4/4/4/1.
- Build time = 12 s x 1.5^current level / (1 + 0.1 x Town Hall level).
- Requirements: Hideout needs Warehouse 3; Archery Range and Blacksmith need Barracks 1; Siege Workshop needs Town Hall 3 + Barracks 2; Market has no requirement (buildable at Town Hall 1); Embassy needs Town Hall 2 + Market 1. Every workshop level needs both of its fields at L2+. Inner buildings (not Town Hall) are capped at Town Hall level x 2; fields only at L10.
- Population counts inner building levels only (2 pop each) plus 1 per unit; outer fields cost no pop. Houses can always be upgraded even at the pop cap. Start pop: 6 levels x 2 + 6 footmen = 18 / 40.
- Houses is one building whose level is the house count; the start "2 Houses" is Houses at level 2.
- Inner workshop output per level is the average of its two fields, capped at their sum (so L2 already matches the fields while both are equal; higher levels help when one field lags or is burned).
- Attack interval where the GDD gives none: melee 1.0 s, bows 1.5 s, catapult 4.0 s, siege engine 4.0 s (phase 3 values). Melee range 1.2 m, spears 2.0 m.
- Owner colours: player blue, Baron purple, Warlord red, Merchant gold. Town names: Ashford (player), Greywatch (Baron), Redmoor (Warlord), Goldhaven (Merchant). Forts: Westmarch, Eastmarch.

## 13. Prototype numbers added in phase 2
Data lives in `data/units.json` (`trained_at`, `military`, `research`).
- Training: one queue per Barracks / Archery Range / Siege Workshop, up to 30 batches, batch size 1–50. Units train in parallel up to the building's slot cap (5/10/15 by level); finished units join their army. Cost is paid on queue; cancel refunds the untrained share. Train time = units.json time x (1 - 5% per building level above the requirement). Queued units reserve 1 pop each; units out marching still cost pop and grain upkeep.
- Blacksmith research: Weapons (+10% damage/tier), Armour (+2/tier), Tools (sets Axes, Picks and Ploughs to that tier). Tier N needs Blacksmith N. Cost 15 wood / 10 stone / 20 iron / 2 gold x 1.8^(N-1); time 60 s x 1.5^(N-1). One research at a time.
- Marching: army speed = slowest unit (m/s) x 0.32 map scale, so Ashford to Westmarch Fort (73 m of road) takes about 46 s and to Greywatch (144 m) about 90 s with footmen.
- Placeholder battle resolver (replaced in phase 3, see section 14): power = sum of count x hp x average damage (Blacksmith tiers included), defenders holding at a town x (1 + 10% per wall level), each side x random 0.9–1.1. Higher power wins; the loser is wiped out and the winner keeps sqrt(1 - loser/winner) of each unit type. A capture against Wall L3+ without a Siege Engine always fails.
- Raid loot: 8% of the current treasury per raided tile (max 3 tiles per town visit, scaled by raid reward %, silver ignores carry), plus wood/stone/iron/grain in proportion to what is lootable (stock minus the 15% Hideout share when a Hideout is built) within total carry. Every raided tile burns for 8 s and produces 0 until repaired.
- Capture: attacker wins with >= 10 survivors; survivors become the garrison, every building and field drops 1 level (not below its minimum), stock is halved, build/training/research queues are cleared. Fewer than 10 survivors walk home.
- Forts: 8 footmen, 6 spearmen, 6 bowmen, Wall L2. Each fort held gives every town of that owner +10% production.
- Repair of a burned field: 50% of its last upgrade cost, resources only. Downtime is the defender's NEXT Town Hall level build time (`raid_downtime.mult` x `town_hall.levels[n].time`, max level at the cap), split 60% smoulder + 40% repair: TH1 45s (27s + 18s), TH2 75s (45s + 30s), TH3 75s (45s + 30s). It follows the Town Hall data and the normal game-speed rules.

## 14. Prototype numbers added in phase 3 (battles)
Data lives in `data/units.json` (`military`). Code: `scripts/sim/battle_sim.gd` (`BattleSim`), stepped by `scripts/sim/engagement.gd` (`Engagement`).
- Every battle is a `BattleSim`: individual soldiers on a flat plane, fixed 0.1 s ticks, seeded so the same seed gives the same battle. Road and outskirts fights are live `Engagement`s on the world map (redesign Phase B1), for every army including legacy Send Army raids / captures, which take a RAID / ATTACK order. An attack on a town first fights its Defend Outskirts armies live in the outskirts ring, then the wall / garrison assault is a live SIEGE `Engagement` at the gate (Phase B2, section 14b). There is no instant resolver: every battle is stepped over game time.
- At most 150 soldiers per army (`max_soldiers_per_side`); bigger armies are scaled (each soldier stands for several units, survivors are scaled back).
- Formation: melee front, spears second, ranged behind, siege at the back, 16 per row, 1.4 m apart. Road armies start 30 m apart.
- Soldiers re-pick the nearest valid enemy every 0.5 s, walk at unit speed until in range (melee reach = range + 0.8 m body width), then attack on their interval. Spears are braced (first strike); other melee lose 0.3 x interval when they first engage a spear.
- Damage = uniform roll in [min, max] x Blacksmith weapon bonus x (2 for spears vs siege) - armour x (1 - pierce), min 1. Arbalest pierce 50%.
- Projectiles fly at 32 m/s (arrows), 42 m/s (bolts), 20 m/s (stones). Hit chance = accuracy; a miss lands 1-4 m from the target in a random direction and hits the nearest soldier within 0.7 m of the landing point, friend or foe. Catapult stones hit every soldier within 3 m for 60 - armour, or 150 to the gate.
- Contexts: a town or fort without a wall is fought in the open (ROAD). With a wall: CAPTURE -> TOWN_HOLD / FORT, RAID -> RAID. Wall line with a 5 m gate and 3 front segments x 10 wall-top archer slots (`wall_front_segments`, `wall_slots_per_segment`); gate HP = 40% of wall HP (section 3). Ranged defenders stand on the wall (+25% range, half ranged damage taken, +10%/wall level armour and accuracy, accuracy capped at 95%); other defenders form up 6 m inside the gate (`melee_gate_depth`) and come out once the gate breaks. Melee can't climb: they never target wall archers. Attacker melee hack the gate for 25% of their roll while the wall is below L3; catapults do 150 per hit below L3; at L3+ only the Siege Engine (300 per hit) can break it, catapults just chip it. Catapult stones landing on the wall top also hit the segment for 50% of their structure damage (`catapult_segment_share`); below L3 (or with a Siege Engine alive) a segment at 0 hp opens a BREACH gap like the broken gate.
- RAID with a wall: raiders plunder for 30 s outside; only wall archers and raider archers shoot; then the raiders leave with loot (they win the raid if any survive).
- Ends when a side is dead, when the attackers can no longer breach and no defender can hurt them, or at 180 s on roads / 600 s for a siege (`siege_time_limit`, the defender holds). Morale retreat: see the redesign spec 1.4.
- Road meetings: two hostile armies on the same road edge within 4 m fight a ROAD battle there. The waiting (intercepting) or homeward army defends. The winner keeps its mission (an interceptor goes home), the loser's survivors go home. A pair of armies only fights once. `Game.intercept(army_id, from_town, node_id, units)` sends a defending army to wait at a road node until that army is met or turns back.

## 14b. Phase B2: sieges, capture ring, far sim (docs/REDESIGN_ARMIES_UI.md 1.6, 1.7)
- An ATTACK order arriving at a town or fort with no Defend Outskirts army left starts a live SIEGE `Engagement` at the gate (the gate faces the map centre). The garrison leaves the square for the walls (still counted in upkeep / population): ranged into the wall-top slots, which bend round the corners onto the real wall, melee 6 m inside the gate. DEFEND WALLS armies and idle armies in the square join the defenders; armies arriving later join their side. Wall defenders never break (no morale retreat at home). Attackers deploy 30 m outside the gate (`siege_deploy_distance`).
- Breach: the gate (or a segment) at 0 hp swaps the town's gate for `wall_gate_broken` (or the segment for `wall_breach`, ModelLibrary ids with primitive fallbacks) with dust, and melee from both sides fight through the 5 m gap.
- Capture ring (ATTACK only): once the gate is open and no defender is left inside the walls (wall archers don't count), or attackers stand in the 8 m ring on the Town Hall (`capture_radius`), a 60 s banner ring starts (`capture_time`). It only runs while attackers are in the ring and pauses while any defender is in it. When it completes the town flips (section 13: the strongest attacking army needs >= 10 survivors, every building -1, stock halved). An AI lord's survivors become the garrison; the player's formed army stays a selectable army stationed in the captured site on Defend Walls (its units stay on its home town's books, issue #150). The old owner's armies raised in a captured town are re-homed to its nearest remaining town. Otherwise the army walks home. The broken gate is repaired when the siege ends.
- Far sim: an engagement more than 140 m from the camera focus (`far_view_distance`) runs the same rules on a 0.2 s (5 Hz) tick (`far_tick`) and draws no projectiles. GUT checks near vs far win rates over 200 seeds stay within 10%.
- Rendering: one MultiMesh per unit type per team per battle (ModelLibrary `unit_<id>` meshes when present), pooled projectile MultiMeshes per kind on a ballistic arc. See section 23 for the battle detail distances.
- Stress test: main menu "Stress test" (small debug button), `?stress=1` on the web build (auto-starts from the main menu once per session) or `-- --stress` opens a 300-soldier wall assault and logs FPS once a second (`[stress] ...`).

## 15. Prototype numbers added in phase 4
Data lives in `data/ai.json` (AI, diplomacy, trade) and `data/units.json` (`military`).
- Warnings: every RAID / CAPTURE sent at a town raises a warning (red banner, event log line, red pulsing marker under the army). Forts are not warned. A warning ends when the army arrives, is beaten or turns home.
- Intel and army visibility now follow the Phase E3a rules in section 20.
- Meet on road: the banner offers all or half of the threatened town's garrison and an intercept node from the attacker's remaining path (nearest to the town first). Uses `Game.intercept`. Hold at town is the default.
- AI loop every 15 s game time: defend (meet on road if own garrison power >= attacker estimate; estimate by its own intel level, see section 20), fix the lowest-stock resource field (grain first when grain net <= +0.1/min), one weighted build pick, one weighted train batch (only while grain net >= +0.3/min, batch 1–5, sized grain_net / 0.2), then attack. Power = sum count x hp x average damage; defence = garrison power x (1 + 10% per wall level), as far as its intel shows it (section 20). Strike force = army_share of the garrison (Baron 0.7, Warlord 0.9, Merchant 0.7), at least 5 units, one army out at a time. Raid if ratio > max(1.05, personality attack ratio) or its intel (L4+) shows the target has no garrison; capture if ratio > 1.7 (and > the personality ratio) and it has siege (forts are only captured). Personality attack ratios: Baron 1.8, Warlord 1.1, Merchant 1.3. Warlord targets the lowest defence and burns fields; the Merchant goes after forts. No AI target is the player before 300 s.
- Difficulty multiplies AI production: Easy 0.75, Normal 0.9, Hard 1.15 (`Town.production_mult`; balance round 7).
- AI diplomacy: relations between AIs drift by sign(sum of their ally biases) each loop (Baron +10, Warlord -20, Merchant +25); two positive-bias AIs ally at >= +30. AI rivals post fair-ish board offers from surplus for their deficit (chance `ai_offer_chance` per loop) and buy one lot from a player offer when they want it (`ai_buy_chance`). The old pop-up 150-for-120 AI offer is retired; the trade board replaces it.
- Market: 2 merchants per level x 50 carry caps a direct offer. Prototype: trades are delivered instantly (no walking carts yet). A Market is needed for direct offers. AI accepts a direct offer when relations >= 0, it keeps 5 spare of what it gives, the offer is fair (give value >= 0.8 x want value at Exchange base prices), and it needs what it gets (its deficit or it has less of it). A fair trade gives +5 relation. Fixed swap 3:1 (2:1 at Market L3). The trade board (section 7) is the primary path; its offers use escrow.
- Exchange: uses the shared market mid in `Market` (docs/REDESIGN_ECONOMY_SLOTS.md section 11), clamped 0.7–1.5x base; buy = mid x (1 + spread/2) rounded up, sell = mid x (1 - spread/2) rounded down, with spread 5/3/1% at Market L1/L2/L3. There is no instant fee; buying never clamps goods away, it fills the room left and charges only for that amount. L3 Bulk Sell uses the mid price for up to 50 units once per 60s.
- Alliances: 10 gold per proposal (paid even if declined), accepted at relation >= +30, slots 0/1/2/2 by Embassy level. Gifts +1 per 5 resources. Sending a raid or capture at an AI costs -50 with it; at an ally, the alliance breaks and every relation drops by 60. Breaking an alliance by hand costs -20 with that AI. Allied REINFORCE armies join the ally's garrison.
- Win: hold 3 towns. Lose: hold none. The map pauses on the end screen.
- Catapult friendly fire: missed stones deviate half as far (0.5x miss offset), and friendly soldiers inside the splash are hit only 25% of the time.
- Catapult splash vs units (Phase C-b balance pass, for Game Designer review). Before: every soldier within 3 m took the full 60 damage, so one stone into the packed gate defence after a breach hit 8-12 men at once. After: radius 2 m (`splash_radius`), damage falls off linearly from 100% at the impact to 40% at the rim (`splash_falloff_edge` 0.4), and only the nearest 4 soldiers are hit (`splash_max_victims` 4). Structure damage (150 to walls/gates) is unchanged.

## 16. Prototype numbers added in redesign Phase B1 (real-time map combat)
- Road encounters: hostile (not allied) armies within 25 m on the same road edge or node stop, 2 s deploy, then fight in place with the TABS-lite rules (`Engagement` wraps a ROAD `BattleSim`). Battle line: melee front, spears 1.6 m behind, ranged 8 m behind, siege 12 m behind. Engagement ring 40 m: armies entering it join (allies on their ally's side; idle and wall armies in a town square don't). Winner re-forms for 3 s, then resumes its order. Long game steps are sliced into 0.5 s so armies can't walk through each other.
- Morale: an army auto-retreats at 25% strength or less unless "Fight to the last" is on. Its soldiers turn for 0.6 s (no attacks) and stay hittable for 3 s (free hits), running at +20% speed; then the army leaves the battle with order RETREAT (+20% march speed). Fleeing or beaten armies drop their loot; the strongest victor recovers it (banked at once when fighting at home, otherwise carried).
- Outskirts: the ring reaches 45 m from the town centre (walls at 19 m, field plots at 30 m; scaled to the prototype map). A RAID army leaves the road on entering it, walks to its target outer plots (up to 5 across towns for an explicit raid order; the default picks the 3 richest), and stands 8 s on each. Every raided tile is burned (output 0; downtime equals the defender's next Town Hall build time), even with an empty store or a full carry. One field yields its share of its resource (field level / levels of same-resource fields x stock x (1 - Hideout 15%) x reward%) plus 8% of the current silver, within the raid gold cap. Garrison / wall / DEFEND_OUTSKIRTS archers shoot raiders anywhere in the ring (no Wall needed; +15% damage per Wall level). Raiders walk back to the road and RETURN after their target list.
- Defend Outskirts: deployed armies engage any hostile army in the ring, standing 4 m outside the wall towards the threat (no wall bonus). No looting while one lives.
- Wall archers: garrison ranged units (up to the wall's 31 slots) shoot raiders within 20 m outside the wall: damage/s = count x (mean hit - target armour, min 1) x accuracy / interval x 0.35.
- Time controls: Pause (P), 1x / 2x / 3x (1 / 2 / 3). Orders are allowed while paused. Diplomacy moved to G. Space selects your army and centres on it (issue #144); Period (.) jumps to the latest battle.
- Incoming-attack banner: [Defend Outskirts] [Defend Walls] [Meet on road] send the threatened town's garrison (formed into a new army) or the nearest free home army. Meet on road halts at the first node on the attacker's path the defender reaches 2 s before it, else at the town.

## 17. Phase C-b numbers (menus, settings, polish)
- New Game: difficulty Easy / Normal / Hard (AI production x0.75 / x0.9 / x1.15), AI rivals 1-3 (Baron, then Warlord, then Merchant are active; the rest stay dormant: they grow and hold their walls but never form armies), seed (blank = random; Restart replays the same seed, difficulty and rival count).
- Settings: volume 0-100% (Master bus), UI scale 80-150% in 5% steps (root content scale; every panel, menu and button), edge scroll on/off, hotkey letters on buttons on/off. Saved to `user://settings.cfg`.
- Train cards: click = 1, Shift-click = 5, Ctrl-click = the largest batch you can afford; +5 and Max buttons do the same.
- Site name labels keep a constant on-screen size and fade from full at 95 m camera distance to hidden at 55 m, so they never cover the town view.
- Continue (save/load) is not in yet: the match state (armies mid-march, live battles) needs a proper serializer; the button is left out until then.

## 18. Playtest pass: early economy + trade (branch deepseek/trade-economy-pass)
The formulas did not change: field output = base x growth^level, cost = base x cost_growth^level, build time = base x time_growth^level / (1 + 0.1 x Town Hall level), 8 outer fields + inner workshops, the 50/50 rule and Town Hall caps all stay. Only the tuning values and the trade rules changed.

### 18.1 Start, production and build time
| Value | Before | After |
| --- | --- | --- |
| Start wood / stone / iron / grain | 300 each | **500 each** |
| Start gold | 100 | **200** |
| `field_base_per_min` | 10.0 | **16.0** |
| `field_growth` | 1.35 | 1.35 (unchanged) |
| `cost_growth` | 1.6 | 1.6 (unchanged) |
| `build_time_base_s` | 20.0 | **12.0** |
| `build_time_growth` | 1.5 | 1.5 (unchanged) |

The first field upgrade at Town Hall 1 now costs 1.6x the new bases and takes 12 x 1.5 / 1.1 = **16.4 s** (before: 20 x 1.5 / 1.1 = 27.3 s). All 8 starting fields produce **32/min** of their resource (before: 20/min), so the opening minute is roughly 60% faster.

### 18.2 Base costs (W/S/I/G, cost = base x 1.6^level)
| Building | Before | After | Change |
| --- | --- | --- | --- |
| Town Hall | 120/120/80/60 | **84/84/56/42** | -30% |
| Houses | 80/50/20/40 | **56/35/14/28** | -30% |
| Warehouse | 90/90/40/20 | **63/63/28/14** | -30% |
| Granary | 90/60/30/20 | **63/42/21/14** | -30% |
| Market | 100/80/50/80 | **60/45/30/40** | -40% |
| Woodcutter | 40/60/50/30 | **28/42/35/21** | -30% |
| Quarry | 60/30/50/30 | **42/21/35/21** | -30% |
| Iron Mine | 70/60/30/30 | **49/42/21/21** | -30% |
| Farm | 60/60/50/15 | **42/42/35/11** | -30% |

All other building bases (Hideout, Wall, Barracks, Archery Range, Siege Workshop, Blacksmith, Watchtower, Embassy, the four workshops) are unchanged. The Market requirement changed from **Town Hall 2 -> none**, so it can be built at Town Hall 1 for **15 wood + 10 stone (10s)**; L1 unlocks trading, L2 adds price trends and larger limits, L3 adds Bulk Sell.

### 18.3 Market swaps and the Exchange
| Value | Before | After |
| --- | --- | --- |
| Market swap (L1-L2) | 3:1 | **3:1** |
| Market L3 swap | 2:1 | **2:1** |
| Exchange spread | 0.10 | **0.05** |
| Exchange instant fee | 0.10 | **0.00** |
| Exchange buy | mid x 1.05 x 1.10 | **mid x 1.025** |
| Exchange sell | mid x 0.95 x 0.90 | **mid x 0.975** |

`Exchange.buy`, `Trade.swap`, `Trade.execute` and `Game.gift` now check the receiver's storage room before charging. They never clamp goods away: buy/gift send only what fits, swap/execute reject the whole deal when the received side would overflow.

### 18.4 Trade board policy
| Market level | Lot size (both sides) | Steps unlocked | Max give side per offer | Open offers per owner |
| --- | --- | --- | --- | --- |
| L1 | 1 | 1, 5 | 20 | 2 |
| L2 | 2 | 1, 5, 10 | 50 | 3 |
| L3 | 3 | 1, 5, 50 | 150 | 4 |

- Trader level = **Market level** (0 with no Market). Place Trade and taking lots are blocked with "Build a Market" until L1; there is no Town Hall trader level.
- Ratios (give:want): 1:1, 2:1, 1:2, 3:1, 1:3, 3:2, 2:3. The lot size multiplies both sides, so the ratio stays exact and every lot is a whole number. Example: L2 trader, 12 wood for 12 gold, lot size 2 -> **six clicks of 2 wood for 2 gold**.
- Amounts are rounded down to whole lots when placed (no remainder lot). Changing the ratio keeps the "I'll give" amount and recomputes "Give me"; editing either amount recomputes the other.
- The give side is **escrowed** when the offer is posted. Cancelling refunds the unsold lots. A click on a rival's tile buys exactly one lot; a click on your own tile withdraws the offer.
- Storage cap: if one whole lot would overflow the buyer's Warehouse/Granary (or the seller's store for the payment), the lot is rejected and nothing is charged.
- AI rivals post fair-ish surplus-for-deficit offers on their 15 s loop (Exchange-value ratio closest to 1:1, sized by trader level and spare stock) and buy lots from player offers once they have a Market. Both sides share the Market board and the same `Game.trade_offers` list.
- The tier tables live in `data/economy.json` -> `market.trader` with exactly three rows; the old five-row `max_offer_by_level` / `steps_by_level` tables were removed from `data/ai.json`.


### 18.5 10x numeric rescale (post-#119 playtest, branch deepseek/scale-numbers-10x)
The player reported that "the whole numeric system feels about 10x too high", build costs
included. Subsection 18.1–18.4 are kept as the history of the trade/economy pass; this is the
later rescale. Every resource amount in the economy, trade, units, costs, upkeep and loot was
divided by ~10 and rounded to clean integers (never down to zero: a positive value that would
round to 0 becomes 1, or 0.1 for rates/upkeep). Times, growth multipliers, combat stats,
population/army caps and design ratios were **not** scaled; the 50/50 fields/workshops rule,
swap ratios, spreads, fees, difficulty multipliers, raid shares and starting building levels /
unit counts are unchanged.

| Value | Before (#119) | After (10x rescale) |
| --- | --- | --- |
| Start wood / stone / iron / grain | 500 each | **50 each** |
| Start gold | 200 | **20** |
| `field_base_per_min` | 16.0 | **1.6** |
| `storage_base` (Warehouse/Granary L1) | 800.0 (cap 1120) | **80.0 (cap 112)** |
| `gold_per_10_pop_per_min` | 1.0 | **0.1** |
| `field_growth` / `storage_growth` / `cost_growth` | 1.35 / 1.4 / 1.6 | unchanged |
| `build_time_base_s` / `build_time_growth` | 12.0 / 1.5 | unchanged |
| pop caps, tool bonuses, desertion interval | — | unchanged |

Base building costs (W/S/I/G, cost = base x 1.6^level):

| Building | Before | After |
| --- | --- | --- |
| Town Hall | 84/84/56/42 | **8/8/6/4** |
| Houses | 56/35/14/28 | **6/4/1/3** |
| Warehouse | 63/63/28/14 | **6/6/3/1** |
| Granary | 63/42/21/14 | **6/4/2/1** |
| Market | 60/45/30/40 | **6/4/3/4** |
| Woodcutter | 28/42/35/21 | **3/4/4/2** |
| Quarry | 42/21/35/21 | **4/2/4/2** |
| Iron Mine | 49/42/21/21 | **5/4/2/2** |
| Farm | 42/42/35/11 | **4/4/4/1** |
| Hideout | 60/100/40/20 | **6/10/4/2** |
| Wall | 100/150/60/30 | **10/15/6/3** |
| Barracks | 100/80/90/40 | **10/8/9/4** |
| Archery Range | 120/60/70/40 | **12/6/7/4** |
| Siege Workshop | 150/150/120/60 | **15/15/12/6** |
| Blacksmith | 80/100/150/40 | **8/10/15/4** |
| Watchtower | 100/120/40/30 | **10/12/4/3** |
| Embassy | 120/120/60/80 | **12/12/6/8** |
| Sawmill | 60/100/60/40 | **6/10/6/4** |
| Masonry | 120/40/60/40 | **12/4/6/4** |
| Foundry | 110/90/30/50 | **11/9/3/5** |
| Mill | 100/80/60/20 | **10/8/6/2** |

Units (cost W/S/I/G + gold, upkeep grain/min, carry):

| Unit | Before cost | After cost | Before upkeep | After upkeep | Before carry | After carry |
| --- | --- | --- | --- | --- | --- | --- |
| Footman | 40/20/30/10 +0 | **4/2/3/1 +0** | 1 | **0.1** | 40 | **4** |
| Trained Footman | 60/30/60/20 +5 | **6/3/6/2 +1** | 1 | **0.1** | 50 | **5** |
| Spearman | 50/10/40/10 +0 | **5/1/4/1 +0** | 1 | **0.1** | 30 | **3** |
| Trained Spearman | 70/20/70/20 +5 | **7/2/7/2 +1** | 1 | **0.1** | 40 | **4** |
| Bowman | 60/0/20/10 +0 | **6/0/2/1 +0** | 1 | **0.1** | 20 | **2** |
| Skilled Bowman | 80/0/40/20 +5 | **8/0/4/2 +1** | 1 | **0.1** | 25 | **3** |
| Crossbowman | 50/10/70/15 +10 | **5/1/7/2 +1** | 1 | **0.1** | 25 | **3** |
| Skilled Arbalest | 70/20/110/20 +20 | **7/2/11/2 +2** | 2 | **0.2** | 25 | **3** |
| Short-range Catapult | 150/120/60/30 +20 | **15/12/6/3 +2** | 3 | **0.3** | 0 | 0 |
| Siege Engine | 250/150/150/40 +40 | **25/15/15/4 +4** | 4 | **0.4** | 0 | 0 |

HP, armour, damage, range, accuracy, attack interval, speed, train time and requirements are
unchanged. Blacksmith research cost (W/S/I/G) went from 150/100/200/0/20 to **15/10/20/0/2**
with the same x1.8 growth and 60 s x 1.5 time.

Merchant, trade, diplomacy and AI economy:

| Value | Before | After |
| --- | --- | --- |
| Market `merchant_carry` / `trade.merchant_carry` | 500 | **50** |
| `exchange_reference_stock` | 20000 | **2000** |
| `market.trader.lot_size_base` / `lot_size_per_level` | 1 / 1 (L1 lot 2) | **0 / 1 (L1 lot 1, L3 lot 3)** |
| `market.trader.max_offer_by_level` | [50, 200, 500, 1000, 2000] | **[30, 80, 200] (3 rows)** |
| `market.trader.steps_by_level` | [5] / [5, 50] / [5, 50, 500] / … | **[1, 5] / [1, 5, 10] / [1, 5, 50] (3 rows)** |
| `market.trader.exchange_volume_per_min_by_level` | — | **[40, 100, 250] (rolling 60s window)** |
| `board.ai_min_stock` | 100 | **10** |
| `diplomacy.alliance_cost_gold` | 100 | **10** |
| `diplomacy.gift_per_point` | 50 | **5** |
| `trade.ai_accept_spare_stock` (was hardcoded 50) | 50 | **5** |
| AI grain-upgrade threshold (was hardcoded 1.0) | 1.0 | **0.1** |
| AI grain-train threshold (was hardcoded 3.0) | 3.0 | **0.3** |
| AI batch divisor (was hardcoded 2.0) | 2.0 | **0.2** (`data/ai.json` `economy`) |

`exchange_base`, `exchange_price_scale` 20, spread 0.05, instant fee 0, clamp 0.4–2.5, swap
ratios, board ratios/chances/shares, raid shares and relation penalties are unchanged. The
grain-net thresholds and batch divisor now live in `data/ai.json` under `economy`; the AI reads
them at runtime. The direct-offer spare stock now lives in `trade.ai_accept_spare_stock`.

Place Trade reads its step buttons from `TradeBoard.steps(3)` (the L3 row 1/5/50, clamped for lower tiers) instead of the old hardcoded 5/50/500, and its default amount uses a minimum of 1 rather than 5. The diplomacy
panel's quick amounts scale by the same factor: gift 10, direct offer 20 for 10, Market swap
30, Exchange 10, spin boxes max 500 with a step of 1.


## 19. Phase E1: build slots and resource economy (docs/REDESIGN_ECONOMY_SLOTS.md 1-5, 9)
All values live in `data/economy.json` (buildings, levels, outputs, plots, raid/repair, speeds, start).
`data/buildings.json` and the `economy` / `start` blocks of `resources.json` are gone.

- **Plots:** 8 inside + 12 outside per town; zoned: raw production (Woodcutter, Quarry, Iron Mine, Farm) outside only, economic and civic buildings inside the walls only; Town Hall and Wall use none.
  Buildable plots TH1/2/3: 8/12/16 (top bar "Plots 4/8"). A plot under construction counts as used.
- **Level cap:** no building above the Town Hall's level. Siege Workshop needs the Town Hall at its max level (TH3, §24);
  Embassy needs TH2. All buildings except producers are unique (one per town).
- **Outputs/min** (L1/L2/L3, +25% on an outside plot, 0 while burned or under construction):
  Woodcutter wood 6/12/20, Quarry stone 6/12/20, Iron Mine iron 4/8/14, Farm grain 8/16/26.
  Sawmill / Stonemason / Mill 2/4/6 of their resource, Foundry iron 1/2/4, each + gold 1/2/4.
  Tools (Blacksmith), fort bonus and AI difficulty still multiply.
- **Costs W/S/I/G and times:** as in the spec section 2-3. Production L1: Woodcutter 15/10,
  Quarry 20/5, Farm 15/10, Iron Mine 20/15; L2 60/40/10, L3 150/120/40/30; 20 / 45 / 90 s.
  Economic 30/25/5, 80/60/20, 180/150/50/40; 30 / 60 / 120 s. Other buildings and the Wall use
  30 / 60 / 120 s (not in the spec). TH2 120/80/35 + 8g in 45 s, TH3 120/90/35 + 6g in 75 s.
  **Tuned:** Military (was Barracks) L1 is **10/30** (spec 30/30) so the section 9 order is affordable at 4:30.
- **Build queue:** 3 parallel builds at TH1, 4 at TH2, 5 at TH3 (Round 2: the extra slot keeps repairs from blocking the late Military/Siege Workshop).
- **Demolish:** free and instant, refunds 50% of the wood and stone of all its levels, frees the plot.
  Blocked while the plot has a queued build (cancel first; cancelling a new build frees the plot).
- **Storage:** TH 300/800/2000 per resource + Storehouse 300/700/1500. Gold is uncapped.
  Storehouse L2+ is the Hideout (15% of stock safe from raids).
- **Income:** nothing until built; the Town Hall produces nothing. Taxes 0/1/2 gold/min at TH1/2/3.
  Population and Houses are removed (no pop cap on training).
- **Raids:** raiders loot and burn EVERY built outside plot they spend 8 s on
  (`raid_burn_time_s`); the default target list is the 3 richest, an explicit order can list up to 5 plots across towns. Burned buildings produce / work at level 0 until repaired.
  Repair: 50% of the current level's cost, resources only, uses a queue slot. Downtime = the defender's next Town Hall build time (TH1 45s, TH2/TH3 75s), split 60% smoulder + 40% repair.
- **Capture:** every building -1 level, down to L1 (a Wall at 0 stays 0); unfinished buildings are lost.
- **Units:** gates per §24: Military L2 Trained Footman/Spearman, Skilled Bowman and Crossbowman,
  L4 Skilled Arbalest, Siege Workshop L2 Siege Engine; Military L3
  -25% train time (`train_time_mult`) and +1 army cap, L4 +1 more. Start garrison 4 footmen. Costs/upkeep are E2.
- **Market:** Quick Swap 3:1, 2:1 at Market L3 (`ai.json` `trade.swap_ratio*`).
- **Speeds:** 1x / 2x / 4x on keys 1 / 2 / 3. AI grace period 6:00 (`player_grace_period` 360).
- **AI:** opening 2 Woodcutters, 2 Quarries, Iron Mine, Market, Farm, Military (`ai.json` `opening` + `opening_counts`); then
  production buildings up to `max_producers_by_town_hall` [6, 7, 8] on outside plots; it saves for the
  next Town Hall and stops Bank liquidation/training while saving; repairs burned plots; personality weights pick the rest.
- **Pacing note (Round 4):** the first five minutes play out (tests/test_pacing.gd). Two Woodcutters,
  two Quarries and the Town Hall priority put TH2 at 13-17 min and TH3 at 22-33 min in the 45-minute
  AI harness (median 26); the scripted player build order still reaches TH2 at ~8 min and TH3 at
  ~15-16 min. Round 4 cut TH3 to 120/90/35 + 6g in 75 s and lets the AI save even when no gold
  building is buildable.

## 20. Phase E3: fog, Watchtower intel and advisor reports (E3a + E3b)

Intel tuning lives in `data/economy.json` under `intel`. The working Watchtower level
is the highest across your towns and your direct allies' towns. The resource-only
Watchtower costs are 40W/60S, 120W/160S/60I and 250W/300S/140I.

| Level | Advisor report | Incoming attack warning | Army visibility |
| --- | --- | --- | --- |
| 0 | Your rank on each board | ETA with a fixed 0.5–1.5 multiplier per attack | All town outskirts and roads up to 1 node away |
| 1 | Ranked faction names | Exact ETA and attacker name | Base plus 2 road nodes from each holding |
| 2 | Ranked names, score bands and the diplomacy web | Adds the army size band | Base plus 3 road nodes from each holding |
| 3 | Ranked names, exact scores, trends and diplomacy web | Adds composition and raid or capture | Map-wide, live |
| 4 | Adds exact unit counts per faction and, for each rival town, its Town Hall and wall levels, plot buildings, an estimate of its stock and its exact garrison | Adds exact unit counts | Map-wide, live; click an enemy town or fort and View Intel (V) to inspect it |
| 5 | Every 300 s with live data (no delay), plus AI intent lines ("The Warlord plans to raid Greywatch", "... is marching to capture ...", "... is massing troops at ...") | As L4 | As L4 |

**E3b research (`intel.research`).** L4 and L5 are research at a Watchtower L3, in the
town's one research slot (shared with the Blacksmith). Resource-only costs:
Spy Network 60W/60S/30I (150), 90 s, needs Watchtower 3; Royal Cartographers
100W/100S/50I (250), 150 s, needs Spy Network. A town provides the research level only
while its Watchtower is still at L3 (a capture that knocks it to L2 drops it to L2).
`territory_road_hops` is `[0, 2, 3, 3, 3]` and is clamped to its last entry, so any level
at or above `map_wide_level` (3) stays map-wide. Inspect stock estimates are rounded to the
nearest `stock_estimate_step` (25). When the player reaches L5 the next report comes at most
300 s later and every report after it is live, 300 s apart. The first report is still 10:00.

**AI intel.** Each AI gets its own filtered advisor report at every delivery
(`Game.ai_reports`) and uses `Game.intel_level(owner)`. Its target defence is exact only at
L4+. Below that it estimates a rival site's garrison from its own report (L3: exact
military score, L2: band midpoint with the top band at 1.5x the last cutoff, L0-L1 or before
the first report: 4 footmen, the starting garrison) split across the sites that faction holds,
with an assumed wall of L0; neutral forts use their published starting garrison and wall from
`data/map.json`. Below L4 it never treats a garrison as known-empty. When warned it estimates
the attacker as exact units (L4+), the size band midpoint (0.5 / 1.0 / 1.8 / 3.0) x its
garrison count x a footman (L2-L3), or the sighted column size x a footman (L0-L1). It only
meets an attacker on the road when that army is in its sight; otherwise it holds the walls.

**Managed town.** The player's Build, Train and Research tabs, the top bar, the capital card
and New Army use the managed town (`Game.player_town_id()`): the capital by default, switched
by clicking one of your towns or the "Towns n/m: next" link on the town card. If it falls, the
managed town switches to the capital or the first town you still hold. The owner id `player`
stays the faction id.

Towns, forts and roads are always on the map. Your armies and holdings are always visible.
Beyond a town's outskirts, a road segment is in sight when both endpoints are in sight.
Only your own towns show their Town Hall levels and inside plots. Attack size bands compare
army count to garrison count, using at least 1 for the garrison: below 0.75 Smaller,
through 1.33 Similar, through 2.5 Larger, and above 2.5 Overwhelming. Warning composition
is the percentage of infantry, ranged and siege units.

The first report arrives at 10:00 and repeats every 600 seconds of game time. Every report
uses scores and alliances sampled 300 seconds earlier. A trend compares scores to the
previous sample, or to the start of the match for the first report. The Log retains each
report with the intel level available when it arrived.

- Economic Power sums gross output per minute (including taxes) and stock value / 10 across a faction's towns.
- Military Power sums the purchase cost value of all living units of the faction, including garrisons and field armies.
- Stock and unit costs use the base exchange values (wood 1, stone 1, iron 2, grain 1, gold 1).
- Weak / Moderate / Strong / Dominant cutoffs are 50 / 125 / 250 for Economic Power and 64 / 256 / 768 for Military Power. A score at a cutoff enters the higher band.

## 21. UI motion and feedback

- Buttons punch from 92% to 105% to their usual size in 150 ms. Blocked buttons shake for
  150 ms. The selected action keeps a gold rim and plays a 180 ms scale pulse. Tabs keep
  a gold underline on the selected tab and fade in the new content.
- Pause, screen panels, sub-modals and queue entries fade over 180 ms. Build cards and Train
  rows stagger by 10 ms, capped at 60 ms. Queue fills ease to updated progress over 200 ms.
- Hover, click and disabled feedback come from the button. Placement sounds when construction starts.
  Construction completion and accepted Train and Research requests play confirmation. Training
  completion has its own cue. Failed build and train requests play an error, and a completed
  trade-board lot involving the player plays the trade chime.
- Purchases and queued jobs send three coins to the gold chip over 400 ms. The match
  shares a pool of eight 18 px coins and plays a coin clink for each successful action.
  Stock counts ease to their new values over 240 ms and flash red on a spend or green on
  a gain. The gold chip uses 17 px text, a 26 px icon and a brief 104% scale pulse.
- Trade cards slide by 24 px. New cards slide in over 180 ms and stay dimmed to 72% and
  locked for 500 ms from appearance. Closing cards shrink to 84%, fade and slide out
  over 250 ms. An accepted card flashes green for 80 ms before closing. Cards that move
  into the vacated slot get the same 500 ms lock.
- The short procedural cues use 22.05 kHz mono audio. Volume defaults to 80%.
  Mute and Reduce UI motion default to off. Reduce UI motion skips UI tweens and keeps
  trade-card input locks in place. All three settings persist.
- Combat alerts flash in the centre and replace the previous flash. Incoming raids show red
  **RAID** with a 0.9 s horn. Incoming captures show orange **CAPTURE PARTY**. Outgoing raids
  show green **RAID**, and outgoing captures show blue **CAPTURE**. The other three alerts have
  quieter cues. The flash fades and scales in over 240 ms (92% to 100%), holds for 2 s, then
  fades and scales out over 240 ms (100% to 104%). The defence response buttons remain usable.
- The top-bar treasury shows the gold balance and a gold coin pile that gains a layer at
  1, 10, 25, 50, 100, 200, 400, 800 and 1500 gold (gold is the only currency).
  Mute and Reduce motion default to off. Reduce motion skips UI tweens, disables battle
  shake, and keeps trade-card input locks in place. All three settings persist.

## 22. Army UX pass: one early-game army (issue #144)

- **One army early.** A player town fields one formed army until **Military Intelligence** is researched (at the Military L2, §24; 80 wood, 80 stone, 40 iron; 2:00; `data/economy.json` `intel.research.military_intelligence`). While locked the army cap is 1: New Army and Split say "Needs Military Intelligence", the Train screen hides Spawn to, and a "garrison" spawn falls back to the army. Afterwards the normal cap (2, +1 per Military level from L3, max 4) applies. AI lords are not gated.
- **Recruits join the army.** Every finished recruit joins the one army: at once when it stands in town, otherwise as an unnamed walking reinforcement that merges on arrival. The first recruits form the army when none exists.
- **Training only at military buildings.** The Military trains every ground unit, the Siege Workshop siege. The town centre and the empty HUD have no Train; `Game.request_training(..., at_building)` refuses any other building's unit.
- **Town centre** has only Build Population (hotkey 6) and Upgrade. One citizen costs 25 grain and a town holds at most 50 (`data/economy.json` `population`). Citizens are a workforce: each adds +2% (`bonus_per_pop`) to wood, stone, iron and grain production, on top of the fort bonus, and eats 2 grain per minute (`grain_upkeep_per_min`). So 10 citizens give +20% and eat 20 grain/min, and 50 give +100% and eat 100 grain/min (roughly three Farm L3s, before armies eat). A big workforce needs serious farming or grain bought from farmers. You can feed a big workforce, or farm surplus grain and sell it. Units eat first. With the granary empty, citizens get only the grain left over, the bonus falls to that share (solved so grain in equals grain eaten), and while the shortage lasts one citizen starves every 120 s (`starve_interval_s`). Unit desertion only counts unit upkeep, so citizens never make it worse. The top bar shows population, the applied bonus and food in vs needed (amber when short, red with no food).
- **Selecting the army.** Space (or the HUD Army button) selects your army and centres on it; with several armies it cycles. Period (.) jumps to the latest battle. Your army is clickable within 7 map units close up and 16 zoomed out (others 60% of that); the strategic token is 1.6x larger and a selected army shows a pulsing gold plate and a gold label. Selecting never issues an order, so Return / Retreat stay on the panel for a raiding army.

## 23. Combat v2: counters, stances, callouts, battle reports (issue #153)
Data lives in `data/combat.json`, read through `Combat` (`scripts/sim/combat.gd`). Unit stats stay in `units.json`. Every live fight (road, outskirts, siege, raid) is a `BattleSim`, so all of this applies everywhere.
- **Roles** by unit id: footmen = infantry, spearmen = spear, bowmen = archer, crossbow / arbalest = crossbow, slinger = slinger (listed before the unit ships), catapult = siege, Siege Engine = ram. An unlisted unit gets a role from its class and flags (`ranged` with interval >= 2.4 s = crossbow, `vs_siege_mult` = spear, class `cavalry` = cavalry).
- **Counter matrix** (attacker role vs defender role, damage x before armour; missing pairs x1.0):
  - infantry: x1.4 vs archers, x1.3 vs crossbows, x1.45 vs slingers, x1.3 vs siege crews, x1.05 vs spears.
  - spear: x1.6 vs cavalry, x1.05 vs infantry. Spearmen keep the `units.json` x2 vs siege and their first strike.
  - archer: x1.3 vs infantry, x1.15 vs spears, x0.75 vs cavalry, x0.8 vs siege, x0.6 vs the ram.
  - crossbow: x1.3 vs infantry and spears, x1.15 vs cavalry, and ignores 40% of armour (`role_armour_pierce`; the Arbalest keeps its 50%).
  - slinger: x1.1 vs infantry, x1.0 vs spears, x0.7 vs archers, x0.75 vs crossbows, x0.6 vs cavalry and the ram.
  - siege (catapult): x0.6 vs every troop type, x1.25 vs enemy siege, and x1.2 structure damage (`structure_mult`).
  - cavalry (for later units): x1.5 vs archers / slingers / siege, x1.4 vs crossbows, x0.6 vs spears.
  - Wall-top shooters get half the counter bonus or penalty (`wall_counter_share` 0.5), since the wall already favours them.
- **Free volleys.** A ranged shot (not siege, not from or at a wall) at a target more than 8 m away is a free volley: the shooter's next shot comes 15% sooner and the shot deals x1.15. A shot at 3 m or closer is point-blank: x0.7. A screen of melee in front of your archers decides how many volleys they get.
- **Stances** (`Army.stance`, Balanced by default; Aggressive / Shield Wall / Skirmish toggles on the army panel, hotkeys 7 / 8 / 9, pressing the active one goes back to Balanced; you can change stance before launching, on the march, or in a fight):
  - Aggressive: x1.15 damage dealt, x1.1 taken, 15% faster in battle, 5% faster on the march, first blow ready, retreats at 20%.
  - Balanced: no modifiers. Retreats at 25%.
  - Shield Wall (defensive): x0.9 dealt, x0.85 melee and x0.65 ranged damage taken, 20% slower in battle and 10% slower on the march, never chases routed enemies, retreats at 20%.
  - Skirmish: ranged soldiers step back from closing melee between shots (up to 7 s each, 90% speed), loose 15% faster, take x1.1 melee damage, retreat at 35%.
- **AI stances** (`Combat.choose_stance`): Shield Wall when its power ratio is below 1.0, Skirmish when 60%+ of the army is ranged, Aggressive above 1.5 (raids on weak towns), else Balanced. Set on launch and when it meets an attacker on the road.
- **Hit signals.** `BattleSim.hit_landed` / `soldier_fell` -> `Engagement.combat_hit` / `combat_casualty` (with engagement id and world position) -> `Game.combat_hit(engagement_id, attacker_army, defender_army, unit_type, damage, was_counter, tag, world_pos)` / `Game.combat_casualty`. Tags: `counter` (x1.2 or more), `shield_wall`, `volley`, `resisted` (x0.8 or less). VFX can listen to these without touching the sim.
- **Callouts** (`scripts/world/combat_callouts.gd`): a pool of 28 billboard labels over near fights you can see. COUNTER! amber, SHIELD WALL blue, VOLLEY green, RESISTED grey, plain damage white. At most one tagged callout per 0.12 s and one plain number per 0.35 s per fight, and only hits of 6+ damage get a plain number.
- **Combat presentation** (issue #175): melee counters throw amber sparks, volleys leave pale streaks, Shield Wall flashes blue and resisted hits flash grey. Casualties kick up dust and fall in the direction they were facing. The effects share scene-wide pools: up to 64 projectiles per kind, 96 dust particles, 48 sparks, 32 flashes, 32 streaks, 64 resolution smoke particles, 24 fallen figures and 4 banners each for commander falls and victories. Up to 6 bursts per hit type are accepted between rendered frames. Short procedural cues distinguish strikes, volleys, blocked blows and falls.
- **Battle reports** (`BattleReport.build`, a pure function): for every battle you fought in or could see through intel. Each report has the attacker and defender, the place, stances, units before and after per type, losses, up to 3 counter lines that decided it ("Your Spearmen shredded their Short-range Catapults (3 killed)"; a counter needs x1.2 and 40 damage), free volley hits when there were 10 or more, loot, whether the site was captured, and a one-line verdict: Decisive victory (2:1 losses), Pyrrhic victory, Crushing defeat, and so on. A report toast opens the report panel. The last 20 reports are listed from the Military tab ("Battle Reports"), in `Game.battle_reports`.

## 23. Graphics quality and battle camera (issue #157)

- Graphics quality persists in Settings. Low / Medium / High allow 1 / 2 / 3 ambient actors per town,
  use 35% / 70% / 100% of the normal particle counts and set 3D MSAA to off / 2× / 4×.
  Low disables sun shadows. Medium uses two splits out to 120 m. High uses four splits with a
  300 m range that tapers to 180 m between camera distances of 150 m and 215 m.
  See §39 for the web benchmark and manual overrides.
- Chimney smoke updates at 12 Hz. See §39 for town actor updates. Ambient actors, smoke, construction workers
  and fire effects are visible within 125 m of the camera and when their area overlaps the view.
  Marching armies retain their normal column and use the strategic banner beyond 150 m.
- Within 120 m, visible battles retain their detailed soldier animation, projectiles and impact FX.
  From 120 to 165 m soldiers update at up to 12 Hz without individual combat poses.
  Beyond 165 m the battle ring, marker and bars remain. Detail outside the camera view is culled.
- At close range, columns and soldiers bob as they march. Melee soldiers lunge, archers draw and release, slingers whirl their sling overhead, Shield Wall spearmen lower their spears, and catapult arms swing on release. Equipment shares the soldier's MultiMesh and reads its pose from per-instance data. Reduce motion keeps figures in steady poses, hides projectile trails and particles, and shows fallen figures and banners already at rest. Combat audio still plays.
- A visible siege impact, breach or battle resolution can shake the camera for up to 420 ms.
  Siege hits use a 0.14 m impulse, breaches 0.30 m, and battle resolution 0.25 m. Offsets
  attenuate beyond the default 110 m zoom and fall to zero 105 m from the camera's focus.
  Double-click a battle marker to frame it at 85 m over 450 ms. Reduce motion
  disables shake and makes that camera move immediate.

## 24. Military building (issue #158)

- **One Military building** (`military`, model `bld_military`) replaces the Barracks and the Archery Range. Inside plot, unique, max level 4. Costs W/S/I/G and time (Barracks curve plus a new L4): L1 10/30 in 30 s, L2 50/50/10 + 2g in 40 s, L3 80/80/30 + 2g in 45 s, **L4 900/900/400 + 30g in 300 s** (Round 2 lowered L2/L3; Round 4 lowered L2 again so the AI can unlock crossbows before TH3). Town Hall needed per level 1/2/3/3 (`town_hall_for_level`), so L4 is reachable at TH3.
- **Unlocks:** L1 Footman, Spearman, Slinger, Bowman; L2 Trained Footman, Trained Spearman, Skilled Bowman, Crossbowman and the Military Intelligence research; L3 -25% train time and +1 army cap; L4 Skilled Arbalest and +1 army cap (`army_cap_military_from` 3: cap 2/2/3/4).
- **One shared training queue** for every ground unit (`Military.queue_of(town, "military")`, 30 batches). Parallel slots **8/14/20/26** by level (was 5/10/15 per building on two buildings) so a mixed army trains about as fast as before.
- **Train screen:** units grouped Infantry / Ranged, each card shows cost, train time and a Combat v2 counter hint (`Combat.counter_hint`, e.g. Footman "Strong vs slingers, archers · weak vs ..."); the tooltip adds the role.
- **Military Intelligence** is researched at the Military L2 (`intel.research.military_intelligence.at` = `military`, `needs_level` 2). The Military has a Research button. Spy Network and Royal Cartographers stay at the Watchtower.
- **Siege Workshop** needs the Town Hall at its max level for every level (`needs_max_town_hall`; tooltip "Needs Town Hall 3"). L1 80/60/30 in 20 s, L2 300/220/100 + 3g in 60 s. The AI goes through the same build check: Military 2 (crossbows), then the Workshop, then Military 3 after TH3.
- **AI build weights:** Baron military 4, Warlord 6, Merchant 3 (the old Barracks + Archery Range weights summed). The opening ends with the Military.
- **Building art:** L1 has a rail around its training yard. L2 adds a pointed palisade and two banners. L3 replaces the palisade with crenellated stone, and L4 adds taller stone corners and banner towers.

## 25. Combat v3: commanders, veterancy, terrain, morale cascades (issue #161)
Tuning lives in `data/commanders.json` (commanders, veterancy, morale, callouts) and `data/terrain.json` (terrain types and the map's terrain). Logic: `Commander` (`scripts/sim/commander.gd`), `Terrain` (`scripts/sim/terrain.gd`), hooks in `BattleSim`, `Engagement` and `Game`.
- **Commanders.** A formed army can have one named commander ("Sir Aldric", "Dame Isolde the Bold"; titles match the name set), with 1 trait (a second one 35% of the time; Reckless and Shieldbearer never come together). A town's first commander is free and joins its first army. More are hired at the Military (needs a Military; 40g, then +20g per hire after the second; roster cap 6). A new army takes a reserve commander first. AI lords always get a free commander (up to the cap) and auto-pick their traits. Disbanding or merging an army returns its commander to the reserve, or hands it to the merged army if that army has none. In the Military tab the **Commanders** list shows a badge, name, level, XP, traits, status and an army picker for each commander, then a Hire button. Fallen commanders are listed in grey.
- **Traits** (x = multiplier): Shieldbearer (Shield Wall takes x0.85 damage, 15% rout-shock resist), Hawkeye (ranged x1.12 range, x1.08 accuracy, volleys x1.1), Raider (march x1.1, raid gold x1.2), Siegewright (gate / wall damage x1.35), Iron Will (retreats 8 points of strength later, halves rout shocks), Reckless (while Aggressive: deals x1.12, takes x1.1), Drillmaster (veterancy and XP x1.5), Stalwart (soldier hp x1.06).
- **XP and levels.** One battle gives 20 XP, +25 for a win, +1.5 per enemy unit killed (max +40), times Drillmaster. Levels 2/3/4/5 need 60/150/280/450 XP in total. Max level 5. Each level above 1 adds +2% damage to the army. At level 3 the commander learns one more trait: the player picks one of 3 in the Commanders list, and the AI picks at random.
- **Wounds and deaths.** The commander rides with a bodyguard: the army's rearmost melee soldier, with x1.5 hp. If the bodyguard falls, the commander is killed 50% of the time and wounded otherwise, and the army takes a +0.2 morale shock. An army that is wiped out loses its commander: killed 75% of the time, otherwise wounded and sent back to the reserve. A beaten army's commander is wounded 25% of the time. A wounded commander sits out 180 s, and the army marches and fights without the commander's traits. Battle reports and the event log say what happened ("Sir Aldric fell at Greywatch").
- **Veterancy** (per army): +1 point for a battle won, +0.5 for a battle survived, times Drillmaster. An army only gains when it killed at least 1 enemy unit. Max 6 points. Ranks: Green 0, Seasoned 1, Veteran 2.5, Elite 4.5, for +0/5/10/15% damage and hp. A split keeps the veterancy. Merges, walking reinforcements and recruits take the headcount-weighted average (recruits count as Green). The army panel shows the rank, `^` chevrons appear on the banner label, and the strategic token gets 1-3 gold bars.
- **Terrain.** Each road node and edge has a type; unlisted ones are open field. A road battle uses the defender's node when it stands within 4 m of one (for example a halted interceptor), otherwise the edge it is on. Outskirts battles use the town's node. Sieges are fought at the wall and ignore terrain.
  - Forest: ranged accuracy x0.7 and no Skirmish kiting.
  - Hill: the defender deals x1.15 damage and its archers get x1.15 range.
  - River ford: a 6 m crossing. At most 10 attacking melee soldiers can be in contact at once (the defenders on the far bank get 15), and attackers deal x0.95 damage.
  - Bridge: a 4 m crossing. At most 6 attacking melee soldiers can be in contact (the defenders get 9).
  - Map: hills at wp_w and wp_e and on baron–wp_n and wp_ne–fort_east. Fords at wp_s_in and wp_n_in and on the roads to them. A bridge at the Exchange and on the Exchange roads. Forest at wp_nw and wp_se and on the roads near the capitals.
  - `Game.preview_order` returns `terrain`, `route_terrain` and `terrain_text`. The attack hint and the intercept picker show it. `best_intercept_node` picks a hill, ford or bridge in reach before the first reachable spot.
- **Morale cascades** (all live map fights): a *group* is one unit type of one army. A group with at least 3 soldiers routs when its alive share falls to 30% + its army's shock, but only while its side still has another group standing. Wall defenders and Fight-to-the-last armies never rout. Routed soldiers turn and run, take free hits for 3 s and then leave the field alive. Every friendly army with a standing group within 14 m takes a +0.12 shock. Iron Will or Shieldbearer cut that shock by their resist (gone once the commander falls), and Shield Wall cuts it by a further 35%. Shock is capped at 0.45. Half of an army's shock is added to its retreat strength. Each rout shows a "ROUT!" callout and the routed soldiers turn pale as they run. When a commander falls, the fight shows COMMANDER FALLS! or COMMANDER WOUNDED.
- **Battle reports** add the terrain, each side's commander (level, traits, fate), the side's veterancy and its routed groups, plus a "Commanders" section with falls, wounds, level-ups and trait picks.
- **Commander and rout art:** a mounted, caped commander rides with a nearby army or beside their bodyguard in battle. A commander fall lowers their banner and sounds a short horn. Running groups leave small dust puffs, staggered every 0.20 s across fleeing soldiers. The world view derives poses from the simulation and keeps effect pools out of the save.

## 26. Match arc: crowns, world events, AI rivalry, end screen (issue #164)

Every match now has a goal, rising tension and a finish. Tuning lives in `data/victory.json` (crowns) and `data/events.json` (events + `rivalry`). The arc runs in the match scene and the playtest harness (`Game.arc_enabled`); unit tests that drive `Game` directly keep the classic rules unless they turn it on.

**Crowns** (`Crowns`, `scripts/sim/crowns.gd`), rescored every second:
- each town held: 3; each fort held: 2; each held town with Town Hall L2 / L3 / L4: +1 each;
- 1 per battle won (max 3); 1 per 2 raids into enemy outskirts (max 2);
- milestones, first lord only, +1 each: Great Walls (Wall L2), Grand Market (Market L2), Royal Treasury (600 gold), Great Host (30 units).

Every lord starts with 3. **Win**: first to **12** crowns, or last lord holding a town, or the most crowns when the time limit (New Game: 30 / 45 / 60 min / unlimited, default 45) runs out. The territory win requires at least three quarters of the towns (3 of 4 on Classic). Losing the last town remains a defeat. An AI win is a defeat; the end screen offers *Continue watching*. "Crown in danger" fires when a rival reaches 8 (target - 4).

**World events** (`WorldEvents`, own seeded RNG): first at 5:00, then every 3-5 min, weighted pick, never two of a kind at once.
| Event | Weight | Duration | Effect |
| --- | --- | --- | --- |
| Bandit warband | 3 | until gone (max 240 s) | 6 footmen, 3 spearmen, 3 bowmen (+6%/min of match time) spawn at the waypoint nearest the weakest town (player skipped in the grace period) and raid it; the town gets a normal attack warning. Owner `bandits`. |
| Harvest festival | 2 | 150 s | +30 grain/min to every town |
| Plague | 1 | 180 s | one random town loses 1 citizen every 45 s (not below 3) |
| Iron vein | 2 | 300 s | +25 iron/min to one random town |
| Mercenary company | 3 | 240 s | 6 footmen, 4 spearmen, 4 bowmen + a commander for 35 gold; AIs take it after 30 s with 5 gold to spare |
| Winter | 1 | 210 s | marches x0.7, +0.15 grain/min per unit |

**Rivalry** (`Rivalry`): grudges per victim/culprit (raid 1, battle 1.5, capture 5, -0.05/min); 0.5 goodwill per completed trade. At grudge 4 an AI "swears vengeance". Every 120 s each AI declares a target (highest grudge - goodwill/2) and its attack score for that lord is x1.6; trade partners are scored lower. When the crown leader reaches 8, all other active AIs form a coalition against them for 300 s (x2.5 score against the leader, x0.3 against each other; 240 s cooldown).

**End screen**: crowns-over-time chart (30 s samples), verdict + reason, three biggest battles (battle reports), best commander (most XP), battles and units trained / lost, gold earned, events, coalitions and oaths.

## 27. Balance round 2

The 30/45-minute AI harness (`tools/playtest.sh`) drove these changes; the full table and reasoning
are in `docs/PLAYTEST_REPORT.md`.

- **Town Hall reachability:** TH2 120W/80S/35I + 8g in 45 s; TH3 240W/180S/70I + 15g in 90 s.
  Plot caps 8/12/16. TH1 opening now includes two Woodcutters and two Quarries; producer cap 6/8/9.
  The AI keeps the next Town Hall's gold and resources, stops Bank liquidation and generic training
  while saving, and takes the Town Hall before discretionary builds.
- **Order book:** AI asks use a 30-unit buffer above the player reserve and are priced from that
  surplus (`ai_ask_reserve`), so AI-to-AI fills happen without changing the player's 1:1-5:1 band
  or the Bank fallbacks. Grain is special: AI *asks* keep `max(30, 0.75 min upkeep)` instead of the
  player's `max(50, 25% cap, 2 min upkeep)`, while AI buyers still target the full default reserve,
  so grain-rich farms/festivals list and grain-poor towns buy. The player's own reserve is unchanged.
- **Late game:** the AI takes Military 2 (crossbows) before TH3 saving, then after TH3 builds a
  Siege Workshop, trains one Catapult and upgrades Military 3. Crossbows were 14.8% of units trained
  in the Round 4 45-minute run and captures were 4/6 seeds.
- **Units:** Footman 5g + 2 iron; Spearman 5g + 2 wood + 1 iron; Bowman 7g + 4 wood;
  Crossbowman 10g + 4 wood + 4 iron; Catapult 5g + 3/3/3; Siege Engine 40g + 20/16/20.
  AI class share is 0.7 infantry, crossbow weight 2 in every personality and a 2-unit early quota.
- **Combat/AI:** attackers send the whole garrison, defenders meet when their power is at least
  0.8x the estimate, capture ratio 1.2. In the final 45-minute run attackers won 16 of 32 road
  battles (50%).

## 28. Player experience: difficulty, guided match, advisor tips (issue #167)
- `data/difficulty.json` holds per-level multipliers applied at runtime (`Difficulty`, `scripts/sim/difficulty.gd`); the balance files stay untouched. AI rivals only, never the player or a playtest player AI.

| key | Easy | Normal | Hard |
| --- | --- | --- | --- |
| `ai_income` (production) | 0.75 | 0.9 | 1.15 |
| `ai_attack_ratio` (power ratio needed to attack) | x1.5 | x1.0 | x0.85 |
| `ai_min_army` (smallest strike force) | x1.5 | x1.0 | x0.8 |
| `ai_think_interval` (AI loop) | x1.25 | x1.0 | x0.85 |
| `ai_start_units` (AI starting garrison) | x0.5 | x1.0 | x1.5 |
| `event_harshness` (bandits on you, plague speed, winter grain) | 0.6 | 1.0 | 1.3 |
| `player_grace_s` (no AI / bandit attack on you) | 600 | ai.json 360 | 240 |

- The difficulty shows in New Game (one-line blurb), the end screen and the playtest summary (`--difficulty easy|normal|hard`).
- Guided first match (`scripts/ui/tutorial.gd`): 10 objectives, each completed from game state or signals (`army_stance_changed`, `raid_launched`, `ask_changed`, `ui_milestone("report_read")`, `commanders_changed`, builds, training): Farm/Woodcutter, Town Hall upgrade, Military, two unit types, a stance, a raid, read a battle report, set a sell price, hire a second commander or reach commander L2, then the crown strip (Got it). The matching HUD control pulses gold. Skip step / End tutorial always work. Runs on the first match (Settings `guided_done`) and from New Game's "Guided match" box.
- Advisor tips (`AdvisorTips`, `advisor_tip_card.gd`, bottom-left above the HUD): one-time tips (enemy army spotted + a counter unit, hills on your army's road, Military Intelligence for a second army, feeding the army), at most one per 45 s of game time, dismissible, off with Settings > Advisor tips.
- Grain warning (always on): when your managed town's granary empties within 150 s and it has soldiers, a red card shows the grain rate and time-to-empty with Buy 100 grain (cheapest Market seller, Bank fallback) and, while your grain is on the Market, Stop selling grain (reserve = storage cap). Dismiss snoozes it for 60 s.
- The attack banner is laid out every frame in the free band between the tutorial card and the crown strip / toasts (`OverlayLayout`), narrowing to 300 px and dropping below any card it would still cover (1280x720 at 100-150% UI scale).

## 29. Balance round 3

The 30/45/60-minute AI harness drove round 3; the full before/after tables and reasoning are in
`docs/PLAYTEST_REPORT.md`.

- **Crown race:** a town is worth 3 crowns (was 2), a fort 2 (was 1), 1 per battle won (max 3) and
  1 per 2 raids (max 2); milestones are Wall L2, Market L2, 600 gold and 30 units. Every lord starts
  with 3 and "crown in danger" fires at 8 (target - 4), so the leader is ganged up on before the end.
- **Coalitions:** 300 s long, 240 s cooldown, x2.5 attack score against the leader (was 240 s / 300 s
  / x2 at 10 crowns). In the final runs they formed in every 45/60-minute match.
- **Mercenaries:** 35 gold for 6/4/4 plus a commander, 240 s offer, AI takes after 30 s with 5 gold
  to spare (was 400 gold / 200 spare). The AI hired 5 companies in the 45-minute run (was 0).
- **Town Hall 3:** 140W/105S/40I + 6g in 90 s (was 240/180/70 + 15g); AI producer cap at TH2 is 7
  (was 8), so the AI stops buying producers sooner and saves for TH3. TH3 lands at 27-40 min
  (median 31), still above the 22-28 target on raid-heavy seeds.
- **Late war:** AI capture ratio 1.1 (was 1.2). Captures rose from 2 to 4 (45 min) and 5 (60 min);
  mercenary companies and earlier TH3 give the Siege Workshop a real late-game window.

## 30. Save / Load, live battle panel, UX clarity (issue #170)

- **Save / Load** (`SaveGame`, `scripts/sim/save_game.gd`): the whole match is saved as an object graph of every script variable reachable from `Game` (towns, forts, armies, engagements with every BattleSim soldier / projectile / morale value, commanders, AI controllers, order book, trade board, crowns, world events, rivalry, intel reports, clock, difficulty, all RNG seeds + states). Battles are saved exactly, so a loaded match replays the same ticks. Files are stored with binary `store_var` in `user://saves/` (IndexedDB on the web), with header `{magic, version, info}`. Version 1 saves load as Classic. Version 7 adds town life (see §44). Unsupported versions or invalid magic load as "Incompatible save" and leave the match untouched.
- Slots: **3 manual** (pause menu Save / Load) + **2 autosaves** in rotation (oldest overwritten), every **120 s** of unpaused real time and on window focus-out / browser tab hidden (> 5 s since the last). Main menu: **Continue** (newest save of any slot) and **Load**, shown only when a readable save exists.
- **Live battle panel**: click a battle on the map (inside the 40 m engagement ring), its minimap X, or press **.**. Shows both sides (commander + level, stance, veterancy rank), terrain, gate / capture %, live counts per unit type with health and morale bars, the last **6** COUNTER! / shield-wall / volley lines (repeats within **3 s** merge as "x3"), and a projected outcome bar = share of remaining fighting power (Σ hp × mean damage / interval × stance dealt).
- **Mid-battle commands** (your armies): stance, **Retreat**, **Commit reserves** (nearest idle army within **140** map units: Attack for an enemy siege, Defend Walls for your own, Halt at the nearest road point for a road battle), **Focus target** (melee treat enemy ranged / siege as **0.4×** as far when choosing a target). Tuning: `data/tactics.json`.
- A siege's garrison now counts as the defending side when a second army arrives, so reserves can join an assault on a garrison-only town (before, they turned home).
- **UX**: **F1** opens a shortcut overlay grouped by context (Anywhere, each selection's grid, battle panel, camera). Event log filters All / Combat / Economy / Diplomacy / Events; the same line again within **30 s** folds into "(x3)" without a new toast. Every blocked command-panel action names its reason (audit test); shortfalls name the numbers ("Short 40 wood"), board limits show counts ("Trade board full (12/12)").

## 31. Balance round 4

The 30/45/60-minute AI harness drove round 4; the full tables and reasoning are in
`docs/PLAYTEST_REPORT.md`.

- **Crossbows at Military 2:** `crossbowman` requires Military 2 (was 3), trains in 6 s (was 7),
  has 72% accuracy and a 2.4 s interval (was 70% / 2.5 s), and costs 0.5 gold/min upkeep (was 1.5).
  `data/combat.json` `role_armour_pierce.crossbow` is 0.40 (was 0.35); Skilled Arbalest stays at
  Military 4 with its 50% flag. Military L2 is 50/50/10 + 2g in 40 s so the AI can unlock it before
  TH3. AI train weight is 2 in every personality plus a 2-unit early quota; crossbows were 14.8% of
  trained units at 45 minutes (0 before) and no unit was above 34.3%.
- **AI grain liquidity:** AI grain *asks* use `max(30, 0.75 min upkeep)` (`ai_grain_reserve*`)
  instead of the player's `max(50, 25% cap, 2 min upkeep)`; AI buyers still target the default
  reserve, and `ai_buy_max` is 30 (was 20). Dry grain-ask samples fell from 163/266 to 0/260 and
  grain fills rose from 61 to 166 over six 45-minute seeds. The player reserve, 1:1-5:1 band and
  Bank fallbacks are unchanged.
- **Town Hall 3:** 120W/90S/35I + 6g in 75 s (was 140/105/40 + 6g in 90 s). The AI also saves when
  no gold building can actually be built on a full plot. TH3 median is 26 min (22-33) at 45 minutes,
  average 26.7; repair downtime follows at 30 s. Producer caps stay [6, 7, 8] because lowering TH2
  to 6/7/7 cost too much economy in the first pass.
- **AI late war:** Military 2 is taken before TH3 saving; after TH3 the order is Siege Workshop,
  one Catapult, Military 3. Captures were 4/6 seeds at 45 and 7 at 60 minutes.

## 32. Living diplomacy: proposals, AI judgement, betrayal, lord messages (issue #173)

Tuning lives in `data/diplomacy_ai.json` (read via `Treaties.cfg()`); rules in `Treaties` (`scripts/sim/treaties.gd`), `DiploJudge` (`diplo_judge.gd`) and `LordVoice` (`lord_voice.gd`). AI proposals, betrayals and flows run with the match arc; treaty effects apply whenever a treaty exists. Everything is saved with the match.

| Treaty | Length | Effect |
| --- | --- | --- |
| Non-aggression pact | 5 min | no raids / attacks either way (orders blocked with the reason; marching attacks turn home; armies on the road do not fight) |
| Alliance | 8 min | shared vision, reinforcement and one Embassy slot per lord. AI allies send **50%** of their garrison (min 3 units, 90 s cooldown) to Defend Walls when an ally's town is warned |
| Tribute | 5 min | payer -> payee **3 gold/min** (default), peace; a payer who cannot pay defaults (grudge 2, relation -20) |
| Trade deal | 5 min | **10/min** of the proposer's most plentiful resource (never grain) for the other's scarcest; each side keeps **30** |
| Joint attack | 4 min | both lords' AI attack score x**1.25** against the named target |
| Ceasefire | 2 min | peace; needs a war (grudges between them >= 1) |

- **Peace cap:** each lord has at most **1** peace partner (pact / alliance / tribute / ceasefire), so the map never freezes. Treaties with a lord **within 3 crowns of victory** are void, and nobody signs with them ("never help the leader").
- **AI judgement** (`DiploJudge.evaluate`) starts with kind base + personality bias + 1.5 x relation/100 + 0.6 x goodwill - 0.5 x grudge - 2.5 x betrayals against me - 0.8 x betrayals overall. Pacts and ceasefires add fear (1.2 x (power ratio - 1) + 0.3 x crowns lead, with bounds). Alliances add ally power, tribute weighs gold and greed, and trade deals weigh trade value gain. The AI accepts at 0 or higher and may counter within 2 points below 0.
- **Round 5 treaty scores.** Alliance base is **+0.4** and ceasefire base is **-0.7**. Joint attack base is **-1.9**. Its goodwill contribution uses up to **2** goodwill and target grievance adds **0.25** per grudge point up to **4** points. It adds **0.5** if the target leads and another **2.5** if the target is near victory.
- **Personalities.** The Baron favours pacts and alliances (treachery 0). The Warlord favours tribute and joint attacks (treachery **0.12**). The Merchant favours trade and gold, and accepts tribute even from the leader (treachery **0.02**). Each minute an AI may break a peace treaty when it is at least **1.4x** as strong as its partner and passes its treachery roll.
- **Embassy.** L1 costs **35 wood, 35 stone and 10 iron**, takes **30 s** and requires Town Hall 2. The Baron's Embassy build weight is **2**, as is the Merchant's. In the match arc, these lords try the Military 2 upgrade first, then check if they can build their first Embassy before the Town Hall 3 saving gate. Timed AI offers follow the diplomacy proposal cadence.
- **AI raids in Round 5.** The Normal power ratio thresholds are **1.15** for the Baron, **0.9** for the Warlord and **1.1** for the Merchant, with a global floor of **0.9**. The Baron and Merchant field **85%** of each troop type, rounded down, and keep the rest in the garrison. The Warlord commits **100%**. Any siege crews go with the strike force.
- **Betrayal** (breaking a treaty early, incl. Break alliance): victim grudge **+6**, relation -60 with the victim and -25 with every other lord, **Oathbreaker -1 crown** for 10 min per betrayal, remembered by every AI's judgement.
- **AI proposals:** from 4:00 each AI weighs every deal with every lord every ~120 s (x0.75-1.25) and sends the one it wants most (desire >= 1.5; tribute demands only when 1.6x stronger). To the player at most one per **150 s**, as a card (Accept / Decline / Counter) with a **60 s** deadline; Counter halves tribute you pay, doubles tribute you get, offers a pact instead of an alliance or swaps a trade deal, and the lord judges it at once. AI-to-AI deals are judged at once.
- **Diplomacy panel:** per rival a deal picker (pact, alliance, offer / demand tribute, trade deal, joint attack on a lord, ceasefire), Propose deal (disabled with the reason), the active treaties with time left, and Break treaty (oathbreaker warning).
- **Lord messages** (left edge feed, crest in the lord's colour, last 4 lines for 30 s): threats (declared target, defaulted tribute), taunts after beating you, pleas / threats after losing to you, thanks (gifts, accepted deals), offers when you lead the crown race, boasts near victory, aid when an ally rides to you, betrayal outrage. Rate limit: one line per lord per **40 s**, one line per kind per **120 s**; proposals and betrayals always speak.
- **Playtest** prints `Diplomacy: pacts, alliances, betrayals, tributes (gold), trade deals, joint attacks, ceasefires, defence joins, voided, lord messages`. 6 seeds x 45 min (normal): 8.3 battles / match (8.0 without diplomacy), 4 captures (4), 2 crown wins (2), 30 pacts, 45 tributes, 41 ceasefires, 12 betrayals.
- **Round 5 playtest.** Seeds 1000–1005 at 45 minutes produced 3 early finishes, 13 attacker and 18 defender wins, 16 alliances, 2 allied defence marches, 1 joint attack and 6 betrayals. That cohort logged 40 raid launches and 676 market fills. Across 12 seeds, 5 matches finished before the clock and 11 had alliances. See [PLAYTEST_REPORT.md](PLAYTEST_REPORT.md#round-5--living-diplomacy).

## 33. Atmosphere: adaptive music, soundscape, day / night, winter, map readability (issue #177)

All of this is cosmetic. No rule reads it, and a save holds no new state: the day / night phase comes from the match clock and the winter look from the Winter world event. Tuning lives in `data/audio.json` and `data/atmosphere.json`.

- **Adaptive music** (`MusicDirector`, `Music` autoload, `SynthBake`). All music is procedural and generated in code, with no audio assets. Four synced loops of 8 bars at 84 BPM in D dorian (about 22.9 s at 11025 Hz mono): a **calm** build theme (pads, bass, lute arpeggio), a **winter** variation (thin high pads and bells) that replaces calm while Winter is active, a **tension** layer (drone, pulsing bass, low toms) and **battle** drums (kick, snare, tom fills, brass).
  - **Moods:** calm, then tension, then battle. Tension starts while a warned hostile army marches on a town the player watches, or while a rival is near victory (`Game.near_victory`). Battle starts while any battle the player can see is running.
  - **Switching:** raising the mood is immediate. Lowering it waits 8 s (`min_hold_s`). Crossfades take 3 s. Under tension the theme drops to 60%. Under battle it drops to 45% and the tension layer plays at half volume.
  - **Stingers:** a victory or defeat stinger plays on `match_ended` and silences the loops.
  - **Baking:** loops bake 6000 samples per frame, calm first, so a web frame never stalls. Nothing is baked headless.
- **Volumes.** Settings has Music (default 60%), Sound effects (100%) and Ambience (100%) sliders. The corresponding buses are created at runtime and send to Master, so master volume and Mute affect all three. The sliders and a Day / night cycle toggle persist in `user://settings.cfg`.
- **Soundscape** (`Soundscape`). Pooled `AudioStreamPlayer3D` voices: 3 / 5 / 8 on Low / Medium / High. Every 0.25 s the loudest emitter of each kind near the camera focus is kept and the top ones play. Emitters:
  - town bustle: 0.32 + 0.02 per citizen, at most 0.6
  - forge: a Blacksmith or Military in the town
  - market chatter: a Market, and the Exchange
  - wind: hill nodes
  - river: ford and bridge nodes
  - battle rumble: visible battles, 160 m radius
  - birds by day and crickets at night: these follow the camera
  
  Falloff is quadratic over 70 m. At full zoom-out the soundscape plays at 35% volume. Each kind is a 4 s procedural loop, baked on first use.
- **Day / night** (`DayNight`, `Atmosphere`). One day is 600 s of match clock, and a match starts at phase 0.3 (morning). Six keyframes set sun energy and colour, ambient light and the sky's top and horizon colours. When the night amount (from 0 at noon to 1 at midnight) reaches 0.45, glowing windows (up to 0 / 6 / 10 per town) and gate torches (0 / 4 / 6) light up. These are one unshaded MultiMesh. Low updates once a second and leaves the sky colours alone. Turning the cycle off keeps the authored daylight.
- **Winter look.** While the Winter event runs, the shared grass, roof, pine and scattered-tree materials fade toward snow `#eef2f7` over 4 s: grass 45%, roofs 55%, pines 35%. The sun dims to 92% and the sky cools 35% toward `#c8d4e6`. With Reduce motion the change is instant. The materials are restored when Winter ends and when the match scene closes.
- **Map readability** (`MapOverlay`, `HoverCard`, minimap legend):
  - **Territory tint:** an owner-coloured disc under every town (46 m) and fort (22 m), alpha 0.12 to 0.14, recoloured on capture.
  - **Terrain icons:** hill / forest / ford / bridge icons (`assets/icons/terrain_*.svg`) on typed road nodes and road midpoints. They show from a camera distance of 150 m.
  - **Road-node names** (for example "South Ford" and "Western Heights") show at the same zoom. Site names grow up to 1.35× between a camera distance of 95 m and 240 m.
  - **Hover cards:** hovering an enemy or neutral town or fort shows its owner, the owner's crowns, the garrison (from L4 intel, else "unknown"), field armies in sight and the treaty status.
  - **Minimap legend:** hovering the minimap shows every lord's colour, the four party marker shapes and the battle mark.
- **Licensed music slots:** `data/audio.json` → `music_files` maps calm/winter/tension/battle/victory/defeat to `res://assets/music/lumbria_music/` `music_peace_1.ogg`, `music_peace_2.ogg`, `music_tension.ogg`, `music_battle.ogg`, `sting_victory.ogg`, `sting_defeat.ogg` (the Artlist brief). A present file replaces that procedural layer or stinger; missing files fall back to the procedural score.
- **Track swap for licensed music:** when any `lumbria_music/` file is present (`Music.uses_licensed_tracks()`), `MusicDirector.exclusive` makes only the current mood's track play (calm/winter, tension or battle) and moods crossfade over 3 s instead of layering drums over the calm theme; licensed tracks start from the top since their lengths differ.

## 34. Presentation pass 2 (issue #183)

- The title screen stages an independent town vignette with existing models, banners, and chimney smoke. The camera eases through a bounded arc at 0.09 radians per second, with a fixed view when Reduce Motion is on. Continue selects the newest readable save. Load always opens the slot list.
- Inventory art is rendered at 96 × 96 in Blender, with the original icons or text used when rendered art is missing.
- Match HUD cards use an 8 px gap. The right side shows lord crests with crown counts and the target. The viewport and minimap have brass frames that pass clicks through to their controls.
- The Market board shows two offers per page. Resource chips open a 250 px sell popover after the Market is built, with a 1:1–5:1 price stepper and 25%, 50% and all-surplus amounts.
- The Build button above the minimap is at least 120 × 48 logical pixels. It highlights building plots and changes to Done. Clicking Done, pressing the Build shortcut again, or pressing Esc clears the highlights. Entering and leaving play distinct cues.
- Build cards show a name, level badge, and a single line for cost and time. Details appear on hover. Pages show as many complete card rows as fit. Match toasts display one line each, with up to four visible.
- Touch uses a 760 × 420 reference viewport, 78 px action buttons, and 48 px navigation and close targets. Movement past 12 logical px starts a drag. A steady touch for 0.55 seconds uses the context action. A two-finger gesture pans and zooms around its midpoint.
- The strategic view at camera distance 215 or farther uses one sun-shadow split on High and skips sun shadows on Medium. Close battle poses update up to 16 Hz on Low and 24 Hz on Medium, and each frame on High. Distant visible poses update at 8, 10, and 12 Hz respectively. Low, Medium and High budget 2, 4, and 6 impact bursts per effect per frame. The casualty pool grows on demand within the existing particle-scaled cap.

## 35. Seeded maps (issue #186)

New Game previews the road network, towns, terrain, outskirts and landmarks for the selected style, size, number of rivals and seed. Random rolls a new numeric seed. Copy puts the numeric seed in the clipboard and selects it in the field. Restart uses the same map settings and seed. Play Again keeps the style, size and rival count and rolls a fresh seed. Saves store the original layout and its settings so active routes, terrain, and scenery survive loading.

| Style | Layout and play |
| --- | --- |
| Classic | The fixed four-capital layout, expanded with fords, passes and forest tracks in §36. Reducing AI rivals leaves the other capitals dormant. |
| Riverlands | A 12 m river divides the map. A central crossing reaches the Exchange, with additional bridge routes around it. Bridge terrain uses the existing 4 m battle front. |
| Highlands | Radial roads through hills converge on the Exchange. Mountain-pass terrain combines the ford's 6 m battle front with the hill's +15% defender damage and archer range. |
| Crossroads | Inner and outer road loops offer alternate routes. Each lord with a Market gets one additional live barter offer slot, under the shared board cap. |

| Generated size | Towns with 1 / 2 / 3 AI rivals | Nominal town radius |
| --- | --- | --- |
| Small | 2 / 3 / 4 | 96 m |
| Normal | 3 / 4 / 4 | 112 m |
| Large | 4 / 5 / 6 | 136 m |

Each lord starts with one capital. Extra generated towns start neutral with the standard town starting garrison and stock, without an AI controller. Generated territory victory requires at least three quarters of the towns, rounded up. Crown scoring and the two neutral forts use the existing rules.

The seed rotates and varies the positions of the towns, roads and terrain. Every town connects by road to every site. The shortest road distance to the Exchange stays within 15% of the town average. Every town has the same 12 build-anywhere outskirts plots at the existing 30 m ring radius, giving equal access to wood, stone, iron and grain. These plots keep normal build and raid behavior.

Standing Stones, Ruined Tower, Windmill Hill and Lake Shrine occupy free space clear of roads, settlements and outskirts. Each has a model and minimap label for orientation. Locations and visual details have no game-rule effects. See [MAPS.md](MAPS.md) for the headless playtest comparison.

## 36. Balance round 7: player gold and quiet spells (issue #187)

**Player gold.** List surplus (top bar, Bank panel) now keeps the same small buffer as the AI lords' asks:
`order_book.player_ask_reserve` **30** units of wood, stone and iron (`ai_ask_reserve` is also 30); grain keeps its automatic upkeep reserve.
Before, the player kept the full default reserve (50 or 25% of the cap) and sold far less than a lord. A player town run by the plain AI
(AI-vs-AI playtest) now lists surplus every 30 s with the same reserve.

**Quiet spells** (`QuietSpell`, `data/events.json` `quiet`). When **150 s** pass with nothing meaningful for the player (a battle they fight in,
a raid or capture sent or received, a crown change, a capture anywhere, a key build finished (Town Hall, Military, Wall, Siege Workshop, Market),
a proposal to the player, or a world event that touches them), one player-focused happening fires. The first can come at 2:00. Then there is a
**90 s** cooldown, and the same kind never fires twice in a row. Weights:

| Kind | Weight | Effect |
| --- | ---: | --- |
| Advisor goal | 3 | With a Military: train 3-5 soldiers within 180 s for **2 gold per soldier**. Without one: finish one build or upgrade within 180 s for **8 gold**. Shown in the match-arc event panel with a countdown. |
| Merchant caravan | 2 | **+50** of the player's scarcest resource (wood, stone or iron, by share of the storage cap). |
| Lord's envoy | 2 | A random living lord sends an `envoy` message and, if it wants a deal with the player, a proposal (the 150 s proposal gap is waived). |
| Bandit probe | 2 | Never in the grace period or before 6:00, and only when no bandits are marching: 2 Footmen + 1 Bowman (+2% per minute, scaled by event harshness) raid the player's fields. |

Quiet spells are for a human player. A player town run by a plain `AiController` does not get them; the `HumanLikePlayer` stand-in does.

**Difficulty.** Easy `ai_income` 0.7 -> **0.75**, Hard 1.25 -> **1.15** (Normal stays 0.9).

**Last stand.** No rule was added. Across all 360 human-like matches run in round 7 the player lost its town before 25 minutes once
(Hard, 22.6 min, cycle 2). In the final 72 matches the earliest loss was at 35 minutes (`docs/PLAYTEST_REPORT.md` Round 7), so one early capture rarely ends a match now. A last-town defence bonus remains an option if it comes back.

## 37. Classic roads (issue #190)

Classic keeps all four capitals, both forts, the Exchange and the original roads. Ashwood Track and Goldwood Track give the southern capitals an inland approach through King's Crossroads. Greywatch Pass and Redmoor Pass lead into the northern junctions. The original western and eastern highways still pass through their respective forts. Every pair of capitals has at least three routes with no shared edges.

On Classic, fords slow marching to 75% of normal speed. Their battle front is 6 m wide and attackers deal 5% less damage. Passes keep normal march speed and use a 6 m battle front. Defenders deal 15% more damage and their archers have 15% more range. Forest tracks keep normal march speed and use the forest's 30% ranged accuracy penalty and restriction on Skirmish kiting. Bridges keep normal march speed and have a 4 m battle front.

Save format 3 upgrades older Classic saves to the expanded layout. Existing marches keep their path and position. Generated maps keep their stored layouts.

The 7 m river has four fords and four road bridges. Cliffs bracket the northern passes. Patchwork fields, hamlets, watchtowers, ruins, Windmill Hill, Lake Shrine and roadside signs sit clear of roads and town plots. Classic uses up to 440 pines and broadleaves and 105 rocks, clustered in woodlands and rendered as instances.

The minimap reveals a forest track after a player army marches on it or while the player has map-wide intel. It remembers tracks charted by armies across saves. Road tooltips show march speed and combat terrain. With a formed army in Attack or Raid mode, select a road junction before the destination to preview a detour. Select the junction again to clear it. The preview colours each leg by route type and uses the march time of the chosen route.

## 38. Allies fight together: joint attacks, aid, always-assigned troops (issue #191)

Rules live in `scripts/sim/alliance_ops.gd` (`AllianceOps`, pure) and the `Game` glue in `game_state.gd`. Tuning: `data/diplomacy_ai.json` → `joint_ops` and `aid`.

**Synced joint attacks.** Only allies (an alliance, `Diplomacy.allied`) fight together. The proposer picks the target site (an enemy town or fort) and a launch time: Now, or in 1 / 2 / 3 / 5 minutes (Diplomacy panel → "Together" row). Each side brings one army: the player's biggest free formed army (3+ units, `min_units`); an AI brings the stronger of its biggest free army and 70% of its garrison (`share`; siege crews always go).
- Each leg gets a **staging node**: the last road node before the target on its route. At launch every leg marches to its staging node (Halt order) and waits.
- **Arrival** = launch + the slowest leg's full route time. Each leg leaves its staging node when its live ETA (march speed × stance, plus reform time) reaches that shared arrival, so the faster army waits and both arrive together. Then they fight as one engagement (allies join each other's side; siege joining as in §14b).
- Launch cost is shared supply: a joint attack pays `march_cost_mult` = 0 of the normal Raid / Attack launch gold (round 8: free; 0.2 caused most refusals because AI treasuries run near 0).
- **Target** (AI and the human-like bot): a site of the crown leader (else the worst grudge). Round 8: allies spare a lord's **last town** (`spare_last_town`) unless it is near victory or leads both allies by 4+ crowns (`last_town_lead`); they go for its other sites, else the nearest neutral fort. They only propose when both legs together reach `propose_ratio` = 0.6 of the target's defence (garrison + wall defenders × wall bonus; forts × `fort_defence_mult` 1.5).
- **AI judgement** (`AllianceOps.judge_joint`): refuses when its own sites are threatened ("My own walls are under threat"), it has no army or can't pay the march, or you betrayed it before. Otherwise score = −0.2 + relation/100 × 1.5 + min(grudge on the target, 4) × 0.3 + 0.6 if the target leads the crowns + 1.5 if the target is near victory + clamp(army ratio − 0.5, −1, 1) × 0.8 (+0.2 for the player); accept at ≥ 0. The army ratio counts both legs (round 8). Every answer carries a reason.
- AI lords propose joint attacks to an ally every ~60 s (±25%) from minute 4 (`first_s` 240, `every_s` 60), only when the ally looks able to come. A request to the human player is an Accept / Decline card with a 60 s timer; declining or letting it expire costs −3 relation.
- **Breaking a promise**: calling it off, disbanding the army or ordering it elsewhere before it launches costs −30 relation and +3 grudge with the ally, and the waiting legs go home. An army beaten on the way, or a target that changes hands / makes peace, ends the op as *failed* with no blame.
- The op stays open until every launched leg has fought and turned home (or stands still out of combat) and no siege is running at the target. A finished joint attack gives both allies +8 relation; it counts as won when the target site ends up with either ally or their siege beat the defenders.
- **Joint capture**: the capture ring counts every attacker in it, so the capture check counts the lead army plus its allies still in the siege (`capture_min_units` 6 between them). The lead army's owner takes the site; the allies march home.
- The HUD shows a gold "Joint attack with X on Y: m:ss" countdown under the lord feed; the minimap draws gold rings on both armies (through the fog) and on the target.

**Aid and defence.** When a hostile army is warned against a lord's site, every ally is told. The player gets a log line, a lord-feed plea and a gold minimap ping. An AI victim asks each ally for aid; the player asks with "Ask aid" (needs an ally; 90 s cooldown per ally).
- `AllianceOps.judge_aid`: refuse when the ally is threatened itself or was betrayed; otherwise s = 0.3 + relation/100 × 1.2 + (roll − 0.5). s ≥ 0.3 and power (garrison + its biggest free army) ≥ 0.4 × the attacker → **army** (its free army, else 60% of the garrison with 2+ units, Defend Walls at the victim; when none can march it sends gold instead); else s ≥ 0 → **40 gold** (if it holds 80+) or **60 grain** (if it holds 120+); else refuse with a reason. Round 8: base 0.3 (was 0.1), army ratio 0.4 (was 0.6).
- An AI plea to the player is a card (45 s timer). Accept sends a free army, else 40 gold, else 60 grain. Answers move relation: help +10, refuse −4, ignore −10.
- **Honour crowns**: a lord that helped an ally in the last 10 minutes gets +1 crown; one that ignored a plea loses 1 (net −1..+1, applied through `Crowns.penalties`).

**Always-assigned troops (human player).** Every trained unit joins an army at once: the town's **rally army** if set (and standing in town), else the **home army** (the oldest formed army in town; created from the garrison when there is none). Units never sit loose: `Game._assign_step` enforces it every tick and `Game.unassigned_units()` is the invariant (0). If every army is away and the cap is full, recruits walk to the rally / oldest army. "New army", Raid and Attack from the town draw on idle home armies. AI lords keep their garrison pool (their controllers form strike forces from it). Saves are version 3; older saves get fresh joint-op state and their loose units move into armies on load.
- **Army cards** (top bar → Armies): drag a unit stack onto another card (mouse or touch), or pick a count on the slider and "Move to army ▾"; "Split" splits off the picked count, "Split half" halves every stack, "Merge into ▾" merges, "Rally" toggles the rally army. Armies only trade troops with armies standing at the same place (`Game.transfer_block_reason`).

## 39. The Road to the Crown (issue #194)

The title screen opens six sequential campaign missions on a parchment route. Each mission uses a fixed map seed, and the briefing shows mandatory objectives, a lord portrait, and the optional bonus. Completing all mandatory objectives together wins and unlocks the next mission. Each optional objective completed at victory earns one star, and replays keep the highest total. The route and stars are stored in `user://campaign.json`. Match saves track the current mission, timers, checklist state, and story preference. Restart uses the mission’s original setup.

Campaign starting stocks are listed as wood / stone / iron / grain / gold. Buildings listed in the table override their opening levels. All other costs, rates, unit stats, and crown sources use the standard rules. Road posts count once each when a player army halts at a waypoint. A scripted raid is survived when its warband is defeated or turns home while the player still holds a town. Fort and alliance goals require current ownership and an active treaty.

| Mission | Map, seed, difficulty and rivals | Ashford at start | Required objectives | Bonus |
|---|---|---|---|---|
| Ashford Rises | Small Riverlands, 19401, Easy, Baron | 125 / 65 / 37 / 80 / 18, Farm 1, no troops | Quarry 1 and Town Hall 2 | Storehouse 1 |
| A Price for Timber | Small Crossroads, 19402, Easy, Merchant | 210 / 130 / 40 / 100 / 25, Town Hall 2, Woodcutter 1, Quarry 1, Farm 1, no troops | Market 1 and sell a total of 40 wood to the Bank after the Market opens | Market 2 |
| The High Passes | Normal Highlands, 19403, Easy, Baron and Warlord | 170 / 150 / 100 / 240 / 60, Town Hall 2, Military 1, Woodcutter 1, Quarry 1, Farm 2, 4 footmen | Train 8 soldiers and halt at 3 distinct road posts | Wall 1 |
| Fires at the Ford | Normal Riverlands, 19404, Easy, Warlord | 190 / 170 / 130 / 330 / 110, Town Hall 2, Military 1, Wall 1, Farm 2, Mill 1, Woodcutter 1, Quarry 1, 12 footmen, 8 spearmen, 10 bowmen | Set Defensive stance and survive all 3 raids within 8 minutes | Win 2 battles |
| Ink and Iron | Normal Crossroads, 19405, Normal, Warlord and Merchant | 230 / 215 / 140 / 450 / 125, Town Hall 2, Military 2, Market 1, Embassy 1, Farm 2, Mill 1, 14 footmen, 10 spearmen, 14 bowmen | Hold a fort while allied with the Merchant | Town Hall 3 |
| The Road to the Crown | Normal Crossroads, 19406, Normal, Baron, Warlord and Merchant | 340 / 285 / 155 / 480 / 155, Town Hall 2, Military 2, Market 1, Wall 1, Farm 2, Mill 1, Embassy 1, Woodcutter 1, Quarry 1, Iron Mine 1, 16 footmen, 12 spearmen, 14 bowmen | Hold 10 crowns within 30 minutes before a rival reaches the standard 12 | Hold both forts |

Economy is available throughout. Each subsequent mission adds the Market, military, stances, diplomacy, then crowns in order. Rivals use their named personalities. In Ink and Iron, Goldhaven starts with Embassy 1, Market 1 and Farm 1, and the Merchant starts at +55 relation with the player. Westmarch Fort starts at Wall 1 with 5 footmen, 4 spearmen and 3 bowmen. The Fires at the Ford bandit waves launch at 60, 150 and 240 seconds, with a base force of 4 footmen, 2 spearmen and 2 bowmen per wave, scaled by difficulty with no growth. Random events and quiet-spell prompts return in the final mission.

The checklist refreshes once per game second, and each objective’s first completion triggers a toast and sound. Scripted lord messages play at launch, at 45 / 30 / 65 / 130 / 75 / 360 seconds respectively if the mission is still in progress, and at the result. Opening the Market in A Price for Timber can bring its mid-mission line forward. The briefing and lord feed can skip the messages.

## 40. Late game: wonders, royal titles, endgame crises (issue #195)

Matches used to flatten out after Town Hall 3. The late game adds three long goals that every lord can see and contest. Tuning lives in `data/late_game.json`; bookkeeping in `LateGame` (`scripts/sim/late_game.gd`, own seeded RNG), Game wiring in the "Issue #195" section of `game_state.gd`, AI use in `LateGameAi` (`scripts/ai/late_game_ai.gd`). It runs with the match arc.

**Wonders** (one lord can finish each; needs Town Hall 3 in the host town, one project per lord, one wonder per town):

| Wonder | Favoured by | Stage cost (x3 stages, 50 s each) | Crowns | Lasting effect |
| --- | --- | --- | ---: | --- |
| Great Cathedral | Baron | 80 wood, 130 stone, 20 iron, 2 gold | 2 | the lord's towns are spared plague and peasant revolts, famine hits them half as hard; its vote counts double in title contests |
| Grand Market Hall | Merchant | 130 wood, 80 stone, 20 iron, 2 gold | 2 | +3 gold / min in the town that holds it |
| Royal Citadel | Warlord | 80 wood, 110 stone, 50 iron, 2 gold | 2 | a free Spearman joins the garrison every 60 s (up to 16 units at home) |

- Resources trickle into the next stage's purse (Wonders & Titles panel: *Contribute*); a fully paid stage takes 50 s to raise. Progress = stages + half for the purse, half for the stage timer.
- A raid on the host town delays the stage under way by 20 s (or spills 20% of the purse). Capturing the town hands the works (or the finished wonder, with its crowns) to the captor.
- When one lord finishes a wonder, every other project of it is abandoned.
- At stage 2 the other AI lords form a 240 s **wonder coalition** against the builder (once per project; the normal coalition cooldown applies), and every AI scores attacks on a lord whose wonder is at stage 2+ x1.8.
- Each wonder appears next to its town in four construction stages and carries the builder’s banner. See §44 for the ceremony and distance detail.

**Royal titles** (one per lord, +1 crown each, open from 15:00):

| Title | Favoured by | Bonus | Obligation |
| --- | --- | --- | --- |
| Marshal | Warlord | +1 army cap in every town | loses the title when an ally loses a town to a third lord, or when a foreign invasion is beaten without the Marshal |
| Treasurer | Merchant | +2 gold / min at home | pays a 6 gold levy to the lord with the fewest crowns every 5 min; failing to pay loses the title |
| Chancellor | Baron | vote counts double | breaking a treaty (betrayal) loses the title |

- **Claim**: a vacant title, at least 6 crowns, and at most 1 crown behind the leader. A stripped lord cannot claim for 360 s.
- **Contest**: a lord without a title and at most 1 crown behind the holder can challenge it after the holder has held it 180 s (then a 300 s cooldown per title). For 120 s every other lord votes (AI: relations / 50, +2 when allied, +0.3 x goodwill, -0.4 x grudge, -0.5 against the crown leader; the player votes in the panel). Each battle won between the two contestants during the contest counts as one vote. Ties keep the holder.
- AIs claim their favourite title first (a lord short of 12 gold leaves the Treasurer alone), and contest it every 90 s when the expected vote favours them or the holder is their declared target.

**Endgame crises** (from 30:00, checked every 60 s): 18% chance per check, 45% when the leader is 3+ crowns ahead of second place. At most 2 per match, never the same kind twice, 420 s apart, one at a time.

| Crisis | Weight | Effect |
| --- | ---: | --- |
| Succession dispute | 2 | the crown leader loses 1 crown for 240 s and the runner-up (without a title) contests its title; pay 15 gold to settle early (AI after 30 s) |
| Peasant revolt | 2 | rebels (8 footmen, 4 spearmen, 3 bowmen, +3% per citizen) raid the most populous town not under the Great Cathedral |
| Foreign invasion | 3 | a foreign host (5 footmen, 4 spearmen, 3 bowmen, 2 crossbowmen) lands at the waypoint farthest from the crown leader's largest town and raids it for up to 420 s. AI lords with a free army of 4+ hold the road ahead of it (the invaded lord defends its outskirts). When the host is beaten or worn down to half strength, every lord that fought it (and the invaded lord) earns **+1 crown** for the rest of the match |
| Famine | 2 | for 240 s every town loses 0.5 grain per citizen per minute |

**UI**: the crown strip has a *Wonders & Titles* button that opens the `RealmPanel` (every lord's wonder progress, title holders with bonus / obligation, open contests with vote buttons, the active crisis with *Settle*). The arc HUD lists the active crisis and title contests. Wonder, title and crisis news go to the event log, toasts and the lord feed (new `wonder`, `title`, `crisis` lines per lord). The end screen lists wonders built, title holders and crises.

**Save format 4** adds `Game.late_game`; older saves load with an empty late game.

## 41. Settings and Classic scenery (issue #198)

- Scenery batches use 112 m cells. Low, Medium and High display 50%, 75% and 100% of the scatter out to 260, 310 and 380 m. Medium swaps to full tree models within 85 m and High within 155 m. Far foliage uses five-sided crowns. Rocks and roadside props draw within 125 m. Scenery scatter and the ground receive shadows without casting them.
- Town life updates at up to 12 Hz within 70 m and 4 Hz farther away. The existing 125 m visibility limit still applies.
- The title and pause menus share settings stored in `user://settings.cfg`. Low, Medium and High render the world at 80%, 90% and 100% resolution by default. Selecting a preset restores its defaults. Shadows, particles, scenery density (25–100%) and render scale (50–100%) can then be adjusted individually.
- Auto samples the first focused web view for 3 seconds after a 1-second warm-up. It chooses Low below 40 FPS, Medium from 40 FPS to below 55 FPS, and High from 55 FPS. The result is reused when returning to Auto. On desktop, Auto starts at High.
- Master, music, sound effects and ambience use independent volume controls. Defaults are 80%, 60%, 100% and 100%. UI scale is 80–150%, text size is 90–125% and keyboard, edge-scroll and drag pan speed is 50–200%.
- Tab and arrow keys navigate the title, pause and settings menus. Tooltips remain visible while their control has focus. Global and selection hotkeys can be rebound to a single key, with duplicate assignments rejected. Escape and navigation keys stay reserved. Reduce Motion skips camera tweens and shake and halves the preset particle budget.
- The optional color-blind palette uses a blue triangle for the player, a pink square for the Baron, an orange diamond for the Warlord, a yellow circle for the Merchant and a gray cross for neutral sites. The site markers and territory markings share these symbols. Roads use solid lines, bridges use double lines, fords use dots, passes use long-short dashes and tracks use short dashes. High-contrast HUD adds opaque backing and brighter text and borders.

## 42. Living trade roads: caravans, escorts, ambushes, embargoes (issue #202)

Tuning lives in `data/trade_roads.json` (read via `TradeRoads.cfg()`); the rules are in `scripts/sim/trade_roads.gd` (`Game.trade_roads`).

- **Caravans.** A fill on the standing-ask book no longer lands at once. The buyer's gold moves immediately (the seller is paid, the Bank fallback stays instant), the seller loads the goods, and caravans walk the road graph from the seller's town to the buyer's at **2.4 m/s** × the route speed. One caravan carries up to **40 units**; a bigger fill splits into up to **3** caravans (2 m apart). A top-up within **6 s** of the same seller → buyer → resource joins a caravan still on its first edge. Goods on the road count against the buyer's free storage, and the AI's buy target subtracts them, so towns never double-buy. Caravans never pass through a third town.
- **Routes.** Each lord picks *Safest* or *Fastest* (defaults: Warlord fastest, the rest safest; the player sets it in Diplomacy → Trade). Fastest minimises travel time; safest multiplies each edge's time by 1 + 3 × 10 × its ambush chance. Route speed / risk: main road 0.85 / 0.45, bridge 0.85 / 0.6, ford 0.75 / 1.0, forest track 1.1 / 1.6, pass 1.0 / 1.8. Main roads are slower but safer; tracks and passes are quick and ambush-prone.
- **Land.** A road node belongs to the owner of the nearest town or fort within **52 m** (the Exchange is open country). Lords whose land touches a node also watch its neighbours (×0.5).
- **Land ambushes.** When a caravan starts an edge, every hostile lord holding or watching it rolls **4.5%** × route risk × personality (Warlord 1.7, player 1.0, Baron 0.6, Merchant 0.35); the seller itself rolls at ×0.5. Allies, peace treaties and trade pacts never ambush. During a *Bandit warband* world event, edges within 2 hops of its town roll 4.5% × route risk × 2.5 for the bandits. The raider strength is 3 + 0.08 per match minute.
- **Raiding armies** (raid, capture or intercept orders, and bandit warbands) that pass within **6 m** of a hostile caravan away from a town or fort ambush it (then wait 40 s before the next).
- **Escorts.** Each lord sets how many soldiers ride with each caravan it buys (0-4 in transit at once; AI: Merchant 2, Baron 1, Warlord 0). They leave the garrison (still paid as units away), ride only with cargo worth at least 10 gold, cut the ambush chance by 12% each (to at least 30%), and fight: the escort wins with chance E / (E + A), E = 1.5 per rider. A won fight may cost one rider; a lost one costs half the escort. Survivors return home when the caravan lands.
- **Loot.** A taken caravan's cargo goes into the raider's home town (army) or first town (land ambush); bandits destroy it. The buyer's gold is lost. The victim gains +0.5 grudge and −3 relation towards the raider.
- **Embargoes.** A lord may declare an embargo on another (Diplomacy row → *Embargo*): for **300 s** there is no trade between them on the book and the target's caravans are routed around the embargoing lord's land (fills that cannot be routed are skipped). It costs −6 relation and gives the target +1 grudge. Allies and trade-pact partners cannot embargo each other. AI lords check every 120 s from 7:00, at most one embargo each: Warlord 20%, Baron 8% (against the crown leader by preference), Merchant never; the target is the lord they hold the most grudge against (at least 2).
- **Trade pacts** are a treaty kind (`trade_pact`, **7 min**): safe passage for both lords' caravans, and when one partner's caravan crosses the other's land the land holder takes a **5%** toll share of the cargo's price (once per caravan). Judging: kind base −0.2, Baron 0, Merchant +1.1, Warlord −1.4, plus 0.5 × trade weight × greed. AI lords propose pacts on their own cadence (every 150 s from 4:00, to the lord they like best above −20 relation): Merchant 60%, Baron 20%, Warlord never; the AI never trades a pact proposal for its usual treaty proposal.
- **UI.** Owner-tinted carts (cargo box in the resource colour, two riders when escorted) on the map and on the minimap, a *Trade* toggle on the minimap for the trade-routes overlay (each visible caravan's path ahead, both on the minimap and the map), a hover tooltip (goods, from / to, ETA, route preference, escort) on both, and lord-feed lines when a lord robs your caravan, has its caravan robbed by you, or declares an embargo on you. The event log records every ambush, escort defence and embargo involving the player.
- **Saves** are version 6. Older saves load with empty trade roads (no caravans, embargoes or preferences).

## 43. Live-build presentation (issue #205)

- Menu and campaign tooltips appear after 0.3 s of hover or on keyboard focus. They wrap within 340 logical pixels and sit 6 pixels from the hovered or focused control. Leaving the control, window focus loss and screen changes clear the previous tooltip.
- Build card titles wrap and the full name and level cap appear in the tooltip. Queue chips scroll horizontally above the town card and step aside for modal dialogs. Trades use aligned resource, seller and rate columns with alternating row backgrounds and 12–14 px base text. Text-size settings scale the labels.
- Army names use a 12–17 px base font size. Close names shrink and fade below 65 m. Far names start shrinking at 205 m and fade out from 265 to 365 m. The map places capitals, forts, other towns, landmarks and roads in that order. A label needs 4 px of clearance around its outline. Road names fade in from 145 to 175 m and fade out from 215 to 280 m. Base map font sizes are capped at 27, 22, 20, 16 and 13 px in priority order. The text-size setting scales these limits. Terrain icons share the space left by higher-priority labels.
- Medium and High warm the daylight and soften the existing directional shadows. Depth haze spans 110–400 m in matches and 65–190 m on the title scene, with maximum strengths of 24% and 34% on Medium and High. Both apply a mild contrast and saturation grade. High adds the GL Compatibility glow pass within 135 m.
- Low keeps flat ground and water. Medium and High sample a repeatable 256 × 256 grass, dirt and rock texture over a 108 m tile and batch a worn verge about 0.85 m beyond road edges. Rivers, the Lake Shrine and fords use scrolling normal maps and shore foam. Reduce Motion holds the water effect still.
- Towns batch their empty plot pads in one MultiMesh. Owned sites use one shared dressing mesh per plot style. Fallow plots have tilled rows and active plots show fences and stockpiles appropriate to the building. The dressing appears within 85 m on Medium and 125 m on High. With two or more buildings, town walkers use the open yard lane between buildings.
- Scaffolding uses one timber mesh and one optional foundation mesh. Towns keep up to four idle scaffold frames for reuse. Timber draws within 125 m and the foundation remains visible at strategic zoom. Marching armies share up to three dust emitters on Medium and six on High. Each emitter uses up to eight particles within 105 m. Low and Reduce Motion skip marching dust.


## 44. Late-game spectacle and photo mode (issue #207)

- **Wonders.** The Great Cathedral, Grand Market Hall and Royal Citadel each have a foundation, scaffold and half-built mesh from 0%, one-third and two-thirds progress. The completed silhouette appears when the wonder is finished. A simpler version takes over at 135 m. Completion adds a 3.2 s light shaft and banner unfurl, with a crowd cheer audible nearby or for the player's wonder. *Wonder completion camera* is an opt-in setting. It takes 1.55 s to glide to the player's newly finished wonder when the map is available. Reduce Motion skips the glide and unfurl.
- **Crises.** The Foreign Invasion's sea-green army wears a forked standard and a smoke plume rises behind its arrival point. Peasant Revolt places torches, fires and a nine-person crowd near the town hall, with a short angry crowd sound. Famine withers farm crops and dulls the ground immediately around each afflicted town. Succession Dispute installs two rival banners on the disputed keep. The visuals follow the current crisis when loading a save.
- **Royal titles.** The Marshal, Treasurer and Chancellor use distinct crests next to lord standings, on town markers and in the minimap legend. A crest and animated notice announce a claim or contest for 3.5 s. Votes also get a result notice.
- **Campaign.** Each new mission opens with its briefing over an 8 s fly-through of the mission terrain. A 6 s victory pan frames the towns and forts held by the player with the closing narration. The player can skip either shot with the on-screen button or Escape. Skip Story and Reduce Motion bypass these camera sequences, and loaded missions resume at the map.
- **Photo.** Open *Photo* in the pause menu to fly the camera with WASD, Q/E and right-drag, or use the on-screen movement buttons and drag on touch devices. Scroll dollies along the view. The time-of-day slider previews lighting without advancing the match. The camera hides the HUD and map markings, and the PNG capture also hides the photo controls. It downloads in the browser and saves to Pictures on desktop, with the game's user folder as a fallback. Depth of field is available in Forward+ and Mobile. The shipping GL Compatibility renderer displays the control as unavailable.

## 45. Town life, realm edicts and reputation (issue #209)

### Town mood and unrest

Each held town starts at **60 mood** on a **0–100** scale and drifts up to **6 points per minute** toward its target. Forts are excluded. The target starts at **55** and adds the following effects.

| Factor | Target change |
| --- | ---: |
| Well-fed citizens | +6 |
| Hunger | −25 |
| Market L1 or higher while fed | +8 |
| Town Hall taxes | −4 per gold/minute |
| Housing at 80% or more of population cap | −10 |
| Realm defeats in the past 240 seconds | −6 each, up to −24 |
| Burned fields | −3 each, up to −15 |
| Plague in town / realm famine / local revolt or invasion | −15 / −12 / −10 |
| Just / Tyrant lord | +6 / −6 |
| Active edicts | See below |

The Market represents a second food source alongside grain. The Edicts & Mood panel and own-town info show up to three factors ranked by absolute effect. Town labels and the minimap's Mood mode show the current mood band. A sack caps the captured town's mood at **40** and clears its unrest timer.

At **70+**, production rises **10%** and recruits train **15%** faster. Below **35**, both slow **10%**. After **60 seconds below 25**, a strike sets production to **60%** of the usual rate before edict modifiers and ends when mood reaches **35**. During a strike, mood below **15** contributes toward a **120-second** revolt timer. Time at or above 15 drains the timer. A revolt resets mood to **45** and triggers the Peasant Revolt crisis at that town when available. A local rebel raid with **4 Footmen and 2 Spearmen**, scaled by **5% per citizen**, is the fallback. AI lord feed messages announce strikes and revolts.

### Realm edicts

Edicts apply to all of the lord's towns. A realm can maintain **3** at once. A standing edict can be revoked after **60 seconds**. It can be enacted again once both its enactment cooldown and half that cooldown after revocation have elapsed. Festival ends on its own. Costs come from the realm's home town.

| Edict | Benefit | Cost and trade-off | Cooldown |
| --- | --- | --- | ---: |
| Harvest Tithe | Grain production +25% | Mood target −8, reputation −0.6/min | 180 s |
| Conscription | Recruit speed +35% | Production −10%, mood target −5, reputation −0.3/min | 180 s |
| Market Charter | Quick swaps spend one less resource per unit, to a minimum of one | 10 gold to enact, gold production −20%, mood target +3, reputation +0.2/min | 180 s |
| Festival | Mood +10 immediately and target +20 for 120 s | 15 gold and 30 grain to enact, reputation +4 | 480 s |
| Martial Law | Clears and prevents unrest | Mood target −4, drift at 40% of normal, −1 crown, reputation −6 on enactment and −1.2/min | 300 s |
| Open Roads | Caravan speed +25%, gold production +10% | Road ambush risk +60%, mood target +2, reputation +0.1/min | 180 s |
| Poor Relief | Mood target +10, reputation +1/min | 1 gold per held town per minute, lapses if unpaid | 180 s |
| Forced Labour | Wood, stone and iron production +15% | Mood target −12, reputation −1.5/min | 240 s |

AI lords review policies from **60 seconds** into the match and every **45 seconds** afterward. They score town mood, war, gold, markets and caravans alongside the personality preferences in `data/edicts.json`. Harvest Tithe gets a higher score when any town will run out of grain within **150 seconds** at its current rate. A score of **1.0** or more can trigger enactment. An active policy below **0.2** can be revoked. The Baron favours relief and festivals, the Warlord leans toward conscription and martial law, and the Merchant prefers market and road policies. The human-like bot uses the same checks during its own turns and spends one action per policy change.

### Reputation and saves

Reputation starts at **0** and ranges from **−100 to +100**. Betrayal costs **20**, ignored aid **6**, sacking another lord's town **8**, and a revolt **10**. Answering aid earns **4**. Without a net edict reputation effect, reputation drifts toward zero at up to **0.5 points per minute**. At **+40 or above** the lord is Just and gains **1 crown**. At **−40 or below** the lord is a Tyrant, loses **1 crown**, and cannot claim or challenge for Chancellor. Diplomacy weighs the proposing lord's reputation, scaled to **−1 to +1** and multiplied by weight **1.2** and the receiving lord's justice preference (**1.5** Baron, **0.5** Warlord, **1.0** Merchant).

Save version **7** preserves mood, factors, unrest timers, defeats, active edicts, cooldowns, AI decision timers, reputation and town-life counters. Versions **1–6** remain readable and start this system with mood **60**, neutral reputation, and empty edicts and unrest. Town production, recruitment and swap modifiers are rebuilt on load.

## 46. Siege warfare: camps, engines, sallies, breaches, starvation (issue #212)

Captures used to be one fight at the gate. A siege is now a phase with choices for both sides. Tuning lives in `data/siege.json` (`SiegeWarfare.cfg()`); the rules are in `scripts/sim/siege_warfare.gd` and the "Issue #212" section of `game_state.gd`.

### Assault or invest

An army with an Attack (capture) order that reaches enemy walls either **assaults now** (the live siege battle as before) or **invests** the site and pitches a **siege camp** outside the gate (tents and a banner on the map). The player picks the plan in the siege panel while the army marches (Assault is the default). AI lords choose by personality and strength (power over the site's defence): they assault at once at **2.2 : 1** when the wall needs nothing more, always invest below **1.6 : 1**, and otherwise invest with chance **0.8** Baron, **0.85** Merchant, **0.45** Warlord and **0.6** for the human-like bot. Friendly armies that reach an invested site join the camp.

While a site is invested:

- **Caravans** to and from it cannot be sent, and **gold or grain aid** cannot reach it. Only an army can break the siege.
- The camp cuts the fields: the town loses its grain income, and grain drains by **max(0.6, 0.65% of the stock at investment) + 0.01 per garrison soldier** each second (**×1.4** with archers on the walls). Forts hold **110 s** of stores.
- Once the granary is empty the town **starves**: garrison morale falls by **0.0125/s** (fed, it creeps back toward **0.55** at most). Morale multiplies the garrison's damage in an assault from **55%** (morale 0) to **100%**.
- At morale **0** the garrison **surrenders**: it is lost and the camp's strongest army takes the town (the normal capture rules: levels −1, stock halved).

### Engines built on site

Engines are paid in wood (and stone for a catapult) by the camp's home town and built one after another:

| Engine | Cost | Time | Effect in the assault |
| --- | --- | ---: | --- |
| Ladders | 30 wood | 14 s | **30%** of the melee climb over the wall at once; **35%** of the climbers fall |
| Ram | 60 wood | 30 s | Gate HP **−65%**; batters an L3+ gate like a Siege Engine |
| Siege tower | 110 wood | 50 s | Wall-top defenders' accuracy **×0.55** |
| Catapult | 80 wood, 20 stone | 40 s | Bombards wall sections at **14 HP/s** during the camp; gate HP **−20%** |

An army's own Siege Engine units count as a ram, its Catapult units as catapults (each bombards at **9 HP/s**). Against an **L3+** wall bombardment is halved. The wall level decides what an assault needs (any one set): L1 ladders or a ram; L2 a ram, or ladders and a tower; L3 ram and tower, or ram and catapult; L4–L5 ram, tower and catapult. A breach opens any wall. The Assault button storms with every camp army; storming without the engines is allowed but the gate holds as before.

### Wall sections and breaches

Each wall has **4 sections** with a quarter of the wall's HP each. Bombardment hits the most damaged standing section. A section at 0 is a **breach**: the assault starts with the wall open, and the town shows the gap. A wall brought down in an assault also leaves a breach. **Breaches stay after the siege until repaired**: the owner sets masons to work (**18 HP/s** for **0.06 stone per HP**). AI lords repair at once.

### Defender choices

- **Sally out**: the biggest wall army (else **65%** of the garrison's non-siege units) charges the camp in a field battle; the surprise gives the camp **0.35** morale shock. A won sally burns every engine and the build queue and gives **+0.15** morale; a lost one costs **0.12**. **60 s** cooldown.
- **Boiling oil** (30 wood, 15 gold): kills **12%** of the attacker's melee at the start of the next assault.
- **Archers on walls**: each ranged defender kills **0.0018** camp soldiers per second, but the garrison eats **×1.4** grain.
- **Call allies** through the aid system. Allied relief armies that reach the invested town attack the camp; a won relief battle burns the engines, gives **+0.25** morale and breaks the siege once the camp armies have fled.

AI defenders put archers on the walls when they have **3+** ranged soldiers (and take them down when grain falls under a quarter), heat oil when they can pay, repair breaches, call their allies again **95 s** into the siege (the warning already asked once) and sally at **0.8 : 1** (or desperately at **0.45 : 1** when starving with morale under **0.35**). AI attackers queue the cheapest missing engine set, add a catapult against L2+ walls, storm when ready at **1.8 : 1** Baron, **2.0 : 1** Merchant, **1.3 : 1** Warlord, **1.5 : 1** human-like bot, storm anyway after **330 s** if ready at **0.9 : 1**, and lift the siege **60 s** later. Joint-op legs in a camp stay in the op.

### UI and saves

The **siege panel** (top left) shows the camp (armies, soldiers, odds), food left, a garrison morale bar, wall sections and breaches, engines built, the build queue and what is still needed, with the attacker's engine buttons, Assault and Lift siege, or the defender's Sally out, Boiling oil, Archers on walls, Repair wall and Call allies. Lords announce camps, starvation, relief and lifted sieges in the lord feed; the event log reports breaches, starvation and engines.

Save version **8** stores the camps, build queues, repairs and per-section wall damage. Versions **1–7** load with no camps and whole walls.

## 47. The living chronicle: moments, named heroes, grievances (issue #214)

Each match keeps a chronicle (`Chronicle`, `scripts/sim/chronicle.gd`, tuning in `data/chronicle.json`). It is a sim-side recorder: Game calls it from the events that already happen (battles, sieges, treaties, wonders, titles, caravans, revolts, match end). It does no per-tick work and is saved with the match (save version **8**; older saves start an empty chronicle).

### Moments and drama

Every moment has a base drama score (0–100), **+15** when the player is involved and **+10** the first time that kind happens (not for first blood or the match end). Each entry gets a line in the lord-voice style from the `lines` pool. The chronicle keeps the **60** most dramatic entries and drops the lowest first.

| Moment | Drama | When |
| --- | ---: | --- |
| First blood | 45 | First battle between two real lords |
| Great battle | 30 + 2 per 10 soldiers over 40 (max +40) | Any fight with **40+** soldiers |
| Betrayal | 70 | A treaty broken early |
| Joint attack broken | 55 | An ally abandons a joint attack |
| Wonder finished / seized | 65 / 60 | Late game |
| Title claimed / stolen | 40 / 60 | A challenger wins a title vote |
| Town captured | 50 | Any capture of a town by a lord |
| Siege broken / relief | 55 / 75 | Defenders win after a breach; relief = an allied army or an army from another town in the defence |
| Caravan fortune lost | 35 + gold/50 (max +30) | A caravan carrying 150+ gold is taken |
| Revolt | 55 | Mood-triggered revolt |
| Last town / comeback | 50 / 85 | A lord drops to one town / climbs back from one town to three |
| Lord falls | 80 | A lord loses their last town |
| Hero named / hero falls / company named | 40 / 70 / 30 | See heroes |
| Crisis | 45 | An endgame crisis starts |
| Match end | 100 | The verdict |

The drama histogram uses the bucket edges **20 / 40 / 60 / 80**.

### Named heroes

After every battle a commander's deeds are counted. The first epithet whose need is met names the commander once (`Commander.epithet`, shown as "Edric the Unbroken" in battle reports, the commanders list, the battle panel and the lord feed):

| Epithet | Need |
| --- | --- |
| the Unbroken | 3 defensive siege wins at one place |
| the Giant-Slayer | 1 win while outnumbered **1.6 : 1** or worse |
| the Conqueror | 2 town captures |
| the Red | 120 kills |
| the Bold | 3 wins |
| the Scarred | 2 wounds and 2 wins |

An army that reaches the **Elite** veterancy rank earns a company name from its home town ("Old Guard of Ashford"). A named commander's death is a **Hero falls** moment and a grievance for their lord. AI heroes speak in the lord feed; the player's heroes go to the event log.

### Grievances

AI lords remember specific grievances per culprit (the newest **3**): broken treaties, broken joint attacks, towns taken, caravans robbed, heroes slain, titles stolen and wonders seized. **60%** of threat, taunt, refuse and betrayed lines to the player add a remembered grievance ("We have not forgotten that you broke our joint attack at Redmoor."). Refusals of the player's proposals and joint attacks append it to the reason. Grudges and reputation still drive the decisions; grievances give them a history.

### End-of-match chronicle

The end screen opens on a parchment scroll with the **8** most dramatic moments in time order (each with a small drawn vignette), the realm's heroes and the realm's fate (winner, time and towns held). **Match stats** switches to the crowns chart and numbers. **Copy chronicle** puts a plain-text version on the clipboard.

### Harness

The playtest report adds a Chronicle line: entries per match, the drama histogram, entries by kind, heroes, companies, hero deaths, grievances and recalled grievances. A unit test checks that recording an entry costs well under a millisecond.

## 48. Diplomacy 3: peace terms, vassalage, marriages and hostages (issue #219)

`Accords` (`scripts/sim/accords.gd`, tuning in `data/accords.json`, `Game.accords`) keeps vassals, marriages, hostages and inheritance claims and does the judgement maths. `Game` applies the effects. Saved with the match (save version **10**; older saves start with empty accords). New player commands (`execute_hostage`, `release_hostage`, `buy_independence`, `declare_independence`, `demand_fealty`) are recorded for replays.

### War score

A lord's war score against another runs from **-1** (losing badly) to **1** (winning): **0.45** × power (army ratio, clamped), **0.25** × towns difference, **0.08** × crowns difference and **0.05** × hurt dealt (grudge difference).

### Peace with terms

A `peace` treaty (**12 min**) needs a war and ends it. It does not count toward the pact cap. It can carry these terms:

| Term | Value to the receiver (judge points) |
| --- | --- |
| Tribute | **0.18** × gold/min × greed (the payer loses the average of 1 and greed). Default **3**, max **12** gold/min |
| Cede a fort / town | **1.4** / **3.2**. A lord never cedes its last town |
| Lift an embargo | **0.6** (half that to the lifter) |
| Hostage | **0.9** (half that to the giver) |

The judge adds base **-0.4**, the personality's peace trait (Baron **+0.6**, Merchant **+0.4**, Warlord **-0.6**), **-2.2** × its war score, **0.8** × the proposer's reputation / 100, **0.8** × relation / 100, **-0.25** × grudge (max 8) and **-2.0** per betrayal of the judge by the proposer. A score of 0 or more accepts. Within **3** points it counters with more tribute (and a hostage from an oathbreaker). The winner asks for tribute (**3 + 4 × war score**), a hostage if the loser betrayed it or it is the Warlord, and a fort (or a spare town) at war score **0.6+**. The loser offers tribute and a hostage.

A ceded site changes hands with its buildings. The garrison walks home. On peace, both sides' grudges are halved. Breaking a peace costs **2×** the betrayal reputation, a grudge of **8** and **-40** relation with every other lord. AI lords look for peace every **90 s** (±25%) from minute **5** and offer it when their desire is above **0.3**.

### Vassalage

When an AI lord would take another lord's **last** town, the beaten lord may swear fealty instead. The victor accepts with its personality's chance (Baron **85%**, Merchant **80%**, Warlord **55%**). A lord kneels at most **2** times. The player always takes the town when it captures one, but the player's own last town can be spared. A lord at war with another may also **demand fealty** at war score **0.5+**. The AI demands it at **2.5 : 1** power. The target accepts at war score **-0.6** or worse, or at **-0.4** when it is down to one town.

A vassal pays **4 gold/min** to its liege and gives it **+1** crown per vassal (max **+2**). It signs no treaties with its liege, joins the liege's wars (target bias **1.6**) and can only be attacked by lords at war with its liege. Vassals do not count as standing lords for the crown victory. It breaks free in one of these ways:

- **Buy freedom:** **400** gold, from **3 min** after kneeling.
- **Rebel:** needs **90%** of the liege's power or a liege with reputation **-25** or lower. AI vassals check every **60 s** from **4 min** after kneeling, with a **25%** chance × the rebel trait (Warlord **1.4**, Merchant **1.0**, Baron **0.6**). The chance is ×1.5 against a hated liege. A rebellion costs **-40** relation and a grudge of **4**.
- **The liege falls:** the vassal is freed.

### Marriages

A `marriage` treaty (**25 min**) needs peace and relation **+15**, one marriage per lord. It gives each spouse **+1** crown. AI lords consider one every **150 s** from minute **6** (personality trait: Baron **+0.8**, Merchant **+0.5**, Warlord **-0.3**). When a spouse lord is eliminated, the other inherits its forts and a claim on the lost town. The claim gives target bias **1.8** and a **claim won** moment when the town is taken. Breaking a marriage costs **1.5×** the betrayal reputation.

### Hostages

A hostage (named from a list) guarantees a peace. It goes home when the treaty ends. When the giver breaks the treaty, an AI holder executes the hostage with its personality's chance (Warlord **75%**, Merchant **30%**, Baron **15%**) or releases it. The player is asked in Diplomacy. An execution costs **-10** reputation. A release gives **+6** reputation and **+5** relation. Executing a hostage under a live treaty breaks the treaty. A lord holds at most **3** hostages. Peace signed and broken, fealty, rebellion, independence, marriage, inheritance, claim won and hostage executed / released are all chronicle moments.

### UI

The Diplomacy panel has a peace terms builder per lord at war (tribute slider, cede, lift embargo, hostage, with the AI's verdict and counter), a vassal list (liege, vassals, tribute, Buy freedom / Rebel with reasons), hostage rows (Execute / Release), marriages and the Demand fealty button. Lord-feed messages use the `d3_*` lines in `data/accords.json`.

### Human-like player

The harness bot (`data/ai.json` `human_like_player`) sues for peace at war score **-0.3** or lower (every **2 min**, conceding the counter-terms if the first ones are blocked). It demands fealty once at **0.6+**, buys its freedom or rebels when it can, releases hostages after **5 min** and tries one marriage every **4 min** from minute **7** with the lord it likes best.


## 49. Onboarding and encyclopedia (issue #216)

- **How to Play** in the title and pause menus introduces the current systems with illustrated cards linked to the encyclopedia. In a match, **?** opens the encyclopedia and pauses play. The pause menu also lists it. **F1** by default opens the keyboard shortcuts.
- The encyclopedia searches across categories and shows the current definitions for units, buildings, roads, combat, diplomacy, trade, and the late game.
- First encounters such as caravan ambushes, joint attack requests, crises, and title contests show dismissible links to their articles. The hint history follows the save slot in `user://onboarding.cfg`. **Don't show hints** in Settings turns off these cards.

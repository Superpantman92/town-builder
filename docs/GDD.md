# Lumbria: Crowns & Roads — GDD (Game Designer, prototype values, tune later)

> Armies, orders, map combat and UI are redesigned in [docs/REDESIGN_ARMIES_UI.md](REDESIGN_ARMIES_UI.md); where they differ, that doc wins.

## 1. Pillars
- Cosy but cutthroat town economy; every upgrade matters.
- Armies march along real roads; you can see them coming; timing is the game.
- TABS-lite battles: readable, a bit chaotic, fun to watch.
- Trade and alliances (Catan feel) matter as much as swords.
- 30–45 min matches. Player + 3 AI towns; hold 3 towns to win.

## 2. Resources
Wood, Stone, Iron, Grain + Gold. Warehouse (wood/stone/iron) and Granary (grain) have caps; Gold uncapped in Treasury.
50/50 rule: half of each resource from OUTER fields (outside walls, 8 plots, 2 per resource: Woodcutter, Quarry, Iron Mine, Farm; L1–10; 16/min at L1, x1.35 per level; raidable/burnable), half from INNER workshops (Sawmill, Masonry, Foundry, Mill; L1–5; each level adds output = average of its two fields, capped by level; safe unless town falls).
Grain upkeep per unit; at 0 grain one random unit deserts every 10 s.
Gold: taxes 1 gold / 10 pop / min (x1.2 if grain surplus positive); Market/Exchange sales; raid loot. Spent on elite units, upgrades, alliances.
Tools (Blacksmith tiers 1–3): Axes +15/30/45% wood; Picks same for stone & iron; Ploughs same for grain.

## 3. Buildings (inside walls)
Cost = base x 1.6^level; build time = 12 s x 1.5^level. One build queue (+1 at Town Hall 3).
- Town Hall L1–5: caps other buildings at TH level x2; +10% build speed/level.
- Houses L1–10: +20 pop cap/level; each building level costs 2 pop.
- Warehouse & Granary L1–10: cap 800 x 1.4^level. Hideout (Warehouse L3+) protects 15% of stock from raids.
- Wall L0–5: HP 0/1500/3000/5000/7500/10000; defenders +10%/level armour and ranged accuracy; L3+ only Siege Engine can breach.
- Barracks L1–5: footmen, spearmen; trained variants at L3.
- Archery Range L1–5: bowman L1, crossbowman L2, skilled bowman L3, arbalest L4.
- Siege Workshop L1–3: catapult L1, siege engine L3; needs TH3.
- Blacksmith L1–3: Weapons (+10% dmg/tier), Armour (+2/tier), Tools.
- Watchtower L0–4: intel (sec 6).
- Market L1–5: trade board, Market swaps and trader level (sec 7); buildable at Town Hall 1.
- Embassy L1–3: alliances, 1/2/2 ally slots.

## 4. Units (cost W/S/I/G + gold, upkeep grain/min, HP, armour, damage, range, accuracy, speed m/s, carry, train time, req)
- Footman 40/20/30/10 +0g, 1, 100, 2, 10–14, melee, -, 5, 40, 20s, Barracks 1
- Trained Footman 60/30/60/20 +5g, 1, 140, 4, 14–18, melee, -, 5, 50, 30s, Barracks 3
- Spearman 50/10/40/10 +0g, 1, 110, 3, 9–13 reach 2 m, strikes first, x2 vs siege, 5, 30, 22s, Barracks 1
- Trained Spearman 70/20/70/20 +5g, 1, 150, 5, 13–17 reach 2 m, x2 vs siege, 5, 40, 32s, Barracks 3
- Bowman 60/0/20/10 +0g, 1, 70, 0, 8–12, 20 m, 55%, 6, 20, 20s, Range 1
- Skilled Bowman 80/0/40/20 +5g, 1, 80, 1, 10–14, 24 m, 70%, 6, 25, 30s, Range 3
- Crossbowman 50/10/70/15 +10g, 1, 90, 3, 18–24 every 2.5 s, 18 m, 70%, 4.5, 25, 30s, Range 2 + Blacksmith 2
- Skilled Arbalest 70/20/110/20 +20g, 2, 110, 4, 26–34 every 3 s ignores 50% armour, 22 m, 80%, 4, 25, 40s, Range 4
- Short-range Catapult 150/120/60/30 +20g, 3, 200, 2, 60 to units (2 m splash, falloff, max 4 hit) or 150 to walls/buildings, 30 m, 40%, 3, 0, 60s, Siege 1; can't breach walls L3+ alone
- Siege Engine (covered ram) 250/150/150/40 +40g, 4, 450, 8, 300 to walls/gates/buildings only, melee, 2.5, 0, 90s, Siege 3
Combat: damage = uniform roll - armour (min 1). Real projectiles; a miss deviates and can hit someone else. Units target nearest enemy. Spears beat melee charge, archers beat slow units, catapults beat clumps, melee beats archers once closed. Wall defenders +25% range, -50% ranged damage taken. Gate HP = 40% of wall HP, default breach point.

## 5. Marches, raids, captures
Road graph: 4 towns (one per quadrant), 2 neutral forts at crossroads, central Lumbria Exchange (neutral market). Army speed = slowest unit; ETA = path length / speed.
Send: pick units + mode RAID or CAPTURE. Recall allowed until 75% of path covered.
Armies (redesign Phase A): trained units wait in the GARRISON; New Army takes units from it into a named army ("1st Army"...) that forms up in the town square. Army cap per town 2, +1 per Barracks level from L3 (L3 = 3, L4+ = 4, max 4). Orders: ATTACK, RAID (auto RETURN with loot), DEFEND OUTSKIRTS (outskirts defenders fight arrivals first, no wall bonus), DEFEND WALLS (joins the garrison behind the walls; idle armies in the square do too), RETURN, HALT (holds on the road, defends in road meetings), RETREAT (x1.2 march speed). No order change once an ATTACK/RAID march passes 75%. Marching column 2 abreast, 1.5 m spacing.
Defender on warning: MEET ON ROAD (pick intercept node, no walls; win = outskirts safe) or HOLD AT TOWN (wall bonus, outskirts exposed; a raid never assaults walls; raiders plunder fields while wall archers shoot those in range).
Raid result (attacker wins or town holds inside): loot stock up to total carry (not the 15% Hideout share), up to 25% of Treasury gold, optional burn toggle burns up to 2 outer fields (0 output until repaired at 50% of last upgrade cost). Survivors walk home with loot.
Capture: breach gate/wall, defeat garrison, hold Town Hall square with >=10 units for 60 s (banner raise; defender may counterattack). Success: town is yours, every building -1 level, stock halved.
Forts: neutral, 20 units, L2 wall, no economy. Owner gets +10% production, forward base. Don't count toward win.

## 6. Military intelligence (Watchtower)
- L0: "Attack incoming!" with ETA ±50%.
- L1: exact ETA + attacker identity.
- L2: relative size band (Smaller/Similar/Larger/Overwhelming vs your garrison).
- L3: composition (infantry/ranged/siege %) + mode (Raid/Capture).
- L4: exact counts; also spots armies on any road within 1 node of your territory.
Allies share intel at their own level.

## 7. Trade and alliances
- Trade board (primary; Place Trade K, also on the right-edge strip): Place Trade opens a panel with "I'll give" and "Give me" resource pickers. It is available from Town Hall 1 with no Market; the trader level is max(1, Market level). Lot size = trader level + 1 (L1 = 2, L5 = 6) and is applied to BOTH sides of the ratio, so a L1 trader offering 12 wood for 12 gold posts six 2-wood-for-2-gold lots. Steps 5 / 50 / 500 unlock at L1 / L2 / L3; the maximum give side per offer is 50 / 200 / 500 / 1000 / 2000 for trader L1–L5. Ratios are 1:1, 2:1, 1:2, 3:1, 1:3, 3:2 and 2:3 (give:want). Offers are rounded down to whole lots; there is no remainder lot. The give side is escrowed when posted, so it cannot be spent twice, and cancelling refunds the unsold lots. One click on a rival offer buys exactly one lot; a click on your own offer withdraws it. If the buyer's store (or the seller's store for the payment) cannot hold a whole lot, the lot is rejected and nothing is charged. AI rivals post fair-ish surplus-for-deficit offers on their loop and buy lots from player offers.
- Direct Market offers: post to AI towns (e.g. 200 wood for 120 iron); AI accepts if it matches its deficit and isn't hostile. 2 merchants per Market level, 500 carry each; merchants walk roads. Buildable at Town Hall 1.
- Fixed swap at any Market: 2:1 any resource, 3:2 (1.5:1) at Market L5.
- Lumbria Exchange: buy/sell for gold. mid = base x 20 / stock, clamped 0.4–2.5x base, 5% spread (no instant fee), stock drifts back to reference. Base: wood 1, stone 1, iron 2, grain 1 gold. Buying fills only the room left in the store and charges only that amount.

## 7b. Alliances
Propose at Embassy for 100 gold; slots 1/2/2 by Embassy level. AI relations -100..+100, accepts at >= +30. Fair trade +5, gift +1 per 50 resources, raiding that AI -50. Allies can't attack each other, share intel at their Watchtower level, can send reinforcements along roads that defend as your own. Raiding an ally breaks the alliance and drops all AI relations with you by 60.

## 8. AI rivals
- The Baron (blue): turtle builder; rushes walls + Watchtower, trades a lot, attacks only with overwhelming odds.
- The Warlord (red): early raider; targets weakest/least-defended town, burns fields, rarely allies.
- The Merchant (gold): trade economy; allies easily, mixed armies, goes after neutral forts.
Loop every 15 s: 1) fix biggest economic deficit, keep grain surplus positive; 2) spend on personality priorities; 3) target by power ratio (own army / target's estimated defence): raid if > 1.2 or target outskirts undefended; capture if > 1.8 and has siege; 4) when warned: meet on road if own army >= attacker estimate, else hold at town.
Difficulty multiplies AI production 0.8 / 1.0 / 1.25. No AI attacks the player in the first 5 minutes.
(Note: player's team is blue in art; give the Baron a different colour in-game if it clashes, e.g. purple/green.)

## 9. Win condition and start
Win: control 3 of 4 towns (capital counts; forts don't). Lose: capital falls while holding no other town. AI towns can capture each other and the player.
Start: Town Hall 1, Wall 0, Barracks 1, Warehouse 1, Granary 1, 2 Houses, all 8 fields L1, workshops L0, 500 of each resource, 200 gold, 6 footmen.

## 10. Art direction
Warm stylised low-poly medieval, 3/4 isometric camera. Grey crenellated stone walls, square towers, gatehouse, blue banners; timber houses with red-tile roofs; palisades, pines, bushes; dirt battlefields, stone bridges. Chunky readable units: player blue, enemies rust/brown. Arrows visibly in flight, catapult smoke, small fires on hits. Placeholder low-poly tonight.

## 11. Suggested phases
P1 map/roads/economy skeleton; P2 buildings/upgrades/build queue/HUD; P3 training, road marching, TABS-lite combat; P4 raids/captures/walls/warnings/intel/recall; P5 AI/Market/Exchange/alliances; P6 win/lose flow, balance, polish.

## Assumptions to confirm with Super PantMan
Only towns count toward win (not forts); resources wood/stone/iron/grain + gold; AI can capture player's town.

## 12. Prototype numbers added in phase 1
Data lives in `data/*.json`; these are the values picked where the sections above leave a gap.
- Base costs (W/S/I/G, gold 0), cost = base x 1.6^current level: Town Hall 84/84/56/42; Houses 56/35/14/28; Warehouse 63/63/28/14; Granary 63/42/21/14; Hideout 60/100/40/20; Wall 100/150/60/30; Barracks 100/80/90/40; Archery Range 120/60/70/40; Siege Workshop 150/150/120/60; Blacksmith 80/100/150/40; Watchtower 100/120/40/30; Market 60/45/30/40; Embassy 120/120/60/80; Sawmill 60/100/60/40; Masonry 120/40/60/40; Foundry 110/90/30/50; Mill 100/80/60/20; Woodcutter 28/42/35/21; Quarry 42/21/35/21; Iron Mine 49/42/21/21; Farm 42/42/35/11.
- Build time = 12 s x 1.5^current level / (1 + 0.1 x Town Hall level).
- Requirements: Hideout needs Warehouse 3; Archery Range and Blacksmith need Barracks 1; Siege Workshop needs Town Hall 3 + Barracks 2; Market has no requirement (buildable at Town Hall 1); Embassy needs Town Hall 2 + Market 1. Every workshop level needs both of its fields at L2+. Inner buildings (not Town Hall) are capped at Town Hall level x 2; fields only at L10.
- Population counts inner building levels only (2 pop each) plus 1 per unit; outer fields cost no pop. Houses can always be upgraded even at the pop cap. Start pop: 6 levels x 2 + 6 footmen = 18 / 40.
- Houses is one building whose level is the house count; the start "2 Houses" is Houses at level 2.
- Inner workshop output per level is the average of its two fields, capped at their sum (so L2 already matches the fields while both are equal; higher levels help when one field lags or is burned).
- Attack interval where the GDD gives none: melee 1.0 s, bows 1.5 s, catapult 4.0 s, siege engine 4.0 s (phase 3 values). Melee range 1.2 m, spears 2.0 m.
- Owner colours: player blue, Baron purple, Warlord red, Merchant gold. Town names: Ashford (player), Greywatch (Baron), Redmoor (Warlord), Goldhaven (Merchant). Forts: Westmarch, Eastmarch.

## 13. Prototype numbers added in phase 2
Data lives in `data/units.json` (`trained_at`, `military`, `research`).
- Training: one queue per Barracks / Archery Range / Siege Workshop, up to 5 batches, batch size 1–50. Batches run in order; units join the garrison one at a time. Cost is paid on queue; cancel refunds the untrained share. Train time = units.json time x (1 - 5% per building level above the requirement). Queued units reserve 1 pop each; units out marching still cost pop and grain upkeep.
- Blacksmith research: Weapons (+10% damage/tier), Armour (+2/tier), Tools (sets Axes, Picks and Ploughs to that tier). Tier N needs Blacksmith N. Cost 150 wood / 100 stone / 200 iron / 20 gold x 1.8^(N-1); time 60 s x 1.5^(N-1). One research at a time.
- Marching: army speed = slowest unit (m/s) x 0.32 map scale, so Ashford to Westmarch Fort (73 m of road) takes about 46 s and to Greywatch (144 m) about 90 s with footmen.
- Placeholder battle resolver (replaced in phase 3, see section 14): power = sum of count x hp x average damage (Blacksmith tiers included), defenders holding at a town x (1 + 10% per wall level), each side x random 0.9–1.1. Higher power wins; the loser is wiped out and the winner keeps sqrt(1 - loser/winner) of each unit type. A capture against Wall L3+ without a Siege Engine always fails.
- Raid loot: up to 25% of the treasury gold is taken first, then wood/stone/iron/grain in proportion to what is lootable (stock minus the 15% Hideout share when a Hideout is built), all within total carry. Burn toggle burns the 2 highest-level unburned fields.
- Capture: attacker wins with >= 10 survivors; survivors become the garrison, every building and field drops 1 level (not below its minimum), stock is halved, build/training/research queues are cleared. Fewer than 10 survivors walk home.
- Forts: 8 footmen, 6 spearmen, 6 bowmen, Wall L2. Each fort held gives every town of that owner +10% production.
- Repair of a burned field: 50% of its last upgrade cost, instant.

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
- Capture ring (ATTACK only): once the gate is open and no defender is left inside the walls (wall archers don't count), or attackers stand in the 8 m ring on the Town Hall (`capture_radius`), a 60 s banner ring starts (`capture_time`). It only runs while attackers are in the ring and pauses while any defender is in it. When it completes the town flips (section 13: survivors of the strongest attacking army become the garrison if >= 10, every building -1, stock halved); otherwise the army walks home. The broken gate is repaired when the siege ends.
- Far sim: an engagement more than 140 m from the camera focus (`far_view_distance`) runs the same rules on a 0.2 s (5 Hz) tick (`far_tick`) and draws no projectiles. GUT checks near vs far win rates over 200 seeds stay within 10%.
- Rendering: one MultiMesh per unit type per team per battle (ModelLibrary `unit_<id>` meshes when present), pooled projectile MultiMeshes per kind on a ballistic arc; beyond 230 m only the marker, strength bar and army tokens are drawn.
- Stress test: main menu "Stress test" (small debug button), `?stress=1` on the web build (auto-starts from the main menu once per session) or `-- --stress` opens a 300-soldier wall assault and logs FPS once a second (`[stress] ...`).

## 15. Prototype numbers added in phase 4
Data lives in `data/ai.json` (AI, diplomacy, trade) and `data/units.json` (`military`).
- Warnings: every RAID / CAPTURE sent at a town raises a warning (red banner, event log line, red pulsing marker under the army). Forts are not warned. A warning ends when the army arrives, is beaten or turns home.
- Intel: the Watchtower level used is the best of the defender, the town's owner and the viewer's allies. L0 ETA x a fixed random skew in [0.5, 1.5] per attack. Size bands by unit count, attacker / garrison: < 0.75 Smaller, <= 1.33 Similar, <= 2.5 Larger, else Overwhelming. Composition classes: infantry (Barracks units), ranged (Archery Range), siege (Siege Workshop). L4 also spots any non-own army on a road edge touching a node within 1 step of an own town.
- Meet on road: the banner offers all or half of the threatened town's garrison and an intercept node from the attacker's remaining path (nearest to the town first). Uses `Game.intercept`. Hold at town is the default.
- AI loop every 15 s game time: defend (meet on road if own garrison power >= attacker estimate; estimate = exact units at intel L4, else attacker count x a footman), fix the lowest-stock resource field (grain first when grain net <= +1/min), one weighted build pick, one weighted train batch (only while grain net >= +3/min, batch 1–5), then attack. Power = sum count x hp x average damage; defence = garrison power x (1 + 10% per wall level). Strike force = army_share of the garrison (Baron 0.5, Warlord 0.8, Merchant 0.6), at least 6 units, one army out at a time. Raid if ratio > max(1.2, personality attack ratio) or the target has no garrison; capture if ratio > 1.8 (and > the personality ratio) and it has siege (forts are only captured). Personality attack ratios: Baron 2.5, Warlord 1.2, Merchant 1.5. Warlord targets the lowest defence and burns fields; the Merchant goes after forts. No AI target is the player before 300 s.
- Difficulty multiplies AI production: Easy 0.8, Normal 1.0, Hard 1.25 (`Town.production_mult`).
- AI diplomacy: relations between AIs drift by sign(sum of their ally biases) each loop (Baron +10, Warlord -20, Merchant +25); two positive-bias AIs ally at >= +30. AI rivals post fair-ish board offers from surplus for their deficit (chance `ai_offer_chance` per loop) and buy one lot from a player offer when they want it (`ai_buy_chance`). The old pop-up 150-for-120 AI offer is retired; the trade board replaces it.
- Market: 2 merchants per level x 500 carry caps a direct offer. Prototype: trades are delivered instantly (no walking carts yet). AI accepts a direct offer when relations >= 0, it keeps 50 spare of what it gives, the offer is fair (give value >= 0.8 x want value at Exchange base prices), and it needs what it gets (its deficit or it has less of it). A fair trade gives +5 relation. Fixed swap 2:1, 3:2 at Market L5. The trade board (section 7) is the primary path; its offers need no Market and use escrow.
- Exchange: mid = base x 20 / (stock / 1000), reference stock 20000 (so mid = base at reference), clamped 0.4–2.5x base; buy = mid x 1.025, sell = mid x 0.975 (5% spread, no instant fee; no merchant walk). Stock drifts 5% per minute toward the reference. Buying never clamps goods away: it fills the room left and charges only for that amount.
- Alliances: 100 gold per proposal (paid even if declined), accepted at relation >= +30, slots 0/1/2/2 by Embassy level. Gifts +1 per 50 resources. Sending a raid or capture at an AI costs -50 with it; at an ally, the alliance breaks and every relation drops by 60. Breaking an alliance by hand costs -20 with that AI. Allied REINFORCE armies join the ally's garrison.
- Win: hold 3 towns. Lose: hold none. The map pauses on the end screen.
- Catapult friendly fire: missed stones deviate half as far (0.5x miss offset), and friendly soldiers inside the splash are hit only 25% of the time.
- Catapult splash vs units (Phase C-b balance pass, for Game Designer review). Before: every soldier within 3 m took the full 60 damage, so one stone into the packed gate defence after a breach hit 8-12 men at once. After: radius 2 m (`splash_radius`), damage falls off linearly from 100% at the impact to 40% at the rim (`splash_falloff_edge` 0.4), and only the nearest 4 soldiers are hit (`splash_max_victims` 4). Structure damage (150 to walls/gates) is unchanged.

## 16. Prototype numbers added in redesign Phase B1 (real-time map combat)
- Road encounters: hostile (not allied) armies within 25 m on the same road edge or node stop, 2 s deploy, then fight in place with the TABS-lite rules (`Engagement` wraps a ROAD `BattleSim`). Battle line: melee front, spears 1.6 m behind, ranged 8 m behind, siege 12 m behind. Engagement ring 40 m: armies entering it join (allies on their ally's side; idle and wall armies in a town square don't). Winner re-forms for 3 s, then resumes its order. Long game steps are sliced into 0.5 s so armies can't walk through each other.
- Morale: an army auto-retreats at 25% strength or less unless "Fight to the last" is on. Its soldiers turn for 0.6 s (no attacks) and stay hittable for 3 s (free hits), running at +20% speed; then the army leaves the battle with order RETREAT (+20% march speed). Fleeing or beaten armies drop their loot; the strongest victor recovers it (banked at once when fighting at home, otherwise carried).
- Outskirts: the ring reaches 45 m from the town centre (walls at 19 m, field plots at 30 m; scaled to the prototype map). A RAID army leaves the road on entering it, walks to the 3 richest fields in turn and stands 8 s on each. One field yields its share of its resource (field level / levels of same-resource fields x stock x (1 - Hideout 15%)) plus a third of 25% of the gold, within carry. Burn toggle: the field burns (output 0, repair as before). Raiders walk back to the road and RETURN after 3 fields or a full carry.
- Defend Outskirts: deployed armies engage any hostile army in the ring, standing 4 m outside the wall towards the threat (no wall bonus). No looting while one lives.
- Wall archers: garrison ranged units (up to the wall's 31 slots) shoot raiders within 20 m outside the wall: damage/s = count x (mean hit - target armour, min 1) x accuracy / interval x 0.35.
- Time controls: Pause (P), 1x / 2x / 3x (1 / 2 / 3). Orders are allowed while paused. Diplomacy moved to G. Space jumps to the latest battle.
- Incoming-attack banner: [Defend Outskirts] [Defend Walls] [Meet on road] send the threatened town's garrison (formed into a new army) or the nearest free home army. Meet on road halts at the first node on the attacker's path the defender reaches 2 s before it, else at the town.

## 17. Phase C-b numbers (menus, settings, polish)
- New Game: difficulty Easy / Normal / Hard (AI production x0.8 / x1.0 / x1.25), AI rivals 1-3 (Baron, then Warlord, then Merchant are active; the rest stay dormant: they grow and hold their walls but never form armies), seed (blank = random; Restart replays the same seed, difficulty and rival count).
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

All other building bases (Hideout, Wall, Barracks, Archery Range, Siege Workshop, Blacksmith, Watchtower, Embassy, the four workshops) are unchanged. The Market requirement changed from **Town Hall 2 -> none**, so it can be built at Town Hall 1 for 60/45/30/40.

### 18.3 Market swaps and the Exchange
| Value | Before | After |
| --- | --- | --- |
| Market swap | 3:1 | **2:1** |
| Market L5 swap | 2:1 | **3:2 (1.5:1)** |
| Exchange spread | 0.10 | **0.05** |
| Exchange instant fee | 0.10 | **0.00** |
| Exchange buy | mid x 1.05 x 1.10 | **mid x 1.025** |
| Exchange sell | mid x 0.95 x 0.90 | **mid x 0.975** |

`Exchange.buy`, `Trade.swap`, `Trade.execute` and `Game.gift` now check the receiver's storage room before charging. They never clamp goods away: buy/gift send only what fits, swap/execute reject the whole deal when the received side would overflow.

### 18.4 Trade board policy
| Trader level | Lot size (both sides) | Steps unlocked | Max give side per offer |
| --- | --- | --- | --- |
| L1 (Town Hall, no Market) | 2 | 5 | 50 |
| L2 (Market 2) | 3 | 5, 50 | 200 |
| L3 (Market 3) | 4 | 5, 50, 500 | 500 |
| L4 (Market 4) | 5 | 5, 50, 500 | 1000 |
| L5 (Market 5) | 6 | 5, 50, 500 | 2000 |

- Trader level = `max(1, Market level)`. Place Trade is available from Town Hall 1; no Market is needed for the board. A Market raises the trader level and the direct-offer merchant capacity.
- Ratios (give:want): 1:1, 2:1, 1:2, 3:1, 1:3, 3:2, 2:3. The lot size multiplies both sides, so the ratio stays exact and every lot is a whole number. Example: L1 trader, 12 wood for 12 gold, lot size 2 -> **six clicks of 2 wood for 2 gold**.
- Amounts are rounded down to whole lots when placed (no remainder lot). Changing the ratio keeps the "I'll give" amount and recomputes "Give me"; editing either amount recomputes the other.
- The give side is **escrowed** when the offer is posted. Cancelling refunds the unsold lots. A click on a rival's tile buys exactly one lot; a click on your own tile withdraws the offer.
- Storage cap: if one whole lot would overflow the buyer's Warehouse/Granary (or the seller's store for the payment), the lot is rejected and nothing is charged.
- AI rivals post fair-ish surplus-for-deficit offers on their 15 s loop (Exchange-value ratio closest to 1:1, sized by trader level and spare stock) and buy lots from player offers. Both sides share the right-edge strip and the same `Game.trade_offers` list.

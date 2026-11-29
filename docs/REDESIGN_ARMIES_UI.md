# Lumbria Redesign: Armies on the Map + UI Overhaul (from Game Designer, 29 Nov 11:11)


## Part 1: Armies, orders and real-time map combat
### 1.1 Army model
- Separate battle scene REMOVED. Every soldier is a real unit on the world map.
- Trained units join the army chosen in the Train panel ("Spawn to"), or the town's only / default army; Garrison keeps them in the square. A recruit for a marching / raiding / besieging army walks the roads as an unnamed reinforcement and merges on arrival.
- ARMY = named group (banner, units, position, order, strength). Default names "1st Army", "2nd Army"...
- New Army: per-unit-type sliders, then Confirm. Forms up in the square. Split: pick units into a new army. Merge: drop an army onto a co-located army.
- Army cap: 2, +1 per Barracks level from 3 upward (max 4). Idle garrison auto-defends the walls if attacked.
### 1.2 Orders (state machine, the AI uses the same orders)
- ATTACK X (capture): march, siege the walls, breach, hold the Town Hall 60s.
- RAID X: march to the outskirts, loot and burn every raided field, return home with the loot automatically.
- DEFEND OUTSKIRTS: deploy at the field ring of a home, allied or owned town; engage enemies in the outskirts zone.
- DEFEND WALLS: ranged units on wall-top slots, melee stacked behind the gate.
- Utility: RETURN, HALT (hold on the road, blocks it), RETREAT.
- March along roads at the slowest unit's speed. Recall locked after 75%. Warning, intel and ETA unchanged.
### 1.3 Marching and road encounters
- Column two abreast, 1.5m spacing, banner bearer leading.
- Hostile armies within 25m on the same road edge or node both STOP; 2s DEPLOY into a battle line (melee front, ranged 8m behind, siege at the back).
- Engagement zone 40m radius, shown as a ground ring. Armies entering the ring join; allies join their ally's side.
- A hostile army can't be passed on a road, so a HALTed army is a roadblock. Intercept: select the army, click a road point or node ("Hold here").
- The winner resumes its order after a 3s re-form. Raiders carrying loot can be intercepted, and the victor recovers the loot.
- Combat: existing TABS-lite (real projectiles that can miss and hit others, damage roll minus armour, nearest target, spears strike first, catapult splash).
### 1.4 Morale and retreat
- Auto RETREAT home at 25% strength or less, with a "Fight to the last" toggle per army. Retreating units run at +20% speed and take free hits for the first 3s.
### 1.5 Outskirts defence
- Outskirts ring about 45m wide just outside the walls, holding the 8 field plots. Faint dashed border in the owner's tint.
- Defend Outskirts: deploy on the threatened road where it enters the ring; engage raiders anywhere in the ring. No looting while living defenders are in the ring. No wall bonus.
- Raiding a field: stand on it 8s (progress ring above it), then take that field's share of stock up to carry; the Hideout share is protected. Every raided field burns (v2: no toggle): output 0 until repaired.
- Raiders RETURN after their target list (default 3 richest fields); a full carry no longer ends a raid before its tiles burn.
- Wall archers can shoot the inner 0–20m of the outskirts.
### 1.6 Wall defence and siege
- Walls are real geometry with a gate. Each segment has N archer slots: +25% range, 50% less ranged damage taken; melee can't climb. Melee defenders form up 6m inside the gate.
- Gate HP is 40% of wall HP. Wall L3+ needs a Siege Engine (ram). Catapults damage segments and splash archers on them.
- At 0 HP a BREACH opens (gap mesh, broken gate, dust VFX); melee from both sides paths through the gap and fights there.
- Capture: no defenders left inside, or the attackers hold the square, starts a 60s banner ring on the Town Hall, which pauses while any defender is in the ring. Ownership flip, level loss and halved stock as in the GDD.
### 1.7 Sim and performance (web)
- 300 active units at 60fps on desktop Chrome, at least 30fps on mid-range hardware. MultiMeshInstance3D per unit type per team (or pooled scenes once .glb models arrive). Pooled projectiles on a ballistic arc.
- LOD: far armies drawn as a banner token with a count and a strength bar; close up, every soldier.
- FAR SIM: off-screen or far fights use the same rules on a 5Hz tick with no projectile visuals. Test: near vs far outcome distributions over 200 seeds within 10%.
- Deterministic seeded RNG, covered by GUT tests.
### 1.8 Camera and feedback
- 3/4 isometric camera, smooth zoom across two levels. STRATEGIC: whole map, army tokens, dotted route with an ETA chip. TACTICAL: individual soldiers.
- Pan with WASD, edge-scroll or middle-drag. Wheel zoom. Q/E rotate 45° (optional). F or double-click focuses the selection. Space jumps to the latest battle.
- Time controls: Pause, 1x, 2x, 3x (P and 1/2/3). Orders allowed while paused.
- Battle marker (pulsing crossed swords) on the map and minimap. Tug-of-war strength bar over each engagement. Hit flash white; dead units tip over and fade. Arrow trails, catapult smoke, field fire, breach dust. Order icon on each banner (sword, torch, shield, tower).
- Sound hooks: march drums, clash, alarm horn (placeholders fine).
### 1.9 Incoming attack flow (1 click)
- Red banner toast at top centre: "Warlord's army → Ashford", what intel reveals, live ETA countdown. Buttons: [Defend Outskirts] [Defend Walls] [Meet on road]. Each sends the garrison or nearest home army with that order; Meet on road auto-picks the best intercept node.

## Part 2: UI overhaul
### 2.1 Principles
- The map is always the stage: no full-screen menus or scene changes during play. One contextual panel open at a time, at most one level of tabs.
- Core actions take 2 clicks or fewer; every common action has a hotkey shown in its tooltip.
- Sleek, consistent styling: dark slate glass panels (#151A22 at 88% opacity), gold accent (#E2B54A), 10px corners
- 8px spacing grid, soft shadows.
- Fonts: Cinzel for headings, Inter for body text (both OFL, bundled). Flat SVG icons.
- Team colours: player blue, Warlord red, Merchant gold, Baron purple. Each banner also has a distinct shape, so teams stay readable for colourblind players.
- Everything lives in a single Theme resource, with no per-node overrides. Stretch mode canvas_items; must work from 1280x720 to 4K, with a UI scale setting.
### 2.2 Layout
- TOP BAR (slim, full width): wood, stone, iron and grain, each as icon, amount/cap and +rate/min (number turns red when the rate is negative, amber above 90% of cap). Then gold, population, day and clock, the time controls and a menu button.
- LEFT RAIL (army roster): Garrison card at the top, then one card per army (banner, name, unit count, order icon, strength bar, ETA or "In battle" pill). Click selects, double-click focuses the camera. [+ New Army] at the bottom. Ctrl+Shift+1-4 assigns an army to a slot, Shift+1-4 selects it; plain 1-3 stay as time speeds.
- RIGHT PANEL (contextual, collapsible). Own town: tabs Overview | Build | Train | Research | Trade | Diplomacy. Enemy or neutral town: intel, relations, [Raid] [Attack] [Propose alliance] [Trade]. Selected army: composition, order and toggles (fight to the last).
- BOTTOM CENTRE command bar (only while an army is selected): Attack A, Raid R, Defend Outskirts O, Defend Walls W, Halt H, Return B, Retreat X.
- BOTTOM LEFT minimap: roads, towns and forts tinted by owner, army dots, pulsing battle markers and the camera frustum. Click to jump the camera there.
- TOP RIGHT event feed: auto-fading toasts (build done, trade accepted, raid result with loot). Bell icon opens the full log.
- TOP CENTRE incoming-attack banner: red, with intel, an ETA countdown and [Defend Outskirts] [Defend Walls] [Meet on road].
### 2.3 Order flows (2 clicks)
- Attack or Raid: select the army, right-click an enemy town for a radial [Attack] [Raid]. That shows a path preview with the ETA and an outcome band (Favourable / Even / Risky, from intel); confirm to send. Shift-click skips the preview. Alternative: press A or R, then left-click the target.
- Defend: select the army, press O or W. Target is the home town, or the town it's in or nearest to.
- Intercept: select the army, right-click a road point to Halt there.
- Build or upgrade: click a building in 3D (hover shows name and level), then [Upgrade]. Cost shows green if affordable, red if not, with a tooltip like "short 40 iron". Empty plots show [+], which opens a build grid.
- Train: in the Train tab, click a unit card to queue 1; Shift-click queues 5, Ctrl-click queues the max. The queue sits at the bottom of the panel with cancel buttons.
- Trade tab, four sections: Trade board (Place Trade, right-edge offer strip), Quick swap (2:1), Post offer (two dropdowns plus amounts), Exchange (live prices, buy and sell, spread shown).
### 2.4 Town view
- Clicking your own town zooms in smoothly. Floating level badges on buildings, a hammer badge while upgrading. Hovering a field shows a yield chip. Esc zooms back out.
### 2.5 Hotkeys (all shown in tooltips)
- Pan WASD / edge-scroll / middle-drag. Zoom with the wheel. Q/E rotate (optional). F focuses the selection. Space jumps to the latest battle.
- P pauses, 1/2/3 set speed; orders allowed while paused. Esc backs out, then opens the pause menu.
- Army orders A R O W H B X. Army slots Shift+1-4. T opens the town panel, M toggles the big map.
### 2.6 Menus
- Start screen: Play (difficulty, seed), How to Play (one-page illustrated cheat sheet), Settings (volume, UI scale, edge-scroll on/off, keybind list), Credits.
- Pause menu: the same, plus Restart and Quit to title.
- Win and lose screens with stats: towns held, battles won, resources looted, time.
### 2.7 Model drop-in (art pass on the user's PC)
- ModelLibrary autoload backed by data/models.json. Maps ids to res://assets/models/*.glb, with the current primitive as fallback. Example ids: unit_footman, bld_barracks_l1, wall_segment, wall_gate, wall_gate_broken, wall_breach, field_wheat.
- Model conventions: 1 unit = 1 m, humans about 1.8 m. Units have their origin at the feet and face -Z, with optional animations idle, walk, attack, die. Buildings have their origin at the footprint centre.
- A missing model falls back to the primitive.

## Part 3: Build phases
Run in order (all touch main.tscn). Claude Opus with extended thinking for every phase.
Every phase must have: GUT tests green, the web export runs, no console errors, a preview link.

### PHASE A: Armies and orders on the map (no new combat)
Scope: army entity, garrison, create/split/merge; army cap (2, +1 per Barracks level from L3, max 4); order state machine for all 7 orders, road marching in a 2-abreast column, recall lock at 75%, auto-return after a raid; path preview with ETA, strategic LOD banner tokens, order icons on banners; minimal roster rail and command bar (placeholder style fine) plus the right-click Attack/Raid radial; AI moved onto the same order API; ModelLibrary autoload with primitive fallback.
Acceptance: (1) the player forms 2 armies from the garrison, one raids and one defends the outskirts, and both march the roads with correct ETAs; (2) recall is refused past 75%; (3) the AI sends armies through the same orders; (4) GUT covers order transitions, the cap, split/merge and the ETA maths; (5) pointing a model id at a dummy .glb works with no code changes.

### PHASE B1: Real-time map combat on roads and outskirts
Scope: road encounters (hostiles within 25 m stop, 2 s deploy into a battle line, 40 m engagement ring, armies entering the ring join); HALT as a roadblock; outskirts zone (8 s field loot, every tile burns, return after the target list, archers cover the whole ring); morale (auto-retreat at 25% or less with a toggle, retreating units +20% speed, free hits for the first 3 s); intercepting raiders recovers loot; battle markers, tug-of-war bar, hit flash, death tip-over; Space jumps to the latest battle; time controls; incoming-attack banner with 3 one-click responses.

### PHASE B2: Walls, siege, capture, performance
Scope: wall-top archer slots (+25% range, -50% ranged damage taken); melee defenders behind the gate; gate HP 40% of the wall, L3+ walls need a siege engine; catapults splash archers on walls; breach (broken mesh swap, units fight through the gap); 60 s Town Hall capture ring that pauses while defenders are inside; far sim at 5 Hz, MultiMesh renderer, projectile pool; DELETE the old battle scene and its code.
Acceptance (B overall): (1) two armies meeting on a road fight in place in real time on the world map; (2) a raid on undefended outskirts loots, burns and carries the loot home; (3) Defend Walls puts archers in wall slots with their bonuses, a siege engine breaches an L3 wall, and the capture completes after 60 s; (4) near and far sim outcomes within 10% over 200 seeds; (5) 300 units at 30 fps or better in the web build, with FPS logged on a test page; (6) seeded deterministic combat tests; (7) no battle-scene code remains.

### PHASE C: Full UI overhaul
Scope: all of Part 2 (Theme resource, fonts, icons, banner shapes; top bar, roster rail, contextual right panel with tabs, command bar, minimap, event feed and log, incoming-attack banner; order flows exactly as in 2.3 with the outcome band and shift-to-skip; town-view zoom, building badges, [+] plot build grid, costs coloured by affordability; start, pause, settings and How to Play screens; win and lose stats; UI scale).
Acceptance: (1) attack, raid, defend, intercept, upgrade and train each take 2 clicks or fewer (plus a confirm where 2.3 says so), with a checklist in the PR; (2) every button's tooltip shows its hotkey; (3) nothing overlaps at 1280x720, checked at 4K too; (4) no legacy UI nodes remain; (5) the PR includes screenshots of the town, the strategic map and a battle.

Open question for the user (non-blocking): keep pause and speed-up? They're fine for single-player, but would go if multiplayer comes later. Default: keep them.

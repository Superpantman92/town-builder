# Town Builder — Game Design

**Status:** draft, awaiting Super PantMan's review  
**Vision date:** 23 November 2026  
**Companion:** [Technical design](TECH_DESIGN.md)

This document replaces the earlier "Valheim meets Age of Empires" third-person walk-and-chop vision. The game is now a Travian-style strategy game with Civilization-style economic balance, played first as a single-player campaign against AI nations, with multiplayer designed in from the start but not built in Milestone 1.

How to read this file:

- Rules Super PantMan already specified are written as decisions.
- Anything I have filled in so we can build — numbers, formulas, UX details, names of systems — is marked **proposed**. Those are starting points, not locked design.
- Resource gathering (iron, wood, stone, and so on) is **not** designed yet. That section is marked **TBD — awaiting design from Super PantMan**. No collection mechanic is invented here.

---

## 1. Pitch

You are the leader of a small nation on a low-poly island. You build industry, science and agriculture, raise an army, and send parties out along roads to raid, reinforce, or eventually capture your neighbours. Gold pays for every building and every soldier. Armies cost gold to train and then drain gold per minute (GPM) just to exist, so a big army that sits at home will eat the economy that built it.

The tension is Travian's: you dispatch a party, you watch the timer, and you wonder whether to recall before the halfway point. The target gets a warning that depends on their military intelligence. Raids do not just steal gold — they wreck the outer half of a nation's industry, the half that sits outside the walls, and force that player to rebuild or rethink.

Later you can ally, borrow from a bank, fund rebel proxy groups, and time a land attack with a navy. For now the promise is simpler: a living economy, a map of nearby towns, and raids that matter.

The target feel is a readable, juicy 3D low-poly world with roughly Overwatch-level polish: bold colours, clear silhouettes, and feedback you can read at a glance.

---

## 2. Pillars

1. **A living economy.** Gold and GPM are the heartbeat. Inner industry is safe behind walls; outer industry is richer in risk. Unit upkeep makes idle armies expensive. A bank, later, lets you borrow and can go wrong.
2. **Dispatch-and-wait tension.** You compose a party, send it down a route, and live with a travel timer. Recall is allowed only before the halfway point. Intelligence decides how much the defender knows, and when.
3. **Raids that force a decision.** Raiders loot gold until their carry capacity is full, then come home. They destroy the outer industry they hit. The defender has to rebuild, pull buildings inside the walls, or hit back.
4. **Neighbours, not just maps.** Raiding upsets people. Alliances, aid calls, and proxy rebel groups (Milestone 2) turn the map into a political space.
5. **Readable and juicy.** Low-poly 3D, clear walls versus countryside, clear party markers on routes, crisp intel warnings, and time controls that never hide a decision.

---

## 3. Core loop

At 1x speed, a session should feel like this:

1. Spend gold on inner and outer industry (farms, workshops, a library) and watch GPM rise.
2. Train soldiers, archers and horsemen. Their upkeep starts draining GPM the moment they exist.
3. Dispatch a party to raid a neighbour — for example, 5 soldiers, 3 archers and 3 horsemen to Badenburgh, arriving in 4 minutes 30 seconds.
4. Speed time up (x2, x4, x8, or Fastplay) while you build and watch the route.
5. Optionally recall before the party is 50% of the way there. After that, they are committed.
6. The target gets an intel warning (with no upgrades: only after the halfway point, source unknown, very wide strength estimate).
7. If the raid lands, surviving raiders loot outer-industry gold up to their carry capacity, destroy the buildings they raided, and march home.
8. Spend the haul, repair the damage if you were raided, and decide whether to hit back or sit behind the walls.

That loop is Milestone 1. Milestone 2 wraps the same loop in banks, alliances, navies, proxy groups, intel upgrades, and capturing towns and cities.

---

## 4. Economy

### 4.1 Gold and GPM

Gold is the currency used to build anything. Buildings also generate **gold per minute** (GPM). The nation's net GPM is:

**proposed:** `net_gpm = industry_gpm + other_income - army_upkeep - other_upkeep`

Gold in the treasury ticks up (or down) from net GPM. If net GPM is negative and the treasury hits zero, **proposed:** training and new construction pause, existing buildings keep standing, and unpaid upkeep starts applying a readiness penalty to the army (for example slower training and a small combat penalty) rather than instantly deleting units. Exact bankruptcy behaviour is an open question.

### 4.2 The inner / outer split

This is the most important economic rule in the game.

- 50% of industry, science and agriculture is built **inside the city walls**, the most fortified part of the nation.
- The other 50% sits **outside the walls**. Raiding parties can hit it if it is undefended.
- Raids loot and destroy outer industry only. Inner industry is not raidable by a standard raiding party.

**Proposed** for Milestone 1: the starting capital already has a wall. Plots are split evenly into inner and outer slots (for example 4 inner and 4 outer). A building may only be placed on a matching plot. You cannot place a sixth outer farm by "overflowing" the inner half — the 50/50 split is a hard cap, not a suggestion.

### 4.3 Milestone 1 buildings

Three industry types, all generating GPM. Numbers below are **proposed placeholders** for playtesting.

| Building | Role | **Proposed** cost | **Proposed** GPM | **Proposed** build time at 1x |
| --- | --- | ---: | ---: | ---: |
| Farm | Agriculture | 100 gold | +4 GPM | 30 seconds |
| Workshop | Industry | 150 gold | +5 GPM | 40 seconds |
| Library | Science | 200 gold | +3 GPM | 45 seconds |

Science in Milestone 1 is just a building that pays GPM and telegraphs a later tech / intel tree. It does not unlock intel upgrades until Milestone 2.

**Proposed:** a destroyed outer building leaves an empty plot. Rebuilding pays the full cost and the full build time again.

### 4.4 Army upkeep

Units cost gold to train and then incur an army maintenance fee that drains GPM. It is wise to use them — a raid can bring gold back — but raids may upset neighbours.

**Proposed** placeholders:

| Unit | Train cost | Upkeep | **Proposed** train time at 1x |
| --- | ---: | ---: | ---: |
| Soldier | 50 gold | 1 GPM | 20 seconds |
| Archer | 60 gold | 1 GPM | 24 seconds |
| Horseman | 100 gold | 2 GPM | 30 seconds |

Upkeep is paid for every living unit, including parties on the road and units in training once they have been completed. **Proposed:** units still in the training queue do not pay upkeep and can be cancelled for a partial refund (50% of the train cost).

### 4.5 The bank (Milestone 2)

Building a bank unlocks borrowing. Super PantMan has specified the unlock, not the loan terms.

**Proposed** sketch only, to be replaced when designed: a credit limit based on recent GPM, interest that drains GPM or accrues to the balance, and a failure state if you cannot pay. Interest rates, collateral, default penalties, and whether a bank can be raided are open questions. Do not implement this in Milestone 1.

---

## 5. Military

### 5.1 Units

Milestone 1 has three unit types: soldiers, archers and horsemen. Combat stats below are **proposed placeholders**. Carry capacity is in gold. Speed is a multiplier on travel time along a route (higher is faster).

| Unit | **Proposed** attack | **Proposed** defence | **Proposed** carry | **Proposed** speed |
| --- | ---: | ---: | ---: | ---: |
| Soldier | 10 | 10 | 10 | 1.0 |
| Archer | 12 | 6 | 8 | 1.0 |
| Horseman | 14 | 8 | 20 | 1.5 |

Type advantages (archers vs soldiers, and so on) are **not** in Milestone 1. They can be layered onto the same formula later without changing the dispatch rules.

### 5.2 Parties and orders

You compose a party from units currently at a base and give it one order:

- **Raid** a particular enemy — targets outer industry.
- **Attack** an enemy capital (Milestone 2) — a capture / siege action, not a raid.
- **Defend** an allied town, castle or fortress (Milestone 2) — a reinforcement that answers an aid call.

Example from design: dispatch 5 soldiers, 3 archers and 3 horsemen to raid Badenburgh, arriving in 4 minutes 30 seconds at 1x.

**Proposed:** units left at home are the garrison and will automatically fight incoming raids on the capital's outer industry. A party already on the road is not part of that garrison unless it is recalled in time, or (Milestone 2) redirected to answer an ally's aid call under the rules in §5.4.

### 5.3 Travel

Parties march along routes on the map. Travel time is real time at 1x, and scales with the time-speed setting.

**Proposed:** a party's travel speed is limited by its slowest unit, so a party of horsemen arrives faster than a mixed party that includes soldiers. Route length is data on the map. Badenburgh at 4 minutes 30 seconds for a mixed infantry party is the calibration target for the first map.

### 5.4 Recall

- If a party has travelled **less than 50%** of its journey, it can be recalled.
- If it has travelled **50% or more**, it cannot be recalled.
- A recalled army cannot be commanded to attack again until it has reached the base it was sent from, **unless** it is responding to an aid call from an ally (Milestone 2).

**Proposed:** the 50% check uses the party's current progress along the planned route, in distance, not in time. A recall sends the party back along the route it has already travelled; the return leg is a new journey and is itself subject to these rules only if someone later tries to re-order it (they cannot, until it arrives, except for an aid call). Incoming defending parties use the same halfway rule if the player tries to pull them back.

**Proposed UX:** when a friendly party approaches 50% of an outbound attack or raid, show a clear "last chance to recall" warning. Time speed-up does not skip that warning, but it can make the window feel short — see Fastplay in §5.5.

### 5.5 Time speed-up

The player can run the simulation at **x2, x4, x8**, and **Fastplay**, as well as 1x and pause.

Fastplay was not defined in more detail. **Proposed:** Fastplay runs at x16 and **auto-pauses** on notable events: an intel warning, a recall window about to close, a party arriving, a battle starting, a building finishing, or a building being destroyed. That lets single-player skip Travian-style waiting without accidentally blowing a decision. If that is not the intended meaning, swap it for a plain higher speed.

### 5.6 Combat resolution

Super PantMan has not specified a combat formula. The following is **proposed**, simple, deterministic, and fully tunable. Every constant is a placeholder.

Let `A` be the attackers' **power**: the sum of `unit.attack * count` for the attacking party.  
Let `D` be the defenders' **power**: the sum of `unit.defence * count` for the garrison (and any defending parties that have already arrived). A raid on outer industry gets **no wall bonus**. A later capital attack may add a wall bonus; that is Milestone 2.

- If `D == 0` (undefended), the attackers take no losses.
- Otherwise both sides take losses:

```
attacker_loss_frac = clamp(D / (A + D) * K_ATT, 0, 1)
defender_loss_frac = clamp(A / (A + D) * K_DEF, 0, 1)
```

**Proposed placeholders:** `K_ATT = 1.0`, `K_DEF = 1.2` (slightly favourable to a committed attacker, so a fair fight still hurts). Losses are applied as whole units, proportional to each type's share of that side's power. Remainders go to the largest stack. The random number generator is not used.

A raid **succeeds** if at least one attacker survives and the attackers still have equal or greater remaining power than the defenders. On success, the survivors loot and destroy as in §7, then march home. On failure, no gold is taken, no building is destroyed, and any surviving attackers retreat home.

This formula should live in data and tests, not in scene code, so the numbers can be tuned without rewriting the game.

---

## 6. Intelligence

When you dispatch a party at a player, the enemy gets a warning. How early, and how accurate, depends on their military intelligence.

With **no military intelligence upgrades** (the Milestone 1 state):

- The defender only learns of the attack after it has progressed more than 50% of the way to its location.
- The source is shown as **unknown**.
- The strength estimate is very wide: the defender is first told the force is **10–90% stronger or weaker than their own military**.
- The estimate gets more accurate as the force gets closer.

Upgrades (Milestone 2) improve warning time, source information, and estimate accuracy.

**Proposed** reading of the 10–90% rule, so it can be coded and tested:

- Let `R` be `incoming_power / defender_military_power`. "Your own military" is **proposed** to mean every living unit you own, including parties already in the field.
- The UI never lies: the true incoming power is always inside the displayed band.
- At the moment of first warning, the band is `R` plus or minus 0.90, expressed as a multiple of the defender's military, and floored at 0.10×. So if the incoming force actually matches your army (`R = 1.0`), the first warning reads as "between 90% weaker and 90% stronger than your military" (0.10× to 1.90×).
- As the party closes the remaining distance, the half-width shrinks toward zero (linearly, **proposed**), so the last seconds of travel are much more accurate than the first warning.
- Source stays "unknown" until an intel upgrade (Milestone 2) reveals the attacking nation, and later the composition.

**Proposed** Milestone 2 upgrade sketch (not for implementation now): earlier first warning (for example at 25%, then immediately on dispatch), named source, tighter opening band, and eventually unit composition.

---

## 7. Raids

Raiding parties raid the **outer 50%** of the target's industries.

- They collect gold until the surviving units are **full** (sum of carry capacity). Then they return home.
- They **destroy** the industry buildings they raided. The other player has to rebuild or rethink (for example, favouring inner plots next time).
- A raid can bring back money, but it may upset neighbours (see §8).

**Proposed** resolution, once combat in §5.6 has succeeded:

1. Outer buildings are visited in a stable order (for example highest GPM first, then a fixed plot index). This is deterministic.
2. Each raided building yields a gold haul and is then destroyed. **Proposed** haul per building: a raidable stock equal to `building.gpm * RAID_STOCK_MINUTES`, with `RAID_STOCK_MINUTES = 5` as a placeholder. Buildings do not need a separate "warehouse" until the resource system is designed.
3. Raiders stop when they are full, or when no raidable outer buildings remain. They then start the return march, even if they are not full.
4. Buildings they never reached are left standing.
5. Loot travels with the party. If that party is later destroyed on the way home (out of scope for Milestone 1), the loot is lost. **Proposed** for Milestone 1: return marches are not interceptable.

Capital attacks and capturing towns are not raids. They are Milestone 2.

---

## 8. Diplomacy and alliances (mostly Milestone 2)

Specified now, so the Milestone 1 AI can at least telegraph it:

- You can ally with people.
- You can dispatch military parties to defend allied towns, castles or fortress walls.
- Recalled armies cannot attack again until they reach their origin base, **unless** they are responding to an ally's aid call.
- Raiding may upset your neighbours.

**Proposed** Milestone 1 stub: each pair of nations has a relations score from -100 to 100, starting at 0 (neutral). A successful raid on someone **proposed** −25 with that nation and −5 with any neighbour that likes them. The one active AI rival uses this score when deciding whether to raid you back. Formal alliances, aid calls, and shared defence are Milestone 2 and should not be faked in Milestone 1.

---

## 9. Proxy groups (Milestone 2)

Proxy groups are rebel groups: smaller settlements that slowly create units and, after a time, send them to raid nearby settlements. They are like Civilization's barbarians in the early game, and a tool you can fund in the late game.

Rules already specified:

- They pop up randomly near your settlement and can be destroyed for a **big gold reward**.
- Late game, you can fund proxy groups near other players.
- You do **not** control what units a proxy group produces, or who it will ultimately attack.
- A proxy group can dislike one or more nations, but only neighbouring ones.

**Proposed** (Milestone 2 only): a visible camp on the map with a short growth timer, a small unit mix rolled from a table, and a dislike list limited to nations that share a route with the camp. Funding a camp near a rival spends gold and biases (but does not guarantee) that camp's dislike list toward that rival. Do not implement this in Milestone 1.

---

## 10. Navy (Milestone 2)

If you have a navy, you can sync a boat attack and a land attack when you are sending two parties to one location.

**Proposed:** the player can mark two parties (one land, one sea) as a synced attack. The faster party **waits** just short of the destination so both arrive together. A party waiting on a synced order can still be recalled if it has not yet crossed 50% of its own journey; once either party is past 50%, the synced pair is committed. Whether a waiting party can be fought in the water or on the road is an open question. Not in Milestone 1.

---

## 11. Map and nations

The world is a 3D low-poly map. The player's island sits at the centre, with routes radiating out to neighbouring nations — matching Super PantMan's sketch of the home island and the roads armies march along.

The existing project already has a placeholder island with pines and rocks (`scenes/main.tscn`). That scene should become the **capital view**: walls, inner plots, outer plots, and the industry you have built. A separate **world map** view shows the island, the routes, neighbouring towns, and parties in transit.

### Milestone 1 map

- The player's capital island.
- Two or three AI towns, joined to the player (and **proposed** to each other) by routes.
- At least one named neighbour, **Badenburgh**, used in the dispatch example, with a 1x travel time of 4 minutes 30 seconds for a mixed infantry party.
- One of those towns is the **active rival** (§12). The others may be quieter neighbours so the map does not feel empty.

Towns versus later **cities** are a progression step (Milestone 2). Milestone 1 only needs towns / capitals.

---

## 12. AI

Single-player against AI nations comes first. Multiplayer slots in later; the simulation must already be ready for that (see the [technical design](TECH_DESIGN.md)).

Milestone 1 needs **one AI rival** that:

- builds industry on inner and outer plots,
- trains soldiers, archers and horsemen,
- pays upkeep,
- and raids the player back.

**Proposed** rival behaviour, kept simple and testable:

- Prefer to fill inner plots first, then outer plots.
- Train a modest army once a GPM surplus exists after upkeep.
- Launch a raid at the player when it has a party it considers strong enough (**proposed:** attacking power at least ~0.8× the player's last known garrison) and when relations are sour or when it simply needs gold.
- Obey the same recall, intel, and loot rules as the player. The rival gets the same intel the player would get at the same upgrade level (none, in Milestone 1).
- Other AI towns, if present, build slowly and do not raid in Milestone 1.

The AI may only issue the same commands a player can issue. It must not write hidden simulation state.

---

## 13. Resources — TBD, awaiting design from Super PantMan

Super PantMan has mentioned resources such as **iron, wood, and stone**, but has not yet explained how they are collected. This section is a placeholder. **Do not invent a collection mechanic, and do not implement one, until that design exists.**

What is already decided and should not be contradicted later:

- Gold is required to build anything.
- Industry, science and agriculture are the main things you build, and they generate GPM.
- Outer industry can be raided and destroyed; inner industry sits behind walls.

Open questions for Super PantMan are collected in §16. Until they are answered, Milestone 1 treats gold as the only resource, and farms / workshops / libraries as GPM buildings.

---

## 14. UI, UX and art direction

**Art.** Stylised low-poly 3D, bold colours, readable silhouettes. The existing island (terrain, pines, rocks) is the visual starting point. Walls should be readable from the capital view and from the world map. Parties on a route should be identifiable at a glance (size, rough composition, destination). The bar is roughly Overwatch-level polish: not realistic, but crisp and juicy.

**Interface, proposed, for Milestone 1:**

- A capital view (the 3D island) for placing buildings on inner and outer plots.
- A world map for selecting a destination and watching parties move along routes.
- A HUD: treasury gold, net GPM (and a breakdown that shows upkeep), unit counts at home, and time-speed controls (pause, 1x, x2, x4, x8, Fastplay).
- A dispatch sheet: pick a target, pick an order (raid, in Milestone 1), assign 5 soldiers / 3 archers / 3 horsemen (or any mix), see the arrival time, confirm.
- Party cards on the map or in a list: progress, recall button (enabled only before 50%), loot on the way home.
- Intel toasts: "An unknown force is incoming. Estimated strength: 90% weaker to 90% stronger than your military. Arrival in…" plus a tightening band as they close.
- Clear feedback when outer buildings are destroyed and when loot arrives home.

Menus: Play, pause / time controls, and **proposed** a save / load entry. Milestone 1 does not need a finished main-menu art pass, but the demo should be playable without the Godot editor.

---

## 15. Milestones

### Milestone 1 — first playable single-player slice

The smallest game that already feels like the pitch:

1. Your capital, with walls and inner / outer industry plots for farm, workshop and library, all generating GPM.
2. A small map: the player island plus two or three AI towns, linked by routes.
3. Train soldiers, archers and horsemen with upkeep.
4. Dispatch a raid with a travel timer, recall before 50%, and speed time at x2 / x4 / x8 (and Fastplay).
5. Raids loot gold from outer industry, destroy what they hit, and return home.
6. Basic intel: warnings at 50%, unknown source, wide 10–90% strength estimate that tightens as the force closes.
7. One AI rival that builds, trains, and raids you back.

### Milestone 2

- Bank and borrowing.
- Alliances and aid calls (including the recall exception).
- Navy and synced boat / land attacks.
- Proxy groups (early-game nuisance, late-game funding).
- Capturing towns, and later cities.
- Military intelligence upgrade tree.

### Later

- Multiplayer, using the already-authoritative, deterministic simulation.
- The resource / collection layer, once Super PantMan designs it.
- A deeper science tree, more unit types, and whatever the bank and diplomacy need after playtests.

### What this document does not change

The current repository still contains the old Milestone 1 issues **#1–#8** (walk, chop wood, stockpile, place a house, HUD) and two in-flight pull requests, **#13** (island terrain) and **#15** (third-person player). Those issues and pull requests are **not** edited or closed by this design pass. They reflect the previous vision and will need re-scoping. That decision belongs to Super PantMan.

`README.md` and `AGENTS.md` still describe the old vision. They should be updated after this design is accepted; they are deliberately left alone here.

---

## 16. Open questions

### Resources (priority — TBD)

1. Which resources exist besides gold? Iron, wood and stone were mentioned; are there others (food, tools, knowledge)?
2. How is each resource collected? Buildings, map nodes, trade, taxes, or something else?
3. Does the player ever gather by hand in the 3D world, or do buildings / workers produce everything automatically?
4. Are resources spent alongside gold to construct buildings and units, or is gold the only spend, with resources feeding into gold or unlocking things?
5. Where are resources stored? Is a stockpile itself inner or outer, and can a raid steal wood / stone / iron as well as gold?
6. Do farms produce food as a resource, or only GPM, or both?
7. What happens to production when an outer building is destroyed mid-cycle?
8. Is there scarcity on the map (finite nodes) or only plot / building limits?

### Economy and buildings

9. What happens when net GPM is negative and the treasury is empty? (A placeholder is proposed in §4.1.)
10. Are starting walls free, and is 4 inner / 4 outer the right first cap?
11. Is there a build time, or do buildings complete instantly?
12. Bank terms: credit limit, interest, default, can a bank be raided?
13. Does science do anything in Milestone 1 besides paying GPM?

### Military and time

14. Is party speed limited by the slowest unit, or something else?
15. What does **Fastplay** mean? (A proposal is in §5.5.)
16. Should time speed-up pause, or at least warn, as a recall window closes?
17. Are return marches interceptable? Can two hostile parties meet on a route?
18. How is "your own military" counted for intel — everyone you own, or only the garrison at home?
19. The 10–90% estimate: is the proposed "true ratio ± 0.90, always honest, tightening over distance" the intended reading?
20. Is there a training queue, and can it be cancelled?

### Diplomacy, capture, navy, proxies

21. What does capturing a town actually give you — a second capital, a tributary, their remaining industry?
22. What is the difference between a town and a city?
23. How are alliances made and broken? Do allies share intel?
24. When two parties are synced at sea and on land, can the waiting party be attacked?
25. How big is the proxy-group gold reward, and how obviously is a funded camp attributable to you?

### Product and presentation

26. What is the win / loss condition for Milestone 1? **Proposed** for the slice: there does not have to be a formal victory yet; surviving, raiding, and being raided is enough. A later campaign can add "capture every rival capital."
27. Does the third-person walker in pull request #15 still belong, now that the game is a dispatch-and-manage strategy title? The capital can stay a 3D place you inspect without a walkable hero. Super PantMan decides; this work does not touch that pull request.
28. Starting gold, starting units, and the names of the other AI towns.

---

## 17. If you only read one page

Build industry half in and half out of the walls. Gold and GPM pay for an army that is expensive to keep. You send that army down a road to raid a neighbour, you may recall it before halfway, and they get a foggy warning. A successful raid steals gold and knocks down outer industry. One AI rival does the same back to you. That is the game. Everything else — banks, allies, boats, rebels, cities, and iron / wood / stone — waits its turn, and the resource layer waits for Super PantMan.

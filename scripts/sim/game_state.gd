extends Node
## Autoloaded as `Game`. Owns the towns, the road graph and the world clock,
## ticks the economy in real time and tells the scenes what changed.

signal resources_changed(town_id: String)
signal build_started(town_id: String, target: String)
signal build_finished(town_id: String, target: String, new_level: int)
signal unit_deserted(town_id: String, unit_id: String)
signal speed_changed(speed: float)
signal training_finished(town_id: String, unit_id: String, count: int)
signal research_finished(town_id: String, line: String, tier: int)
signal event_logged(text: String)
signal army_sent(army: Army)
signal army_recalled(army: Army)
signal army_arrived(army: Army)
signal army_removed(army_id: int)
signal battle_resolved(army: Army, site_id: String, result: BattleResult)
signal site_captured(site_id: String, new_owner: String)
## A battle involving the player is ready to be watched (phase 3). The world
## pauses until `finish_battle` applies the result. Keys: "sim", "army",
## "site_id", "title".
signal battle_started(battle: Dictionary)
## Two hostile armies met on a road and fought where they met.
signal road_battle_resolved(attacker: Army, defender: Army, result: BattleResult)

const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
const PLAYER_TOWN := "player"

var towns: Dictionary = {}
var town_order: Array[String] = []
## Neutral forts (Town objects with is_fort): node id -> Town.
var forts: Dictionary = {}
var armies: Array[Army] = []
var roads: RoadGraph
var _next_army_id: int = 1
## Seconds of game time since the match started.
var clock: float = 0.0
var speed: float = 1.0
var paused: bool = false
var rng := RandomNumberGenerator.new()
## Most recent event log lines, oldest first.
var events: Array[String] = []
## Set by the main scene: player battles open the Battle view instead of
## resolving instantly. Tests and AI-only battles stay instant.
var interactive_battles: bool = false
## The battle being watched, or {}.
var pending_battle: Dictionary = {}
## "id|id" of army pairs that already fought on the road (no rematches).
var _met: Dictionary = {}


func _ready() -> void:
	new_game()


func new_game(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	clock = 0.0
	events.clear()
	pending_battle = {}
	_met.clear()
	towns.clear()
	town_order.clear()
	roads = RoadGraph.from_dict(Defs.map)
	for t: Dictionary in Defs.map.get("towns", []):
		var town := Town.create_start(t["id"], t["name"], t["owner"], Color(t["color"]), bool(t.get("capital", true)))
		towns[town.id] = town
		town_order.append(town.id)
	forts.clear()
	armies.clear()
	_next_army_id = 1
	for f: Dictionary in Defs.map.get("forts", []):
		var node: Dictionary = roads.nodes[f["id"]]
		forts[f["id"]] = Town.create_fort(f["id"], node["name"], f["garrison"], int(f["wall"]))
	update_production_bonuses()


func town(id: String) -> Town:
	return towns.get(id)


## Town or fort at a road node, or null.
func site(id: String) -> Town:
	if towns.has(id):
		return towns[id]
	return forts.get(id)


func army(army_id: int) -> Army:
	for a: Army in armies:
		if a.id == army_id:
			return a
	return null


func player_town() -> Town:
	return town(PLAYER_TOWN)


func owner_name(owner: String) -> String:
	return String(Defs.map.get("owners", {}).get(owner, owner))


func set_speed(value: float) -> void:
	speed = value
	speed_changed.emit(speed)


func request_upgrade(town_id: String, target: String) -> bool:
	var t: Town = town(town_id)
	if t == null or not t.start_upgrade(target):
		return false
	build_started.emit(town_id, target)
	resources_changed.emit(town_id)
	return true


func request_repair(town_id: String, index: int) -> bool:
	var t: Town = town(town_id)
	if t == null or not t.repair_field(index):
		return false
	resources_changed.emit(town_id)
	return true


func request_training(town_id: String, unit_id: String, count: int) -> bool:
	var t: Town = town(town_id)
	if t == null or not Military.queue_training(t, unit_id, count):
		return false
	resources_changed.emit(town_id)
	return true


func cancel_training(town_id: String, building_id: String, index: int) -> bool:
	var t: Town = town(town_id)
	if t == null or not Military.cancel_training(t, building_id, index):
		return false
	resources_changed.emit(town_id)
	return true


func request_research(town_id: String, line: String) -> bool:
	var t: Town = town(town_id)
	if t == null or not Military.start_research(t, line):
		return false
	resources_changed.emit(town_id)
	return true


## "" when the army can be sent, otherwise a short reason for the UI.
func send_block_reason(from_town: String, target: String, p_units: Dictionary, mode: Army.Mode) -> String:
	var t: Town = town(from_town)
	var dest: Town = site(target)
	if t == null or dest == null:
		return "Unknown site"
	if from_town == target:
		return "Already there"
	var n: int = 0
	for u: String in p_units:
		var c: int = int(p_units[u])
		if c < 0 or c > int(t.units.get(u, 0)):
			return "Not enough units"
		n += c
	if n <= 0:
		return "Pick some units"
	if mode == Army.Mode.REINFORCE and dest.owner != t.owner:
		return "Can only reinforce your own sites"
	if (mode == Army.Mode.RAID or mode == Army.Mode.CAPTURE) and dest.owner == t.owner:
		return "That site is yours"
	if mode == Army.Mode.RETURN:
		return "Bad mode"
	if roads.shortest_path(from_town, target).is_empty():
		return "No road"
	return ""


## Takes units out of the garrison and marches them to `target`.
func send_army(from_town: String, target: String, p_units: Dictionary, mode: Army.Mode, burn_fields: bool = false) -> Army:
	if send_block_reason(from_town, target, p_units, mode) != "":
		return null
	var t: Town = town(from_town)
	var picked: Dictionary = {}
	for u: String in p_units:
		if int(p_units[u]) > 0:
			picked[u] = int(p_units[u])
	Town.add_units(t.units, picked, -1)
	Town.add_units(t.away, picked)
	var a := Army.create(_next_army_id, t.owner, from_town, target, mode, picked, roads)
	_next_army_id += 1
	a.burn_fields = burn_fields and mode == Army.Mode.RAID
	armies.append(a)
	army_sent.emit(a)
	resources_changed.emit(from_town)
	if t.owner == "player":
		log_event("%s sent: %d units to %s, ETA %s" % [a.mode_name(), a.size(), site(target).display_name, format_clock(a.eta())])
	return a


func recall_army(army_id: int) -> bool:
	var a: Army = army(army_id)
	if a == null or not a.recall():
		return false
	army_recalled.emit(a)
	if a.owner == "player":
		log_event("Army recalled, home in %s" % format_clock(a.eta()))
	return true


func update_production_bonuses() -> void:
	var per: float = float(Defs.mil("fort_production_bonus"))
	for id: String in town_order:
		var t: Town = towns[id]
		var held: int = 0
		for f: String in forts:
			if (forts[f] as Town).owner == t.owner:
				held += 1
		t.production_bonus = per * held


func _process(delta: float) -> void:
	if not paused:
		step(delta * speed)


## Advances the world by dt seconds of game time.
func step(dt: float) -> void:
	clock += dt
	for id: String in town_order:
		var t: Town = towns[id]
		for u: String in Economy.tick(t, dt, rng):
			unit_deserted.emit(id, u)
		for entry: Dictionary in t.advance_queue(dt):
			build_finished.emit(id, entry["target"], int(entry["to_level"]))
		for done: Dictionary in Military.advance_training(t, dt):
			training_finished.emit(id, done["unit"], int(done["count"]))
			if t.owner == "player":
				log_event("Training complete: %d %s" % [int(done["count"]), Defs.unit(done["unit"])["name"]])
		for r: Dictionary in Military.advance_research(t, dt):
			research_finished.emit(id, r["line"], int(r["to_tier"]))
			if t.owner == "player":
				log_event("Research complete: %s tier %d" % [Defs.research["names"][r["line"]], int(r["to_tier"])])
		resources_changed.emit(id)
	for a: Army in armies.duplicate():
		if a.advance(dt):
			_on_arrival(a)
	_check_meetings()


## Sends a defending army from `from_town` to wait at road node `node_id` so
## the incoming army `army_id` runs into it there (phase 4 "meet on road").
func intercept(army_id: int, from_town: String, node_id: String, p_units: Dictionary) -> Army:
	var t: Town = town(from_town)
	if t == null or not roads.nodes.has(node_id) or army(army_id) == null:
		return null
	var picked: Dictionary = {}
	for u: String in p_units:
		var c: int = int(p_units[u])
		if c < 0 or c > int(t.units.get(u, 0)):
			return null
		if c > 0:
			picked[u] = c
	if picked.is_empty() or roads.shortest_path(from_town, node_id).is_empty():
		return null
	Town.add_units(t.units, picked, -1)
	Town.add_units(t.away, picked)
	var a := Army.create(_next_army_id, t.owner, from_town, node_id, Army.Mode.INTERCEPT, picked, roads)
	_next_army_id += 1
	a.intercept_army = army_id
	armies.append(a)
	army_sent.emit(a)
	resources_changed.emit(from_town)
	if t.owner == "player":
		log_event("Intercept: %d units to %s" % [a.size(), roads.nodes[node_id].get("name", node_id)])
	return a


static func _pair_key(a: Army, b: Army) -> String:
	return "%d|%d" % [mini(a.id, b.id), maxi(a.id, b.id)]


func hostile(a: Army, b: Army) -> bool:
	return a.owner != b.owner and not (a.mode == Army.Mode.RETURN and b.mode == Army.Mode.RETURN)


## Hostile armies on the same road edge within road_meet_distance fight a
## ROAD battle where they meet.
func _check_meetings() -> void:
	var reach: float = float(Defs.mil("road_meet_distance"))
	var list: Array[Army] = armies.duplicate()
	for i: int in list.size():
		for j: int in range(i + 1, list.size()):
			var a: Army = list[i]
			var b: Army = list[j]
			if not armies.has(a) or not armies.has(b) or not hostile(a, b) or _met.has(_pair_key(a, b)):
				continue
			if a.size() <= 0 or b.size() <= 0:
				continue
			if a.position(roads).distance_to(b.position(roads)) > reach or not Army.share_edge(a, b):
				continue
			_met[_pair_key(a, b)] = true
			# The waiting / homeward army defends; otherwise the older army attacks.
			var att: Army = a
			var def: Army = b
			if a.mode == Army.Mode.INTERCEPT or (a.mode == Army.Mode.RETURN and b.mode != Army.Mode.INTERCEPT):
				att = b
				def = a
			_road_battle(att, def)


func _road_battle(att: Army, def: Army) -> void:
	var sim: BattleSim = BattleResolver.build(att.units, town(att.origin), def.units, town(def.origin), {
		"battle_context": BattleSim.Context.ROAD, "rng": rng,
	})
	if interactive_battles and (att.owner == "player" or def.owner == "player") and pending_battle.is_empty():
		pending_battle = {
			"sim": sim, "army": att, "defender_army": def, "kind": "road",
			"title": "Road battle: %s vs %s" % [owner_name(att.owner), owner_name(def.owner)],
		}
		paused = true
		battle_started.emit(pending_battle)
		return
	_apply_road_battle(att, def, sim.run_to_end())


## Winner keeps its mission (an interceptor goes home), loser's survivors go home.
func _apply_road_battle(att: Army, def: Army, result: BattleResult) -> Dictionary:
	var involves_player: bool = att.owner == "player" or def.owner == "player"
	for pair: Array in [[att, result.attacker_losses, result.attacker_survivors], [def, result.defender_losses, result.defender_survivors]]:
		var army_obj: Army = pair[0]
		var home: Town = town(army_obj.origin)
		if home != null:
			Town.add_units(home.away, pair[1], -1)
		army_obj.units = (pair[2] as Dictionary).duplicate()
		army_obj.speed = Army.march_speed(army_obj.units)
	var winner: Army = att if result.attacker_won else def
	var loser: Army = def if result.attacker_won else att
	road_battle_resolved.emit(att, def, result)
	if involves_player:
		log_event("Road battle: %s beat %s (lost %d vs %d)" % [owner_name(winner.owner), owner_name(loser.owner),
			Town.count_units(result.attacker_losses if winner == att else result.defender_losses),
			Town.count_units(result.defender_losses if winner == att else result.attacker_losses)])
	for army_obj: Army in [winner, loser]:
		if army_obj.size() <= 0:
			_remove_army(army_obj)
		elif army_obj == loser or army_obj.mode == Army.Mode.INTERCEPT:
			if army_obj.mode != Army.Mode.RETURN:
				army_obj.turn_home()
	return {"loot": {}, "burned": 0, "captured": false}


func _remove_army(a: Army) -> void:
	armies.erase(a)
	army_removed.emit(a.id)


func _on_arrival(a: Army) -> void:
	if a.mode == Army.Mode.INTERCEPT:
		# Waits at the node until the incoming army is met or turns back.
		var incoming: Army = army(a.intercept_army)
		if incoming == null or incoming.mode == Army.Mode.RETURN:
			a.turn_home()
		return
	army_arrived.emit(a)
	var home: Town = town(a.origin)
	var dest: Town = site(a.target)
	if a.mode == Army.Mode.RETURN:
		if home != null:
			Town.add_units(home.away, a.units, -1)
			if home.owner == a.owner:
				Town.add_units(home.units, a.units)
				for r: String in a.loot:
					home.stock[r] = minf(float(home.stock.get(r, 0.0)) + float(a.loot[r]), Economy.cap(home, r))
			resources_changed.emit(home.id)
		if a.owner == "player":
			log_event("Army home in %s: %d units%s" % [home.display_name, a.size(), _loot_text(a.loot, ", carrying ")])
		_remove_army(a)
		return
	if dest == null:
		a.turn_home()
		return
	if dest.owner == a.owner:
		# Reinforce (or the target became ours on the way).
		Town.add_units(home.away, a.units, -1)
		Town.add_units(dest.units, a.units)
		if a.owner == "player":
			log_event("Reinforcements arrived at %s: %d units" % [dest.display_name, a.size()])
		_remove_army(a)
		return
	if a.mode == Army.Mode.REINFORCE:
		a.turn_home()
		return
	_battle(a, home, dest)


func _battle(a: Army, home: Town, dest: Town) -> void:
	var involves_player: bool = a.owner == "player" or dest.owner == "player"
	var sim: BattleSim = BattleResolver.build(a.units, home, dest.units.duplicate(), dest, {
		"mode": a.mode, "hold_at_town": true, "rng": rng,
	})
	if interactive_battles and involves_player and pending_battle.is_empty():
		armies.erase(a)
		pending_battle = {
			"sim": sim, "army": a, "site_id": dest.id, "kind": "site",
			"title": "%s %s: %s vs %s" % [a.mode_name(), dest.display_name, owner_name(a.owner), owner_name(dest.owner)],
		}
		paused = true
		battle_started.emit(pending_battle)
		return
	_apply_site_battle(a, home, dest, sim.run_to_end())


## Applies the watched battle (the view calls this when the sim ends, or on
## Skip after running it to the end). Returns the summary for the end screen.
func finish_battle() -> Dictionary:
	if pending_battle.is_empty():
		return {}
	var b: Dictionary = pending_battle
	var sim: BattleSim = b["sim"]
	var result: BattleResult = sim.run_to_end()
	var summary: Dictionary = {}
	if String(b.get("kind", "site")) == "site":
		var a: Army = b["army"]
		armies.append(a)
		summary = _apply_site_battle(a, town(a.origin), site(b["site_id"]), result)
	else:
		summary = _apply_road_battle(b["army"], b["defender_army"], result)
	pending_battle = {}
	paused = false
	return summary


## Applies a site battle result; returns {"loot", "burned", "captured"}.
func _apply_site_battle(a: Army, home: Town, dest: Town, result: BattleResult) -> Dictionary:
	var summary: Dictionary = {"loot": {}, "burned": 0, "captured": false}
	var defender_owner: String = dest.owner
	var involves_player: bool = a.owner == "player" or defender_owner == "player"
	Town.add_units(dest.units, result.defender_losses, -1)
	Town.add_units(home.away, result.attacker_losses, -1)
	a.units = result.attacker_survivors.duplicate()
	battle_resolved.emit(a, dest.id, result)
	var verb: String = "Raid" if a.mode == Army.Mode.RAID else "Attack"
	if result.attacker_won and a.mode == Army.Mode.CAPTURE and War.can_capture(a.units):
		Town.add_units(home.away, a.units, -1)
		War.apply_capture(dest, a.owner, home.color, a.units)
		if dest.is_fort:
			update_production_bonuses()
		site_captured.emit(dest.id, a.owner)
		summary["captured"] = true
		if involves_player:
			log_event("%s captured by %s" % [dest.display_name, owner_name(a.owner)])
		_remove_army(a)
	elif result.attacker_won:
		var text: String = "%s on %s won" % [verb, dest.display_name]
		if a.mode == Army.Mode.RAID:
			a.loot = War.take_loot(dest, Army.total_carry(a.units))
			summary["loot"] = a.loot.duplicate()
			text = "Raid on %s: %s" % [dest.display_name, _loot_text(a.loot, "looted ")]
			if a.loot.is_empty():
				text = "Raid on %s: nothing to loot" % dest.display_name
			if a.burn_fields and not dest.is_fort:
				var burned: Array[int] = War.burn_fields(dest, int(Defs.mil("raid_burn_fields")))
				summary["burned"] = burned.size()
				if not burned.is_empty():
					text += ", burned %d field%s" % [burned.size(), "" if burned.size() == 1 else "s"]
		else:
			text += " but only %d units left, too few to hold it" % a.size()
		if involves_player:
			log_event(text)
		a.turn_home()
	else:
		if involves_player:
			var why: String = " (%s)" % result.note if result.note != "" else ""
			log_event("%s on %s failed%s: lost %d units" % [verb, dest.display_name, why, Town.count_units(result.attacker_losses)])
		if a.size() > 0:
			a.turn_home()
		else:
			_remove_army(a)
	resources_changed.emit(dest.id)
	return summary


static func _loot_text(loot: Dictionary, prefix: String) -> String:
	var parts: PackedStringArray = []
	for r: String in Defs.RESOURCE_IDS:
		if float(loot.get(r, 0.0)) > 0.0:
			parts.append("%d %s" % [int(loot[r]), r])
	return "" if parts.is_empty() else prefix + ", ".join(parts)


func log_event(text: String) -> void:
	var line: String = "[%s] %s" % [format_clock(clock), text]
	events.append(line)
	if events.size() > 50:
		events.remove_at(0)
	event_logged.emit(line)


static func format_clock(seconds: float) -> String:
	var s: int = int(seconds)
	return "%02d:%02d" % [s / 60, s % 60]

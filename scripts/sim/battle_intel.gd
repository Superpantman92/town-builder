class_name BattleIntel
extends RefCounted
## Issue #170: pure data for the live battle panel. Reads an Engagement and
## its BattleSim (no state change): both sides' armies with commander,
## stance, veterancy, live unit counts per type with health and morale,
## the terrain, recent COUNTER! lines and a projected outcome share.


## Panel rows for `e` as seen by `viewer`:
## {"id", "place", "terrain", "siege", "age", "gate", "capture", "my_side",
##  "projected" (side 0 share 0..1), "events": [String],
##  "sides": [{"label", "mine", "power", "armies": [army row]}, x2]}
## army row: {"id", "name", "owner", "mine", "stance", "stance_name",
##  "commander", "veterancy", "retreating", "focus", "groups": [group row]}
## group row: {"unit", "name", "alive", "total", "hp" 0..1, "morale" 0..1, "routed"}
static func panel_data(game: Node, e: Engagement, viewer: String) -> Dictionary:
	var sim: BattleSim = e.sim
	var groups: Dictionary = _groups(e)
	var sides: Array = []
	var my_side: int = -1
	var power: Array[float] = [0.0, 0.0]
	for s: BattleSim.Soldier in sim.soldiers:
		if s.alive and not s.left_field and not s.retreating:
			power[s.team] += maxf(s.hp, 0.0) * (s.dmin + s.dmax) * 0.5 / maxf(s.interval, 0.1) * s.dealt
	for side: int in 2:
		var rows: Array = []
		var owners: PackedStringArray = []
		var mine: bool = false
		for a: Army in e.sides[side]:
			var row: Dictionary = army_row(game, e, a, side, groups, viewer)
			rows.append(row)
			var on: String = String(game.call("owner_name", a.owner))
			if not owners.has(on):
				owners.append(on)
			if a.owner == viewer and not e.left.has(a.id):
				mine = true
		var garrison: Array = groups.get(_gkey(side, Engagement.GARRISON_KEY), [])
		if not garrison.is_empty():
			var site: Town = game.call("site", e.site_id)
			var gname: String = ("%s garrison" % site.display_name) if site != null else "Garrison"
			rows.append({"id": Engagement.GARRISON_KEY, "name": gname, "owner": site.owner if site != null else "",
				"mine": site != null and site.owner == viewer, "stance": Combat.BALANCED,
				"stance_name": Combat.stance_name(Combat.BALANCED), "commander": "", "veterancy": "",
				"retreating": false, "focus": false, "groups": garrison})
			if site != null:
				var on: String = String(game.call("owner_name", site.owner))
				if not owners.has(on):
					owners.append(on)
				if site.owner == viewer:
					mine = true
		if mine:
			my_side = side
		sides.append({"label": ", ".join(owners) if not owners.is_empty() else "-", "mine": mine,
			"power": power[side], "armies": rows})
	var total: float = power[0] + power[1]
	var events: Array[String] = []
	for ev: Dictionary in (game.get("battle_feed") as Dictionary).get(e.id, []):
		events.append(String(ev["text"]) + ((" x%d" % int(ev["n"])) if int(ev["n"]) > 1 else ""))
	return {
		"id": e.id,
		"place": String(game.call("battle_place", e)),
		"terrain": Terrain.display_name(e.terrain),
		"siege": e.siege,
		"age": e.age,
		"gate": (sim.gate_hp / sim.gate_max_hp) if sim.has_wall() and sim.gate_max_hp > 0.0 else -1.0,
		"capture": sim.capture_share() if sim.capture_mode else -1.0,
		"my_side": my_side,
		"projected": (power[0] / total) if total > 0.0 else 0.5,
		"events": events,
		"sides": sides,
	}


static func army_row(game: Node, e: Engagement, a: Army, side: int, groups: Dictionary, viewer: String) -> Dictionary:
	var cmd: String = ""
	if a.commander != null:
		cmd = "%s (L%d)" % [a.commander.hero_name(), a.commander.level]
	elif e.commanders_in.has(a.id):
		var c: Dictionary = e.commanders_in[a.id]
		cmd = "%s (L%d, fallen)" % [String(c["name"]), int(c["level"])]
	return {
		"id": a.id,
		"name": a.name if a.name != "" else "Army",
		"owner": a.owner,
		"owner_name": String(game.call("owner_name", a.owner)),
		"mine": a.owner == viewer,
		"stance": a.stance,
		"stance_name": Combat.stance_name(a.stance),
		"commander": cmd,
		"veterancy": a.veterancy_name(),
		"retreating": e.retreating.has(a.id) or e.left.has(a.id),
		"focus": a.focus_target,
		"groups": groups.get(_gkey(side, a.id), []),
	}


static func _gkey(side: int, army_id: int) -> String:
	return "%d:%d" % [side, army_id]


## "side:army" -> [group row] from the sim's soldiers.
static func _groups(e: Engagement) -> Dictionary:
	var sim: BattleSim = e.sim
	var acc: Dictionary = {}
	for s: BattleSim.Soldier in sim.soldiers:
		var k: String = _gkey(s.team, s.army_id)
		if not acc.has(k):
			acc[k] = {}
		var by_unit: Dictionary = acc[k]
		if not by_unit.has(s.unit):
			by_unit[s.unit] = {"unit": s.unit, "name": String(Defs.unit(s.unit).get("name", s.unit)),
				"alive": 0, "total": 0, "hp_sum": 0.0, "hp_max": 0.0}
		var g: Dictionary = by_unit[s.unit]
		g["total"] = int(g["total"]) + 1
		g["hp_max"] = float(g["hp_max"]) + s.max_hp
		if s.alive and not s.left_field:
			g["alive"] = int(g["alive"]) + 1
			g["hp_sum"] = float(g["hp_sum"]) + maxf(s.hp, 0.0)
	var share: float = Commander.morale("group_rout_share", 0.3)
	var out: Dictionary = {}
	for k: String in acc:
		var rows: Array = []
		for u: String in acc[k]:
			var g: Dictionary = acc[k][u]
			var parts: PackedStringArray = k.split(":")
			var team: int = int(parts[0])
			var army_id: int = int(parts[1])
			var gk: String = BattleSim.group_key(team, army_id, u)
			var routed: bool = sim.groups.has(gk) and bool((sim.groups[gk] as Dictionary)["routed"])
			var morale: float = 1.0
			if routed:
				morale = 0.0
			elif sim.morale_on and not sim.no_rout.has(army_id) and int(g["total"]) > 0:
				var alive_share: float = float(g["alive"]) / float(g["total"])
				morale = clampf((alive_share - share - sim.shock_of(team, army_id)) / maxf(1.0 - share, 0.01), 0.0, 1.0)
			rows.append({"unit": u, "name": g["name"], "alive": g["alive"], "total": g["total"],
				"hp": float(g["hp_sum"]) / maxf(float(g["hp_max"]), 0.001), "morale": morale, "routed": routed})
		out[k] = rows
	return out


## Short outcome line for the projected bar, from the viewer's side.
static func outcome_text(data: Dictionary) -> String:
	var side: int = int(data.get("my_side", -1))
	var p: float = float(data.get("projected", 0.5))
	var mine: float = p if side <= 0 else 1.0 - p
	if side < 0:
		return "Projected: %d%% / %d%%" % [roundi(p * 100.0), roundi((1.0 - p) * 100.0)]
	if mine >= 0.65:
		return "Projected: winning (%d%%)" % roundi(mine * 100.0)
	if mine <= 0.35:
		return "Projected: losing (%d%%)" % roundi(mine * 100.0)
	return "Projected: even fight (%d%%)" % roundi(mine * 100.0)

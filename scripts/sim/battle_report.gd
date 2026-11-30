class_name BattleReport
extends RefCounted
## Combat v2 battle reports (GDD 4.6, issue #153). `build` is a pure
## function: it turns a plain input dictionary (sides with units before and
## after, the BattleSim damage tally, winner, loot) into the report the UI
## shows. `gather` collects that input from a finished Engagement.
##
## Input: {"id", "time", "kind", "location", "winner" (side or -1),
##   "player_side" (side or -1), "sides": [{"owner", "name", "armies",
##   "stance", "before", "after"}, x2], "tally": [{key: row}, {key: row}],
##   "volley_hits": [int, int], "loot": {}, "captured": bool, "note": String}
## Output adds per side "lost", "before_total", "after_total", "lost_total";
## plus "title", "counters" (lines), "verdict", "won" (player won, or null
## when the player was not in it as -1 / 0 / 1).


static func build(input: Dictionary) -> Dictionary:
	var r: Dictionary = input.duplicate(true)
	var sides: Array = r.get("sides", [])
	for sd: Dictionary in sides:
		var before: Dictionary = sd.get("before", {})
		var after: Dictionary = sd.get("after", {})
		var lost: Dictionary = {}
		for u: String in before:
			var l: int = int(before[u]) - int(after.get(u, 0))
			if l > 0:
				lost[u] = l
		sd["lost"] = lost
		sd["before_total"] = _total(before)
		sd["after_total"] = _total(after)
		sd["lost_total"] = _total(lost)
		sd["stance_name"] = Combat.stance_name(String(sd.get("stance", Combat.BALANCED)))
	var ps: int = int(r.get("player_side", -1))
	var win: int = int(r.get("winner", -1))
	r["won"] = -1 if ps < 0 else (1 if win == ps else 0)
	r["title"] = "%s at %s" % [String(r.get("kind", "Battle")), String(r.get("location", "the road"))]
	r["counters"] = counter_lines(r)
	r["verdict"] = verdict(r)
	return r


static func _total(d: Dictionary) -> int:
	var n: int = 0
	for u: String in d:
		n += maxi(int(d[u]), 0)
	return n


## Plural display name of a unit type ("Spearmen", "Skilled Bowmen").
static func plural(unit_id: String) -> String:
	var n: String = String(Defs.unit(unit_id).get("name", unit_id.capitalize()))
	if n.ends_with("man"):
		return n.substr(0, n.length() - 3) + "men"
	return n + "s"


## Possessive for side `team` as the player reads it.
static func _whose(r: Dictionary, team: int) -> String:
	var ps: int = int(r.get("player_side", -1))
	if ps >= 0:
		return "Your" if team == ps else "Their"
	var sides: Array = r.get("sides", [])
	return "%s's" % String((sides[team] as Dictionary).get("name", "Side %d" % (team + 1))) if team < sides.size() else "Their"


## "Your Spearmen shredded their Siege Engines": the counters that hit
## hardest (multiplier at or above counter_callout_at), most damage first.
static func counter_lines(r: Dictionary) -> Array[String]:
	var rc: Dictionary = Combat.report_cfg()
	var min_dmg: float = float(rc.get("min_counter_damage", 40.0))
	var rows: Array[Dictionary] = []
	var tally: Array = r.get("tally", [])
	for team: int in mini(tally.size(), 2):
		for key: String in (tally[team] as Dictionary):
			var row: Dictionary = tally[team][key]
			if Combat.is_counter(float(row.get("mult", 1.0))) and float(row.get("damage", 0.0)) >= min_dmg:
				var c: Dictionary = row.duplicate()
				c["team"] = team
				rows.append(c)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["damage"]) > float(b["damage"]))
	var out: Array[String] = []
	for row: Dictionary in rows:
		if out.size() >= int(rc.get("max_counter_lines", 3)):
			break
		var team: int = int(row["team"])
		var verb: String = "shredded" if float(row["mult"]) >= 1.4 else "outfought"
		var foe: String = _whose(r, 1 - team)
		if foe == "Your" or foe == "Their":
			foe = foe.to_lower()
		out.append("%s %s %s %s (%d killed)" % [_whose(r, team), plural(String(row["attacker"])), verb, foe + " " + plural(String(row["victim"])), int(row.get("kills", 0))])
	var vh: Array = r.get("volley_hits", [])
	var ps: int = int(r.get("player_side", -1))
	for team: int in mini(vh.size(), 2):
		if int(vh[team]) >= 10 and (ps < 0 or team == ps or out.size() < 4):
			out.append("%s archers landed %d free volley hits before the lines met" % [_whose(r, team), int(vh[team])])
	return out


## One-line verdict from the player's side (or neutral for watched fights).
static func verdict(r: Dictionary) -> String:
	var sides: Array = r.get("sides", [])
	var win: int = int(r.get("winner", -1))
	if win < 0 or sides.size() < 2:
		return "Inconclusive: the armies pulled apart."
	var w: Dictionary = sides[win]
	var l: Dictionary = sides[1 - win]
	var lost_w: int = int(w.get("lost_total", 0))
	var lost_l: int = int(l.get("lost_total", 0))
	var decisive: float = float(Combat.report_cfg().get("decisive_ratio", 2.0))
	var where: String = String(r.get("location", "the road"))
	var captured: bool = bool(r.get("captured", false))
	var ps: int = int(r.get("player_side", -1))
	if ps == win:
		if captured:
			return "Victory: %s is yours (lost %d, killed %d)." % [where, lost_w, lost_l]
		if lost_w > lost_l:
			return "Pyrrhic victory: you held the field but lost %d to their %d." % [lost_w, lost_l]
		if float(lost_l) >= float(maxi(lost_w, 1)) * decisive:
			return "Decisive victory: %d of theirs fell for %d of yours." % [lost_l, lost_w]
		return "Victory: you lost %d, they lost %d." % [lost_w, lost_l]
	if ps == 1 - win:
		if captured:
			return "Defeat: %s has fallen to %s." % [where, String(w.get("name", "the enemy"))]
		if lost_w > lost_l:
			return "Defeat, but they paid dearly: they lost %d to your %d." % [lost_w, lost_l]
		if float(lost_l) >= float(maxi(lost_w, 1)) * decisive:
			return "Crushing defeat: you lost %d, they lost only %d." % [lost_l, lost_w]
		return "Defeat: you lost %d, they lost %d." % [lost_l, lost_w]
	var tail: String = " and took %s" % where if captured else ""
	return "%s beat %s%s (%d lost to %d)." % [String(w.get("name", "Side 1")), String(l.get("name", "Side 2")), tail, lost_l, lost_w]


## Short text for a toast ("Victory at ... - tap for the report").
static func toast_text(r: Dictionary) -> String:
	var head: String = "Battle report"
	match int(r.get("won", -1)):
		1:
			head = "Victory"
		0:
			head = "Defeat"
	return "%s: %s. %s" % [head, String(r.get("title", "Battle")), String(r.get("verdict", ""))]


## Multi-line BBCode body for the report panel.
static func bbcode(r: Dictionary, icon: Callable = Callable()) -> String:
	var lines: Array[String] = []
	lines.append("[b]%s[/b]" % String(r.get("title", "Battle")))
	lines.append(String(r.get("verdict", "")))
	var terrain_line: String = terrain_text(r)
	if terrain_line != "":
		lines.append(terrain_line)
	var sides: Array = r.get("sides", [])
	for i: int in sides.size():
		var sd: Dictionary = sides[i]
		var role: String = "Attacker" if i == 0 else "Defender"
		var mark: String = " (winner)" if int(r.get("winner", -1)) == i else ""
		var armies: Array = sd.get("armies", [])
		var army_txt: String = " - " + ", ".join(PackedStringArray(armies)) if not armies.is_empty() else ""
		lines.append("")
		lines.append("[b]%s: %s[/b]%s%s · %s" % [role, String(sd.get("name", "?")), army_txt, mark, String(sd.get("stance_name", "Balanced"))])
		var before: Dictionary = sd.get("before", {})
		for u: String in Defs.unit_order:
			if int(before.get(u, 0)) <= 0:
				continue
			var after: int = int((sd.get("after", {}) as Dictionary).get(u, 0))
			var picture: String = String(icon.call(u, 20)) + " " if icon.is_valid() else ""
			lines.append("  %s%s: %d -> %d" % [picture, plural(u), int(before[u]), after])
		lines.append("  Total: %d -> %d (lost %d)" % [int(sd.get("before_total", 0)), int(sd.get("after_total", 0)), int(sd.get("lost_total", 0))])
		for cl: String in side_lines(sd, icon):
			lines.append("  " + cl)
	var cnotes: Array = r.get("commander_notes", [])
	if not cnotes.is_empty():
		lines.append("")
		lines.append("[b]Commanders[/b]")
		for n: Variant in cnotes:
			lines.append("  " + String(n))
	var counters: Array = r.get("counters", [])
	if not counters.is_empty():
		lines.append("")
		lines.append("[b]What decided it[/b]")
		for c: Variant in counters:
			lines.append("  " + String(c))
	var loot: Dictionary = r.get("loot", {})
	var loot_parts: Array[String] = []
	for res: String in loot:
		if float(loot[res]) >= 1.0:
			var picture: String = String(icon.call(res, 16)) + " " if icon.is_valid() else ""
			loot_parts.append("%s%d %s" % [picture, roundi(float(loot[res])), res])
	if not loot_parts.is_empty():
		lines.append("")
		lines.append("Loot: " + ", ".join(PackedStringArray(loot_parts)))
	if bool(r.get("captured", false)):
		lines.append("%s changed hands." % String(r.get("location", "The site")))
	if String(r.get("note", "")) != "":
		lines.append("Note: " + String(r["note"]))
	return "\n".join(PackedStringArray(lines))


## Collects the `build` input from a finished engagement. `names` maps
## owner id -> display name; `player` is the player's owner id.
static func gather(e: Engagement, win: int, player: String, names: Dictionary, location: String, extra: Dictionary = {}) -> Dictionary:
	var sides: Array = []
	var ps: int = -1
	for s: int in 2:
		var before: Dictionary = {}
		var after: Dictionary = {}
		var army_names: Array[String] = []
		var owner: String = ""
		var stance: String = Combat.BALANCED
		var keys: Array[int] = []
		for a: Army in e.sides[s]:
			keys.append(a.id)
			if owner == "":
				owner = a.owner
				stance = a.stance
			if a.name != "":
				army_names.append(a.name)
			if a.owner == player:
				ps = s
		if s == BattleSim.DEFENDER and e.joined_units.has(Engagement.GARRISON_KEY):
			keys.append(Engagement.GARRISON_KEY)
			army_names.append("Garrison")
			if owner == "":
				owner = String(extra.get("defender_owner", ""))
			if owner == player:
				ps = s
		for k: int in keys:
			var brought: Dictionary = e.joined_units.get(k, {})
			var surv: Dictionary = e.survivors_of(k)
			for u: String in brought:
				before[u] = int(before.get(u, 0)) + int(brought[u])
			for u: String in surv:
				after[u] = int(after.get(u, 0)) + int(surv[u])
		var cmds: Array = []
		var vet: float = 0.0
		var vet_n: int = 0
		for a: Army in e.sides[s]:
			if e.commanders_in.has(a.id):
				var c: Dictionary = (e.commanders_in[a.id] as Dictionary).duplicate()
				c["fate"] = String(e.commander_fate.get(a.id, ""))
				cmds.append(c)
			var n: int = Town.count_units(e.joined_units.get(a.id, {}))
			vet = Commander.vet_merge(vet, vet_n, float(e.veterancy_in.get(a.id, 0.0)), n)
			vet_n += n
		var routed: Array[String] = []
		for rt: Dictionary in e.sim.routs:
			if int(rt["team"]) == s:
				routed.append(String(rt["unit"]))
		sides.append({"owner": owner, "name": String(names.get(owner, owner)), "armies": army_names,
			"stance": stance, "before": before, "after": after, "commanders": cmds,
			"veterancy": vet, "veterancy_name": Commander.vet_rank_name(vet), "routed": routed})
	var kind: String = "Battle"
	if e.siege:
		kind = "Raid" if e.sim.context == BattleSim.Context.RAID else "Siege"
	elif e.site_id != "":
		kind = "Outskirts battle"
	else:
		kind = "Road battle"
	return {
		"id": e.id, "time": float(extra.get("time", 0.0)), "kind": kind, "location": location,
		"winner": win, "player_side": ps, "sides": sides,
		"tally": e.sim.tally.duplicate(true), "volley_hits": e.sim.volley_hits.duplicate(),
		"loot": extra.get("loot", {}), "captured": bool(extra.get("captured", false)),
		"note": e.sim.note,
		"terrain": e.terrain if not e.siege else "walls",
		"commander_notes": e.commander_notes.duplicate(),
	}


## Combat v3: "Fought on: Hill (defender holds the high ground ...)".
static func terrain_text(r: Dictionary) -> String:
	var t: String = String(r.get("terrain", ""))
	if t == "" or t == "walls":
		return "Fought at the walls." if t == "walls" else ""
	if not Terrain.valid(t) or t == Terrain.OPEN:
		return "Fought on: %s" % Terrain.display_name(Terrain.OPEN)
	return "Fought on: %s (%s)" % [Terrain.display_name(t), Terrain.short(t)]


## Combat v3 lines for one side: commander, veterancy, routs.
static func side_lines(sd: Dictionary, icon: Callable = Callable()) -> Array[String]:
	var out: Array[String] = []
	for c: Dictionary in sd.get("commanders", []):
		var names: PackedStringArray = []
		for t: Variant in c.get("traits", []):
			var picture: String = String(icon.call(String(t), 18)) + " " if icon.is_valid() else ""
			names.append(picture + Commander.trait_name(String(t)))
		var fate: String = String(c.get("fate", ""))
		var tail: String = ""
		if fate == "killed":
			tail = " · fell"
		elif fate == "wounded":
			tail = " · wounded"
		var portrait: String = String(icon.call("commander", 20)) + " " if icon.is_valid() else ""
		out.append("%sCommander: %s (L%d, %s)%s" % [portrait, String(c.get("name", "?")), int(c.get("level", 1)), ", ".join(names), tail])
	var vet: float = float(sd.get("veterancy", 0.0))
	out.append("Veterancy: %s %s" % [Commander.vet_rank_name(vet), Commander.chevrons(vet)])
	var routed: Array = sd.get("routed", [])
	if not routed.is_empty():
		var names2: PackedStringArray = []
		for u: Variant in routed:
			names2.append(plural(String(u)))
		out.append("Routed: " + ", ".join(names2))
	return out

class_name Intel
extends RefCounted
## Attack warnings and army visibility at each Watchtower level (E3).

const BANDS: Array[String] = ["Smaller", "Similar", "Larger", "Overwhelming"]
static func config() -> Dictionary:
	return Defs.econ("intel")


## A fixed random skew for one attack, rather than a new roll each frame.
static func roll_skew(rng: RandomNumberGenerator) -> float:
	var bounds: Array = config()["warning_eta_skew"]
	return rng.randf_range(float(bounds[0]), float(bounds[1]))


## Size band of the attacker vs the defender garrison (by unit count).
static func size_band(attacker_count: int, garrison_count: int) -> String:
	var ratio: float = float(attacker_count) / float(maxi(garrison_count, 1))
	var bounds: Array = config()["warning_size_ratios"]
	if ratio < float(bounds[0]):
		return BANDS[0]
	if ratio <= float(bounds[1]):
		return BANDS[1]
	if ratio <= float(bounds[2]):
		return BANDS[2]
	return BANDS[3]


## Infantry / ranged / siege share in percent (rounded).
static func composition(p_units: Dictionary) -> Dictionary:
	var out: Dictionary = {"infantry": 0, "ranged": 0, "siege": 0}
	var total: int = Town.count_units(p_units)
	if total <= 0:
		return out
	var raw: Dictionary = {"infantry": 0, "ranged": 0, "siege": 0}
	for u: String in p_units:
		raw[unit_class(u)] = int(raw[unit_class(u)]) + int(p_units[u])
	for k: String in raw:
		out[k] = roundi(100.0 * float(raw[k]) / float(total))
	return out


static func unit_class(unit_id: String) -> String:
	var klass: String = String(Defs.unit(unit_id).get("class", "infantry"))
	return klass if klass == "siege" or klass == "ranged" else "infantry"


## An open road segment is visible when both ends are in sight. A unit
## standing exactly on the boundary node is visible even if its next edge isn't.
static func road_army_visible(a: Army, roads: RoadGraph, nodes: Dictionary) -> bool:
	var edge: Array[String] = a.current_edge()
	if nodes.has(edge[0]) and nodes.has(edge[1]):
		return true
	if nodes.has(edge[0]):
		return a.position(roads).is_equal_approx(roads.position_of(edge[0]))
	return false


## Everything a defender at `level` sees. Keys always present: "level",
## "eta" (shown ETA in s), "eta_exact" (bool). Higher levels add "attacker",
## "band", "composition", "mode", "units". "recallable" is always known.
static func report(a: Army, level: int, garrison_count: int, skew: float) -> Dictionary:
	var r: Dictionary = {"level": level, "eta_exact": level >= 1, "recallable": a.can_recall()}
	r["eta"] = a.eta() if level >= 1 else a.eta() * skew
	if level >= 1:
		r["attacker"] = a.owner
	if level >= 2:
		r["band"] = size_band(a.size(), garrison_count)
	if level >= 3:
		r["composition"] = composition(a.units)
		r["mode"] = a.mode_name()
	if level >= 4:
		r["units"] = a.units.duplicate()
	return r


## One-line text for the banner / event log.
static func describe(r: Dictionary, attacker_name: String = "", include_attacker: bool = true) -> String:
	var parts: PackedStringArray = []
	if include_attacker:
		parts.append("%s attacks!" % (attacker_name if attacker_name != "" else String(r["attacker"])) if r.has("attacker") else "Attack incoming!")
	var eta_s: String = "%02d:%02d" % [int(r["eta"]) / 60, int(r["eta"]) % 60]
	parts.append(("ETA %s" if bool(r["eta_exact"]) else "ETA ~%s") % eta_s)
	if r.has("band"):
		parts.append("Size: %s" % r["band"])
	if r.has("composition"):
		var c: Dictionary = r["composition"]
		parts.append("%s · inf %d%% / rng %d%% / siege %d%%" % [r["mode"], int(c["infantry"]), int(c["ranged"]), int(c["siege"])])
	if r.has("units"):
		var u: PackedStringArray = []
		for id: String in r["units"]:
			u.append("%d %s" % [int(r["units"][id]), Defs.unit(id).get("name", id)])
		parts.append(", ".join(u))
	return " · ".join(parts)


# --- L4 / L5 research at the Watchtower (E3b) ------------------------------

static func is_research(line: String) -> bool:
	return (config()["research"] as Dictionary).has(line)


static func research_def(line: String) -> Dictionary:
	return (config()["research"] as Dictionary).get(line, {})


static func has_research(town: Town, line: String) -> bool:
	return int(town.research.get(line, 0)) >= 1


## Building a research line is done at: "watchtower" unless it names one
## with "at" (Military Intelligence is at the Military, issue #158).
static func research_building(line: String) -> String:
	return String(research_def(line).get("at", "watchtower"))


## Level of `research_building(line)` the research needs.
static func research_needs_level(line: String) -> int:
	var d: Dictionary = research_def(line)
	return int(d.get("needs_level", d.get("needs_watchtower", 1)))


## Research lines done at `building_id`, in data order.
static func research_at(building_id: String) -> Array[String]:
	var out: Array[String] = []
	for line: String in (config()["research"] as Dictionary):
		if research_building(line) == building_id:
			out.append(line)
	return out


static func research_cost(line: String) -> Dictionary:
	var out: Dictionary = {}
	var cost: Dictionary = research_def(line).get("cost", {})
	for r: String in cost:
		out[r] = float(cost[r])
	return out


static func research_time(line: String) -> float:
	return float(research_def(line).get("time_s", 0.0))


static func research_block_reason(town: Town, line: String) -> String:
	if not is_research(line):
		return "Unknown research"
	var d: Dictionary = research_def(line)
	if has_research(town, line):
		return "Researched"
	for r: Dictionary in town.research_queue:
		if r["line"] == line:
			return "Researching"
	var at: String = research_building(line)
	var need_lv: int = research_needs_level(line)
	if town.level(at) < need_lv:
		return "Needs %s %d" % [String(Defs.building(at).get("name", at)), need_lv]
	var needs: String = String(d.get("needs", ""))
	if needs != "" and not has_research(town, needs):
		return "Needs %s" % String(research_def(needs)["name"])
	if not town.research_queue.is_empty():
		return "Research busy"
	if not town.can_afford(research_cost(line)):
		return "Not enough resources"
	return ""


## Queues the research in the town's research slot (shared with the Blacksmith).
static func start_research(town: Town, line: String) -> bool:
	if research_block_reason(town, line) != "":
		return false
	var cost: Dictionary = research_cost(line)
	town._pay(cost)
	var t: float = research_time(line)
	town.research_queue.append({"line": line, "to_tier": 1, "time_total": t, "time_left": t, "cost": cost})
	return true


## Intel level one town provides: its Watchtower level, raised by finished
## research while the Watchtower still stands at the level it needs.
static func town_level(town: Town) -> int:
	var best: int = town.level("watchtower")
	for line: String in research_at("watchtower"):
		var d: Dictionary = research_def(line)
		if has_research(town, line) and town.level("watchtower") >= research_needs_level(line):
			var needs: String = String(d.get("needs", ""))
			if needs == "" or has_research(town, needs):
				best = maxi(best, int(d["level"]))
	return best


## Stock rounded to the nearest stock_estimate_step (an estimate, not exact).
static func estimate_stock(amount: float) -> int:
	var step: float = float(config()["stock_estimate_step"])
	return int(roundf(amount / step) * step)


## L4 inspect of a town or fort: Town Hall and wall levels, the buildings on
## its plots, an estimate of its stock and its exact garrison.
static func inspect(t: Town) -> Dictionary:
	var buildings: Array[Dictionary] = []
	for i: int in t.plots.size():
		var p: Dictionary = t.plots[i]
		if String(p["building"]) == "":
			continue
		buildings.append({"id": String(p["building"]), "name": String(Defs.buildings.get(p["building"], {}).get("name", p["building"])),
			"level": int(p["level"]), "burned": bool(p.get("burned", false)), "inside": bool(p.get("inside", true))})
	var stock: Dictionary = {}
	for r: String in Defs.RESOURCE_IDS:
		stock[r] = estimate_stock(float(t.stock.get(r, 0.0)))
	return {"town": t.id, "name": t.display_name, "owner": t.owner, "fort": t.is_fort,
		"town_hall": t.level("town_hall"), "wall": t.level("wall"), "buildings": buildings,
		"stock_estimate": stock, "garrison": t.units.duplicate()}


## Multi-line text of an inspect dictionary for the Info / advisor panels.
static func inspect_lines(d: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if d.is_empty():
		return lines
	if bool(d.get("fort", false)):
		lines.append("Wall L%d" % int(d["wall"]))
	else:
		lines.append("Town Hall L%d · Wall L%d" % [int(d["town_hall"]), int(d["wall"])])
		var b: PackedStringArray = []
		for e: Dictionary in d["buildings"]:
			b.append("%s L%d%s" % [e["name"], int(e["level"]), " (burned)" if bool(e["burned"]) else ""])
		lines.append("Buildings: " + (", ".join(b) if not b.is_empty() else "none"))
		var s: PackedStringArray = []
		for r: String in d["stock_estimate"]:
			s.append("~%d %s" % [int(d["stock_estimate"][r]), r])
		lines.append("Stock (estimate): " + ", ".join(s))
	var g: PackedStringArray = []
	for u: String in d["garrison"]:
		if int(d["garrison"][u]) > 0:
			g.append("%d %s" % [int(d["garrison"][u]), Defs.unit(u).get("name", u)])
	lines.append("Garrison: " + (", ".join(g) if not g.is_empty() else "empty"))
	return lines

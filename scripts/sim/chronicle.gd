class_name Chronicle
extends RefCounted
## Issue #214: the living chronicle. Records notable moments of a match scored
## by drama, names heroes from their deeds and remembers the grievances AI
## lords hold against each other. Pure logic, event-driven (no per-tick work),
## saved with Game. Tuning in data/chronicle.json (GDD section 46).

const PATH := "res://data/chronicle.json"
static var _cfg: Dictionary = {}

## {"id", "t", "kind", "drama", "text", "owners": Array, "place", "hero"}.
## At most cfg "keep" entries: the lowest drama is dropped first.
var entries: Array[Dictionary] = []
## Named heroes: key ("c<id>" commander / "a<id>" company) -> {"key", "name",
## "epithet", "full", "owner", "deed", "kind", "t", "alive", "fate"}.
var heroes: Dictionary = {}
## Commander deeds: commander id (String) -> {"hold": {place: n}, "wins",
## "outnumbered", "kills", "captures", "wounds", "place"}.
var deeds: Dictionary = {}
## victim -> {culprit -> Array[{"kind", "t", "text"}]} newest last.
var grievances: Dictionary = {}
## "recorded", "by_kind", "buckets" (drama histogram), "heroes", "companies",
## "hero_deaths", "grievances", "memories" (lines that recalled a grievance).
var stats: Dictionary = {}
## Kinds already recorded once (first-of-kind bonus; first_blood guard).
var firsts: Dictionary = {}
## owner -> fewest towns held this match (comeback detection).
var low_water: Dictionary = {}
var _next_id: int = 1
var rng := RandomNumberGenerator.new()


func _init() -> void:
	reset(0)


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Defs.load_json(PATH)
	return _cfg


static func moment_def(kind: String) -> Dictionary:
	return (cfg().get("moments", {}) as Dictionary).get(kind, {}) as Dictionary


func reset(seed_value: int) -> void:
	entries.clear()
	heroes.clear()
	deeds.clear()
	grievances.clear()
	firsts.clear()
	low_water.clear()
	_next_id = 1
	rng.seed = seed_value * 31 + 214
	var buckets: Array = []
	buckets.resize((cfg().get("drama_buckets", []) as Array).size() + 1)
	buckets.fill(0)
	stats = {"recorded": 0, "by_kind": {}, "buckets": buckets, "heroes": 0, "companies": 0,
		"hero_deaths": 0, "grievances": 0, "memories": 0}


## Fills {key} placeholders from `vars`.
static func fill(text: String, vars: Dictionary) -> String:
	for k: String in vars:
		text = text.replace("{%s}" % k, str(vars[k]))
	return text


## Records a moment. `vars` fills the line ({a}, {b}, {place}, ...), `owners`
## are the lords involved (the player adds `player_bonus`), `bonus` adds
## drama. Returns the entry ({} for an unknown kind).
func record(kind: String, clock: float, vars: Dictionary, owners: Array = [], bonus: float = 0.0, player: String = "") -> Dictionary:
	var d: Dictionary = moment_def(kind)
	if d.is_empty():
		return {}
	var drama: float = float(d.get("drama", 30)) + bonus
	if player != "" and player in owners:
		drama += float(cfg().get("player_bonus", 15))
	if not firsts.has(kind):
		firsts[kind] = true
		if kind != "first_blood" and kind != "match_end":
			drama += float(cfg().get("first_bonus", 10))
	drama = clampf(drama, 0.0, 100.0)
	var pool: Array = d.get("lines", [])
	var text: String = fill(String(pool[rng.randi() % pool.size()]), vars) if not pool.is_empty() else kind
	text = text.substr(0, 1).to_upper() + text.substr(1)
	var e: Dictionary = {"id": _next_id, "t": clock, "kind": kind, "drama": roundi(drama), "text": text,
		"owners": owners.duplicate(), "place": String(vars.get("place", "")), "hero": String(vars.get("hero", ""))}
	_next_id += 1
	entries.append(e)
	stats["recorded"] = int(stats["recorded"]) + 1
	var bk: Dictionary = stats["by_kind"]
	bk[kind] = int(bk.get(kind, 0)) + 1
	(stats["buckets"] as Array)[bucket_of(drama)] += 1
	var keep: int = int(cfg().get("keep", 60))
	if entries.size() > keep:
		var low: int = 0
		for i: int in entries.size():
			if int(entries[i]["drama"]) < int(entries[low]["drama"]):
				low = i
		entries.remove_at(low)
	return e


static func bucket_of(drama: float) -> int:
	var edges: Array = cfg().get("drama_buckets", [])
	for i: int in edges.size():
		if drama < float(edges[i]):
			return i
	return edges.size()


## The `n` most dramatic moments (ties: earlier first), in time order.
func top(n: int = -1) -> Array[Dictionary]:
	if n < 0:
		n = int(cfg().get("scroll_top", 8))
	var sorted: Array[Dictionary] = entries.duplicate()
	sorted.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return int(x["drama"]) > int(y["drama"]) or (int(x["drama"]) == int(y["drama"]) and int(x["id"]) < int(y["id"])))
	var out: Array[Dictionary] = sorted.slice(0, n)
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["id"]) < int(y["id"]))
	return out


# --- heroes ------------------------------------------------------------------

## Adds one battle to a commander's deeds and returns the epithet it earns now
## ({"epithet", "deed"}) or {} (none, or already named).
## `kills`, `captured` and `outnumbered` describe this battle.
func note_deeds(commander_id: int, won: bool, defending: bool, place: String, kills: int,
		outnumbered: bool, captured: bool, wounded: bool) -> Dictionary:
	var k: String = str(commander_id)
	var d: Dictionary = deeds.get(k, {"hold": {}, "wins": 0, "outnumbered": 0, "kills": 0, "captures": 0, "wounds": 0, "place": ""})
	d["kills"] = int(d["kills"]) + kills
	if wounded:
		d["wounds"] = int(d["wounds"]) + 1
	if won:
		d["wins"] = int(d["wins"]) + 1
		if defending:
			var h: Dictionary = d["hold"]
			h[place] = int(h.get(place, 0)) + 1
		if outnumbered:
			d["outnumbered"] = int(d["outnumbered"]) + 1
			d["place"] = place
		if captured:
			d["captures"] = int(d["captures"]) + 1
	deeds[k] = d
	if heroes.has("c" + k):
		return {}
	return earned(d)


## The first epithet whose needs `d` meets ({"epithet", "deed"} or {}).
static func earned(d: Dictionary) -> Dictionary:
	var best_hold: int = 0
	var hold_place: String = ""
	for p: String in (d.get("hold", {}) as Dictionary):
		if int(d["hold"][p]) > best_hold:
			best_hold = int(d["hold"][p])
			hold_place = p
	var have: Dictionary = {"hold": best_hold, "wins": int(d.get("wins", 0)), "outnumbered": int(d.get("outnumbered", 0)),
		"kills": int(d.get("kills", 0)), "captures": int(d.get("captures", 0)), "wounds": int(d.get("wounds", 0))}
	for ep: Dictionary in ((cfg().get("heroes", {}) as Dictionary).get("epithets", []) as Array):
		var need: Dictionary = ep.get("need", {})
		var ok: bool = true
		for key: String in need:
			if int(have.get(key, 0)) < int(need[key]):
				ok = false
				break
		if not ok:
			continue
		var first_key: String = String(need.keys()[0]) if not need.is_empty() else "wins"
		var place: String = hold_place if first_key == "hold" else String(d.get("place", ""))
		return {"epithet": String(ep["epithet"]), "deed": fill(String(ep.get("deed", "")),
			{"place": place, "n": int(have.get(first_key, 0))})}
	return {}


## Registers a named hero. Returns the hero record.
func add_hero(key: String, hero_name: String, epithet: String, owner: String, deed: String, kind: String, clock: float) -> Dictionary:
	var full: String = "%s %s" % [hero_name, epithet] if epithet != "" else hero_name
	var h: Dictionary = {"key": key, "name": hero_name, "epithet": epithet, "full": full, "owner": owner, "deed": deed,
		"kind": kind, "t": clock, "alive": true, "fate": ""}
	heroes[key] = h
	stats["companies" if kind == "company" else "heroes"] = int(stats["companies" if kind == "company" else "heroes"]) + 1
	return h


func hero(key: String) -> Dictionary:
	return heroes.get(key, {}) as Dictionary


## Marks a hero fallen. True when `key` was a living hero.
func hero_fell(key: String, fate: String) -> bool:
	var h: Dictionary = hero(key)
	if h.is_empty() or not bool(h["alive"]):
		return false
	h["alive"] = false
	h["fate"] = fate
	stats["hero_deaths"] = int(stats["hero_deaths"]) + 1
	return true


## A company name for an army from `town_name` (deterministic per army id).
static func company_name(army_id: int, town_name: String) -> String:
	var names: Array = (((cfg().get("heroes", {}) as Dictionary).get("company", {}) as Dictionary).get("names", []) as Array)
	if names.is_empty():
		return "Veterans of %s" % town_name
	return fill(String(names[absi(army_id) % names.size()]), {"town": town_name})


static func company_rank() -> int:
	return int(((cfg().get("heroes", {}) as Dictionary).get("company", {}) as Dictionary).get("min_rank", 3))


## Heroes sorted: living first, then by when they were named.
func hero_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k: String in heroes:
		out.append(heroes[k])
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["t"]) < float(y["t"]))
	return out


# --- grievances ----------------------------------------------------------------

## Remembers that `culprit` wronged `victim` (kind from cfg grievances.kinds).
func grieve(victim: String, culprit: String, kind: String, clock: float, vars: Dictionary) -> void:
	if victim == culprit or victim == "" or culprit == "":
		return
	var g: Dictionary = cfg().get("grievances", {})
	var tpl: String = String((g.get("kinds", {}) as Dictionary).get(kind, ""))
	if tpl == "":
		return
	var row: Dictionary = grievances.get(victim, {})
	var list: Array = row.get(culprit, [])
	list.append({"kind": kind, "t": clock, "text": fill(tpl, vars)})
	while list.size() > int(g.get("keep", 3)):
		list.pop_front()
	row[culprit] = list
	grievances[victim] = row
	stats["grievances"] = int(stats["grievances"]) + 1


func grievances_of(victim: String, culprit: String) -> Array:
	return ((grievances.get(victim, {}) as Dictionary).get(culprit, []) as Array)


## The newest grievance text `victim` holds against `culprit` ("" if none).
func grievance(victim: String, culprit: String) -> String:
	var list: Array = grievances_of(victim, culprit)
	return String((list[-1] as Dictionary)["text"]) if not list.is_empty() else ""


## A remembered-grievance sentence for a lord line, or "" (none / not this time).
func memory_line(victim: String, culprit: String) -> String:
	var gtext: String = grievance(victim, culprit)
	if gtext == "":
		return ""
	var g: Dictionary = cfg().get("grievances", {})
	if rng.randf() >= float(g.get("memory_chance", 0.6)):
		return ""
	var leads: Array = g.get("lead_ins", ["Remember: {g}."])
	var s: String = String(leads[rng.randi() % leads.size()])
	stats["memories"] = int(stats["memories"]) + 1
	return s.replace("{G}", gtext.substr(0, 1).to_upper() + gtext.substr(1)).replace("{g}", gtext)


# --- comebacks -----------------------------------------------------------------

## Tracks towns held per lord. Returns "last_town" when a lord drops to one
## town, "comeback" when a lord who fell to one climbs back to 3+, else "".
func note_held(owner: String, held: int) -> String:
	var before: int = int(low_water.get(owner, held))
	if not low_water.has(owner) or held < before:
		low_water[owner] = held
	if held == 1 and before > 1:
		return "last_town"
	var k: String = "comeback|" + owner
	if before == 1 and held >= 3 and not firsts.has(k):
		firsts[k] = true
		return "comeback"
	return ""


# --- export --------------------------------------------------------------------

## Plain-text summary for the clipboard.
func share_text(title: String, fate: String, top_n: int = -1) -> String:
	var lines: PackedStringArray = ["== %s ==" % title, fate, "", "Great moments:"]
	for e: Dictionary in top(top_n):
		lines.append("[%s] %s" % [_clock(float(e["t"])), String(e["text"])])
	var hs: Array[Dictionary] = hero_list()
	if not hs.is_empty():
		lines.append("")
		lines.append("Heroes of the realm:")
		for h: Dictionary in hs:
			lines.append("- %s, %s%s" % [String(h["full"]), String(h["deed"]),
				"" if bool(h["alive"]) else " (fell: %s)" % String(h["fate"])])
	return "\n".join(lines)


static func _clock(t: float) -> String:
	var s: int = int(t)
	return "%d:%02d" % [s / 60, s % 60]

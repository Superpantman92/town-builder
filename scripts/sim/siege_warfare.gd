class_name SiegeWarfare
extends RefCounted
## Issue #212: siege camps, engines, sallies, breaches and starvation.
##
## A pure bookkeeping object held by `Game.sieges` (saved with the match). It
## keeps the camps (one per invested site), breach repairs and the harness
## counters, and offers static rules (engine needs per wall level, wall
## sections, food drain, morale, AI choices). `Game` (the "Issue #212"
## section of game_state.gd) moves armies, starts battles and captures.
## Tuning: data/siege.json, GDD section 46.

const PATH := "res://data/siege.json"
const ENGINES: Array[String] = ["ladders", "ram", "tower", "catapult"]
static var _cfg: Dictionary = {}

## site id -> camp Dictionary (see new_camp).
var camps: Dictionary = {}
## site id -> true while its owner repairs a breached wall.
var repairing: Dictionary = {}
## Harness counters (camps, assaults, starvations, sallies, breaches, ...).
var counts: Dictionary = {}
## Seconds from the first army at the walls to the end of each siege.
var lengths: Array[float] = []
## Engagement id -> clock the siege began (camp start, or the assault start).
var assault_start: Dictionary = {}
## Engagement id -> {"site", "kind" ("sally" / "relief")}.
var field_battles: Dictionary = {}
var _acc: float = 0.0
## Siege choices and ladder rolls (kept apart from Game.rng).
var rng := RandomNumberGenerator.new()


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f: FileAccess = FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_cfg = d
	return _cfg


static func sub(section: String, key: String, fallback: float = 0.0) -> float:
	return float((cfg().get(section, {}) as Dictionary).get(key, fallback))


static func enabled() -> bool:
	return bool(cfg().get("enabled", true))


## Issue #217: the siege RNG is always seeded from the match seed.
func reset(seed_value: int = 0) -> void:
	rng.seed = seed_value * 31 + 212
	camps.clear()
	repairing.clear()
	counts = {}
	lengths.clear()
	assault_start.clear()
	field_battles.clear()
	_acc = 0.0


func bump(key: String, by: int = 1) -> void:
	counts[key] = int(counts.get(key, 0)) + by


## True once per `tick_s` of game time (the camps update at 1 Hz).
func tick_due(dt: float) -> float:
	_acc += dt
	var every: float = sub("camp", "tick_s", 1.0)
	if _acc < every:
		return 0.0
	var s: float = _acc
	_acc = 0.0
	return s


func camp(site_id: String) -> Dictionary:
	return camps.get(site_id, {})


func note_length(seconds: float) -> void:
	lengths.append(seconds)


## {"sieges", "avg_len_s", ...counts} for the harness and tests.
func summary() -> Dictionary:
	var out: Dictionary = counts.duplicate()
	out["sieges"] = lengths.size()
	var total: float = 0.0
	for l: float in lengths:
		total += l
	out["avg_len_s"] = total / float(lengths.size()) if not lengths.is_empty() else 0.0
	return out


## A new camp of `owner` at `site_id` (armies `army_ids`) started at `clock`.
static func new_camp(site_id: String, owner: String, army_ids: Array, clock: float, food0: float, is_fort: bool) -> Dictionary:
	return {
		"site": site_id, "owner": owner, "armies": army_ids.duplicate(), "start": clock,
		"food0": food0, "store": sub("camp", "fort_store_s", 110.0) if is_fort else 0.0,
		"fort": is_fort, "morale": 1.0, "engines": {}, "queue": [],
		"oil": false, "archers": false, "last_sally": -1000.0, "sallies": 0, "aid_called": false,
		"starving": false, "warned_starving": false,
	}


# --- engines ------------------------------------------------------------------

static func engine_def(id: String) -> Dictionary:
	return (cfg().get("engines", {}) as Dictionary).get(id, {})


static func engine_name(id: String) -> String:
	return String(engine_def(id).get("name", id.capitalize()))


static func engine_cost(id: String) -> Dictionary:
	return engine_def(id).get("cost", {})


static func engine_time(id: String) -> float:
	return float(engine_def(id).get("time_s", 30.0))


## Engine sets (any one of them) a wall of `level` needs for an assault.
static func needs_for(level: int) -> Array:
	var n: Dictionary = cfg().get("needs", {})
	return n.get(str(clampi(level, 0, 5)), [[]])


## Engines a camp has, counting the army's own siege units (a Siege Engine
## unit acts as a ram, a Catapult unit as a catapult).
static func engines_with_units(engines: Dictionary, units: Dictionary) -> Dictionary:
	var have: Dictionary = engines.duplicate()
	if int(units.get("siege_engine", 0)) > 0:
		have["ram"] = maxi(int(have.get("ram", 0)), 1)
	if int(units.get("catapult", 0)) > 0:
		have["catapult"] = maxi(int(have.get("catapult", 0)), 1)
	return have


## True when an assault on a wall of `level` has what it needs (a breach
## opens any wall).
static func is_ready(level: int, have: Dictionary, breached: bool) -> bool:
	if breached or level <= 0:
		return true
	for group: Array in needs_for(level):
		var ok: bool = true
		for id: Variant in group:
			if int(have.get(String(id), 0)) <= 0:
				ok = false
				break
		if ok:
			return true
	return false


## The cheapest set of engines still missing for `level` ([] when ready).
static func missing(level: int, have: Dictionary, breached: bool) -> Array[String]:
	var best: Array[String] = []
	if is_ready(level, have, breached):
		return best
	var best_cost: float = INF
	for group: Array in needs_for(level):
		var miss: Array[String] = []
		var cost: float = 0.0
		for id: Variant in group:
			if int(have.get(String(id), 0)) <= 0:
				miss.append(String(id))
				for r: String in engine_cost(String(id)):
					cost += float(engine_cost(String(id))[r])
		if cost < best_cost:
			best_cost = cost
			best = miss
	return best


## Queues `engine` in `c` (no cost check; Game pays first).
static func queue_engine(c: Dictionary, engine: String) -> void:
	(c["queue"] as Array).append({"engine": engine, "left": engine_time(engine)})


## Advances the camp's build queue (one engine at a time); returns the
## engines finished this step.
static func advance_queue(c: Dictionary, dt: float) -> Array[String]:
	var done: Array[String] = []
	var q: Array = c["queue"]
	var left: float = dt
	while not q.is_empty() and left > 0.0:
		var job: Dictionary = q[0]
		var use: float = minf(left, float(job["left"]))
		job["left"] = float(job["left"]) - use
		left -= use
		if float(job["left"]) <= 0.0001:
			q.pop_front()
			var eng: Dictionary = c["engines"]
			eng[String(job["engine"])] = int(eng.get(String(job["engine"]), 0)) + 1
			done.append(String(job["engine"]))
	return done


static func queued(c: Dictionary, engine: String) -> bool:
	for job: Dictionary in c.get("queue", []):
		if String(job["engine"]) == engine:
			return true
	return false


# --- wall sections and breaches -----------------------------------------------

static func section_count() -> int:
	return maxi(1, int(sub("walls", "sections", 4)))


## Hit points of one wall section of `t` (0 without a wall).
static func section_max(t: Town) -> float:
	var lv: int = t.level("wall")
	if lv <= 0:
		return 0.0
	var hps: Array = Defs.building("wall")["effects"]["hp"]
	return float(hps[clampi(lv, 0, hps.size() - 1)]) / float(section_count())


## Damage on each section (size section_count()).
static func damage_of(t: Town) -> Array:
	if t.wall_damage.size() != section_count():
		var d: Array = []
		d.resize(section_count())
		d.fill(0.0)
		for i: int in mini(t.wall_damage.size(), d.size()):
			d[i] = float(t.wall_damage[i])
		t.wall_damage = d
	return t.wall_damage


## Remaining HP share (0..1) of each section.
static func section_hp(t: Town) -> Array[float]:
	var out: Array[float] = []
	var mx: float = section_max(t)
	for v: Variant in damage_of(t):
		out.append(1.0 if mx <= 0.0 else clampf(1.0 - float(v) / mx, 0.0, 1.0))
	return out


static func broken_sections(t: Town) -> int:
	var mx: float = section_max(t)
	if mx <= 0.0:
		return 0
	var n: int = 0
	for v: Variant in damage_of(t):
		if float(v) >= mx - 0.001:
			n += 1
	return n


static func breached(t: Town) -> bool:
	return broken_sections(t) > 0


static func damaged(t: Town) -> bool:
	for v: Variant in damage_of(t):
		if float(v) > 0.0:
			return true
	return false


## Bombards the most damaged standing section of `t`; true when it breaks.
static func bombard(t: Town, dmg: float) -> bool:
	var mx: float = section_max(t)
	if mx <= 0.0 or dmg <= 0.0:
		return false
	var d: Array = damage_of(t)
	var pick: int = -1
	for i: int in d.size():
		if float(d[i]) < mx - 0.001 and (pick < 0 or float(d[i]) > float(d[pick])):
			pick = i
	if pick < 0:
		return false
	d[pick] = minf(float(d[pick]) + dmg, mx)
	return float(d[pick]) >= mx - 0.001


## Marks one section broken (an assault brought the wall down).
static func break_section(t: Town) -> void:
	var mx: float = section_max(t)
	if mx <= 0.0:
		return
	if not breached(t):
		bombard(t, mx)


## Repairs up to `hp` on the most damaged section; returns HP restored.
static func repair(t: Town, hp: float) -> float:
	var d: Array = damage_of(t)
	var pick: int = -1
	for i: int in d.size():
		if float(d[i]) > 0.0 and (pick < 0 or float(d[i]) > float(d[pick])):
			pick = i
	if pick < 0:
		return 0.0
	var real: float = minf(hp, float(d[pick]))
	d[pick] = float(d[pick]) - real
	return real


## Wall HP lost per second to `catapults` (army units + camp engines).
static func bombard_dps(level: int, unit_catapults: int, engine_catapults: int) -> float:
	var dps: float = float(unit_catapults) * sub("walls", "catapult_dps", 9.0) \
		+ float(engine_catapults) * sub("walls", "engine_catapult_dps", 14.0)
	if level >= int(sub("walls", "stone_wall_level", 3)):
		dps *= sub("walls", "stone_wall_mult", 0.5)
	return dps


# --- food and morale ---------------------------------------------------------

## Extra grain the camp drains per second: the fields are cut off (`prod_s`,
## the town's grain income per second, is cancelled) plus a share of the
## stock at investment and the garrison's mouths.
static func food_drain(food0: float, garrison: int, prod_s: float, archers: bool) -> float:
	var base: float = maxf(sub("camp", "food_drain_min_per_s", 0.6), food0 * sub("camp", "food_drain_share_per_s", 0.0065))
	base += float(garrison) * sub("camp", "food_drain_per_unit_per_s", 0.01)
	if archers:
		base *= sub("defence", "archers_food_mult", 1.4)
	return base + maxf(prod_s, 0.0)


## Garrison morale after `dt` seconds: it falls while the town starves and
## slowly recovers (up to a floor) while fed.
static func step_morale(morale: float, starving: bool, dt: float) -> float:
	if starving:
		return maxf(0.0, morale - sub("camp", "starve_morale_per_s", 0.0125) * dt)
	if morale < sub("camp", "morale_floor_fed", 0.55):
		return minf(sub("camp", "morale_floor_fed", 0.55), morale + sub("camp", "fed_morale_per_s", 0.0008) * dt)
	return morale


## Defender damage multiplier at garrison `morale` (0..1).
static func morale_damage(morale: float) -> float:
	return lerpf(sub("camp", "morale_damage_min", 0.55), 1.0, clampf(morale, 0.0, 1.0))


# --- AI judgement ---------------------------------------------------------------

static func _ai_num(key: String, personality: String, fallback: float) -> float:
	var v: Variant = (cfg().get("ai", {}) as Dictionary).get(key, fallback)
	if v is Dictionary:
		return float((v as Dictionary).get(personality, (v as Dictionary).get("player", fallback)))
	return float(v)


## "assault" or "invest" for an attacker of `personality` at power `ratio`
## against the walls; `ready` when it already has what the wall needs;
## `roll` in 0..1.
static func choose_plan(personality: String, ratio: float, ready_now: bool, roll: float) -> String:
	if ratio >= _ai_num("assault_now_ratio", personality, 2.2) and ready_now:
		return "assault"
	if ratio < _ai_num("invest_below_ratio", personality, 1.2):
		return "invest"
	return "invest" if roll < _ai_num("invest_bias", personality, 0.5) else "assault"


## True when a camp of `personality` should storm now.
static func assault_now(personality: String, ratio: float, ready_now: bool) -> bool:
	return ready_now and ratio >= _ai_num("assault_ready_ratio", personality, 1.3)


## True when a garrison at power `ratio` (garrison / camp) and `morale` should sally.
static func sally_now(ratio: float, morale: float, starving: bool) -> bool:
	if ratio >= _ai_num("sally_ratio", "", 1.0) and morale > 0.3:
		return true
	return starving and morale < 0.35 and ratio >= _ai_num("desperate_sally_ratio", "", 0.6)

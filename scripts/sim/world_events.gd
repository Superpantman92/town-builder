class_name WorldEvents
extends RefCounted
## Issue #164 world events: every few minutes a data-driven event (bandits,
## harvest festival, plague, iron vein, mercenary company, winter) with a
## timer. This class schedules and tracks them with its own seeded RNG so
## the main match RNG stays untouched; Game applies the effects.
## Tuning: data/events.json.

const PATH := "res://data/events.json"

static var _cfg: Dictionary = {}

var rng := RandomNumberGenerator.new()
var next_at: float = 0.0
## [{"id", "kind", "name", "town" (site id or ""), "started", "until", ...}]
var active: Array[Dictionary] = []
## Every event that fired: [{"t", "kind", "name", "town"}] (end screen, playtest).
var fired: Array[Dictionary] = []
var _next_id: int = 1


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Defs.load_json(PATH)
	return _cfg


static func def(kind: String) -> Dictionary:
	return (cfg().get("events", {}) as Dictionary).get(kind, {}) as Dictionary


static func kinds() -> Array[String]:
	var out: Array[String] = []
	for k: String in (cfg().get("events", {}) as Dictionary):
		out.append(k)
	return out


func reset(seed_value: int) -> void:
	rng.seed = seed_value * 7919 + 164
	active.clear()
	fired.clear()
	_next_id = 1
	next_at = float(cfg().get("first_at_s", 300))


## True when the next event is due.
func due(clock: float) -> bool:
	return clock >= next_at


func schedule_next(clock: float) -> void:
	var span: Array = cfg().get("interval_s", [180, 300])
	next_at = clock + rng.randf_range(float(span[0]), float(span[1]))


## Weighted pick of the next kind; kinds already active are skipped.
func pick_kind() -> String:
	var total: float = 0.0
	var pool: Array[String] = []
	for k: String in kinds():
		if is_active(k):
			continue
		pool.append(k)
		total += float(def(k).get("weight", 1))
	if pool.is_empty():
		return ""
	var roll: float = rng.randf() * total
	for k: String in pool:
		roll -= float(def(k).get("weight", 1))
		if roll <= 0.0:
			return k
	return pool.back()


## Starts `kind` at `town_id` and returns the active entry.
func start(kind: String, clock: float, town_id: String = "") -> Dictionary:
	var d: Dictionary = def(kind)
	var e: Dictionary = {
		"id": _next_id, "kind": kind, "name": String(d.get("name", kind)), "town": town_id,
		"started": clock, "until": clock + float(d.get("duration_s", 120)), "acc": 0.0,
	}
	_next_id += 1
	active.append(e)
	fired.append({"t": clock, "kind": kind, "name": e["name"], "town": town_id})
	return e


func is_active(kind: String) -> bool:
	return not of_kind(kind).is_empty()


func of_kind(kind: String) -> Dictionary:
	for e: Dictionary in active:
		if String(e["kind"]) == kind:
			return e
	return {}


## Removes and returns events whose timer ran out.
func expire(clock: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in active.duplicate():
		if clock >= float(e["until"]):
			active.erase(e)
			out.append(e)
	return out


## Winter march multiplier (1.0 outside winter).
func march_mult() -> float:
	return float(def("winter").get("march_mult", 1.0)) if is_active("winter") else 1.0


func counts() -> Dictionary:
	var out: Dictionary = {}
	for f: Dictionary in fired:
		out[String(f["kind"])] = int(out.get(String(f["kind"]), 0)) + 1
	return out

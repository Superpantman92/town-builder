class_name QuietSpell
extends RefCounted
## Issue #187: quiet-spell happenings. When the player has had nothing
## meaningful happen for `after_s` (no battle, raid, capture, crown change,
## key build, proposal or world event touching them), Game sends one
## player-focused happening: an advisor goal with a gold reward, a merchant
## caravan, a lord's envoy, or (after the grace period) a small bandit probe.
## This class keeps the timers, the seeded pick and the open goal; Game applies
## the effects. Tuning: data/events.json "quiet". GDD section 26.

## Last time something meaningful happened to the player.
var last_activity: float = 0.0
## Earliest time the next happening may fire.
var next_allowed: float = 0.0
var last_kind: String = ""
var rng := RandomNumberGenerator.new()
## Open advisor goal: {"kind": "train" | "build", "need", "done", "until", "reward"} or {}.
var goal: Dictionary = {}
## Every happening that fired: [{"t", "kind", "text"}].
var fired: Array[Dictionary] = []
var goals_met: int = 0
var goals_missed: int = 0


static func cfg() -> Dictionary:
	return WorldEvents.cfg().get("quiet", {}) as Dictionary


static func num(key: String, fallback: float) -> float:
	return float(cfg().get(key, fallback))


static func sub(section: String) -> Dictionary:
	return cfg().get(section, {}) as Dictionary


func reset(seed_value: int) -> void:
	rng.seed = seed_value * 104729 + 187
	last_activity = 0.0
	next_allowed = num("first_at_s", 120.0)
	last_kind = ""
	goal = {}
	fired.clear()
	goals_met = 0
	goals_missed = 0


## Something meaningful happened to the player at `clock`.
func note(clock: float) -> void:
	last_activity = maxf(last_activity, clock)


## True when the player has been quiet long enough for a happening.
func due(clock: float) -> bool:
	if cfg().is_empty() or not bool(cfg().get("enabled", true)):
		return false
	return clock >= next_allowed and clock - last_activity >= num("after_s", 150.0)


## Weighted pick, never the same kind twice in a row. `allowed` filters kinds
## Game cannot fire right now (probe in the grace period, goal already open).
func pick(allowed: Callable) -> String:
	var weights: Dictionary = cfg().get("kinds", {}) as Dictionary
	var pool: Array[String] = []
	var total: float = 0.0
	for k: String in weights:
		if k == last_kind or float(weights[k]) <= 0.0 or not bool(allowed.call(k)):
			continue
		pool.append(k)
		total += float(weights[k])
	if pool.is_empty():
		return ""
	var roll: float = rng.randf() * total
	for k: String in pool:
		roll -= float(weights[k])
		if roll <= 0.0:
			return k
	return pool.back()


## Records a fired happening and starts the cooldown.
func fire(kind: String, clock: float, text: String) -> Dictionary:
	last_kind = kind
	note(clock)
	next_allowed = clock + num("cooldown_s", 90.0)
	var e: Dictionary = {"t": clock, "kind": kind, "text": text}
	fired.append(e)
	return e


## Opens an advisor goal. `kind` "train": train `need` units; "build": finish
## `need` builds or upgrades. Returns the goal.
func open_goal(kind: String, need: int, clock: float) -> Dictionary:
	var g: Dictionary = sub("goal")
	var reward: int
	if kind == "train":
		reward = need * int(g.get("reward_gold_per_unit", 3))
	else:
		reward = int(g.get("build_reward_gold", 10))
	goal = {"kind": kind, "need": need, "done": 0, "until": clock + float(g.get("time_s", 180.0)), "reward": reward}
	return goal


## Adds progress to the open goal of `kind`. Returns the reward when this
## completes it (and clears it), else 0.
func progress(kind: String, amount: int) -> int:
	if goal.is_empty() or String(goal["kind"]) != kind:
		return 0
	goal["done"] = int(goal["done"]) + amount
	if int(goal["done"]) < int(goal["need"]):
		return 0
	var reward: int = int(goal["reward"])
	goal = {}
	goals_met += 1
	return reward


## Clears the goal when its time ran out. True when it just expired.
func expire_goal(clock: float) -> bool:
	if goal.is_empty() or clock < float(goal["until"]):
		return false
	goal = {}
	goals_missed += 1
	return true


func counts() -> Dictionary:
	var out: Dictionary = {}
	for f: Dictionary in fired:
		out[String(f["kind"])] = int(out.get(String(f["kind"]), 0)) + 1
	return out

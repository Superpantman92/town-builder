class_name AiGoal
extends RefCounted
## Base class for a utility-AI goal. A goal scores the current match state in
## [0, 1] and returns the actions it would take. Goals may be scored every
## planner tick even when another goal is active (`support` actions are the
## cheap upkeep a goal wants on every tick).

var id: String = ""
var title: String = ""
var owner: String = ""
var personality: Dictionary = {}


func configure(p_owner: String, p_personality: Dictionary) -> void:
	owner = p_owner
	personality = p_personality


## The `planner` block from data/ai.json.
static func config() -> Dictionary:
	return Defs.ai.get("planner", {}) as Dictionary


## Global goal weight x this personality's multiplier.
func weight() -> float:
	var cfg: Dictionary = config()
	var w: float = float((cfg.get("weights", {}) as Dictionary).get(id, 1.0))
	var by_lord: Dictionary = cfg.get("personality", {}) as Dictionary
	var mods: Dictionary = by_lord.get(owner, {}) as Dictionary
	if mods.is_empty():
		# The playtest player town is its own owner; use the neutral profile.
		mods = by_lord.get("player", {}) as Dictionary
	w *= float(mods.get(id, 1.0))
	return maxf(w, 0.0)


## Utility of this goal right now, always clamped to [0, 1].
func score(_state: Dictionary) -> float:
	return 0.0


## The main plan when this goal is chosen by the planner.
func plan(_state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	return out


## Cheap actions that run every planner tick regardless of the chosen goal.
func support(_state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	return out


static func scaled(raw: float, p_weight: float) -> float:
	return clampf(raw * p_weight, 0.0, 1.0)

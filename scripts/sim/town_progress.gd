class_name TownProgress
extends RefCounted
## Session milestones derived from completed buildings, deliveries, and the clock.

signal stage_changed(stage: Stage)

enum Stage { SETTLEMENT = 1, WORKSHOP, IRON, CRAFTS, TRADE, DEFENCE }

const STAGES: Dictionary[Stage, Dictionary] = {
	Stage.SETTLEMENT: {
		"recipes": [BuildingRecipe.LUMBER_YARD],
	},
	Stage.WORKSHOP: {
		"buildings": [BuildingRecipe.LUMBER_YARD],
		"recipes": [BuildingRecipe.MASONHOUSE],
		"reason": "Build a Lumber yard first",
		"toast": "New: Masonhouse",
	},
	Stage.IRON: {
		"buildings": [BuildingRecipe.MASONHOUSE],
		"slabs": 8,
		"recipes": [BuildingRecipe.REFINERY],
		"reason": "Build a Masonhouse and deliver %d %s",
		"toast": "New: Refinery and iron mining",
	},
	Stage.CRAFTS: {
		"ingots": 1,
		"recipes": [BuildingRecipe.ARTISAN, BuildingRecipe.BLACKSMITH],
		"reason": "Deliver %d iron %s",
		"toast": "New: Artisan and Blacksmith",
	},
	Stage.TRADE: {
		"buildings": [BuildingRecipe.BLACKSMITH, BuildingRecipe.ARTISAN],
		"toast": "New: Caravan and Bank of Lumbria",
	},
	Stage.DEFENCE: {
		"days_since_trade": 1,
		"recipes": [BuildingRecipe.BARRACKS],
		"reason": "Wait %d full %s after unlocking Trade",
		"toast": "New: Barracks and training dummy",
	},
}

class Snapshot:
	var finished: Dictionary[StringName, int] = {}
	var slabs_delivered: int = 0
	var ingots_delivered: int = 0
	## One at the start of day one, 1.5 at midday.
	var clock_day: float = 1.0


var stage: Stage:
	get: return _stage
## True when unlock_all() bypassed the usual milestones.
var fully_unlocked: bool:
	get: return _fully_unlocked

var _stage: Stage = Stage.SETTLEMENT
var _trade_started_at: float = INF
var _fully_unlocked: bool = false


func has_reached(milestone: Stage) -> bool:
	return stage >= milestone


func recipe_lock_reason(recipe_id: StringName) -> String:
	for milestone: Stage in STAGES:
		var rule: Dictionary = STAGES[milestone]
		if not has_reached(milestone) and recipe_id in rule.get("recipes", []):
			var reason: String = rule["reason"]
			if rule.has("slabs"):
				var slabs: int = rule["slabs"]
				return reason % [slabs, "slab" if slabs == 1 else "slabs"]
			if rule.has("ingots"):
				var ingots: int = rule["ingots"]
				return reason % [ingots, "ingot" if ingots == 1 else "ingots"]
			if rule.has("days_since_trade"):
				var days: int = rule["days_since_trade"]
				return reason % [days, "day" if days == 1 else "days"]
			return reason
	return ""


static func meets_requirements(milestone: Stage, facts: Snapshot, trade_started_at: float) -> bool:
	var rule: Dictionary = STAGES[milestone]
	var prerequisites: Array = rule.get("buildings", [])
	var building_finished: bool = prerequisites.is_empty()
	for recipe_id: StringName in prerequisites:
		if facts.finished.get(recipe_id, 0) > 0:
			building_finished = true
			break
	return building_finished \
		and facts.slabs_delivered >= int(rule.get("slabs", 0)) \
		and facts.ingots_delivered >= int(rule.get("ingots", 0)) \
		and (not rule.has("days_since_trade")
			or facts.clock_day + 1e-9 >= trade_started_at + float(rule["days_since_trade"]))


func update(facts: Snapshot) -> void:
	while _stage < Stage.DEFENCE:
		var next: Stage = (_stage + 1) as Stage
		if not meets_requirements(next, facts, _trade_started_at):
			break
		_stage = next
		if next == Stage.TRADE:
			_trade_started_at = facts.clock_day
		stage_changed.emit(_stage)


func unlock_all() -> void:
	if _stage == Stage.DEFENCE:
		return
	_fully_unlocked = true
	_stage = Stage.DEFENCE
	stage_changed.emit(_stage)

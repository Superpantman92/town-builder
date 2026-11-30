extends Node
## Loads the JSON definitions in res://data/ and exposes them by id.
## Autoloaded as `Defs`. The sim classes also call `Defs` statically through
## the autoload, so tests can rely on it being ready.

const RESOURCES_PATH := "res://data/resources.json"
const ECONOMY_PATH := "res://data/economy.json"
const UNITS_PATH := "res://data/units.json"
const MAP_PATH := "res://data/map.json"
const AI_PATH := "res://data/ai.json"
const COMBAT_PATH := "res://data/combat.json"
const COMMANDERS_PATH := "res://data/commanders.json"
const TERRAIN_PATH := "res://data/terrain.json"
const DIFFICULTY_PATH := "res://data/difficulty.json"
const RESOURCE_IDS: Array[String] = ["wood", "stone", "iron", "grain", "gold"]
const UNIT_STAT_KEYS: Array[String] = [
	"cost", "upkeep", "gold_upkeep", "hp", "armour", "damage_min", "damage_max",
	"range", "accuracy", "attack_interval", "speed", "carry", "train_time",
	"requires",
]

var resources: Dictionary = {}
## data/economy.json (Phase E1): plots, Town Hall caps, building levels, raid / repair rules.
var economy: Dictionary = {}
var start: Dictionary = {}
var buildings: Dictionary = {}
var units: Dictionary = {}
var map: Dictionary = {}
## Military tuning from units.json ("military"): training, marching, raids.
var military: Dictionary = {}
## Blacksmith research tuning from units.json ("research").
var research: Dictionary = {}
## AI personalities, diplomacy and trade tuning (data/ai.json).
var ai: Dictionary = {}
## Combat v2 tuning (data/combat.json): roles, counters, stances, reports.
var combat: Dictionary = {}
## Combat v3 (issue #161): commanders, veterancy, morale (data/commanders.json).
var commanders: Dictionary = {}
## Combat v3: battle-site terrain (data/terrain.json).
var terrain: Dictionary = {}
## Issue #167: Easy / Normal / Hard multipliers (data/difficulty.json, read via `Difficulty`).
var difficulty: Dictionary = {}
var campaign: Dictionary = {}
var building_order: Array[String] = []
var unit_order: Array[String] = []


func _init() -> void:
	reload()


func reload() -> void:
	var res_data: Dictionary = load_json(RESOURCES_PATH)
	resources.clear()
	for entry: Dictionary in res_data.get("resources", []):
		resources[entry["id"]] = entry
	economy = load_json(ECONOMY_PATH)
	start = economy.get("start", {})
	buildings.clear()
	building_order.clear()
	for entry: Dictionary in economy.get("buildings", []):
		buildings[entry["id"]] = entry
		building_order.append(entry["id"])
	units.clear()
	unit_order.clear()
	var unit_data: Dictionary = load_json(UNITS_PATH)
	# Phase E2: combat stats stay in units.json; purchase cost, grain upkeep,
	# gold wages and train time come from economy.json "units" and are merged
	# here so every caller still reads one unit dictionary.
	var unit_econ: Dictionary = economy.get("units", {})
	for entry: Dictionary in unit_data.get("units", []):
		var merged: Dictionary = entry.duplicate(true)
		if unit_econ.has(entry["id"]):
			merged.merge((unit_econ[entry["id"]] as Dictionary).duplicate(true), true)
		units[entry["id"]] = merged
		unit_order.append(entry["id"])
	military = unit_data.get("military", {})
	research = unit_data.get("research", {})
	map = load_json(MAP_PATH)
	ai = load_json(AI_PATH)
	combat = load_json(COMBAT_PATH)
	commanders = load_json(COMMANDERS_PATH)
	terrain = load_json(TERRAIN_PATH)
	difficulty = load_json(DIFFICULTY_PATH)
	campaign = load_json("res://data/campaign.json")


static func load_json(path: String) -> Dictionary:
	var json: JSON = load(path) as JSON
	if json == null:
		push_error("Defs: cannot load %s" % path)
		return {}
	var data: Variant = json.data
	if data is Dictionary:
		return data
	push_error("Defs: %s is not a JSON object" % path)
	return {}


func econ(key: String) -> Variant:
	return economy[key]


func mil(key: String) -> Variant:
	return military[key]


func diplo(key: String) -> Variant:
	return ai["diplomacy"][key]


func trade(key: String) -> Variant:
	return ai["trade"][key]


func building(id: String) -> Dictionary:
	return buildings.get(id, {})


func unit(id: String) -> Dictionary:
	return units.get(id, {})


func ids_of_kind(kind: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in building_order:
		if buildings[id]["kind"] == kind:
			out.append(id)
	return out


## Buildings that go on a plot (everything but the Town Hall and the Wall).
func plot_building_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in building_order:
		if bool(buildings[id].get("uses_plot", true)):
			out.append(id)
	return out


## Level entry {"cost", "time"} for reaching `lv` (1-based), or {}.
func level_def(id: String, lv: int) -> Dictionary:
	var levels: Array = building(id).get("levels", [])
	if lv < 1 or lv > levels.size():
		return {}
	return levels[lv - 1]


## Effect array value at level `lv` (1-based, clamped), or `fallback`.
func effect_at(id: String, key: String, lv: int, fallback: Variant = 0) -> Variant:
	var arr: Variant = (building(id).get("effects", {}) as Dictionary).get(key)
	if not (arr is Array) or (arr as Array).is_empty() or lv < 1:
		return fallback
	return arr[mini(lv, (arr as Array).size()) - 1]


## Returns a list of problems with units.json; empty when valid.
func validate_units() -> Array[String]:
	var problems: Array[String] = []
	for id: String in unit_order:
		var u: Dictionary = units[id]
		for key: String in UNIT_STAT_KEYS:
			if not u.has(key):
				problems.append("%s missing %s" % [id, key])
		if u.has("cost"):
			for r: String in ["wood", "stone", "iron", "grain"]:
				if not (u["cost"] as Dictionary).has(r):
					problems.append("%s cost missing %s" % [id, r])
			var cost: Dictionary = u["cost"]
			if not cost.has("gold"):
				problems.append("%s cost missing gold" % id)
		if u.get("damage_min", 0) > u.get("damage_max", 0):
			problems.append("%s damage_min > damage_max" % id)
		for b: String in (u.get("requires", {}) as Dictionary):
			if not buildings.has(b):
				problems.append("%s requires unknown building %s" % [id, b])
	return problems

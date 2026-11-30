class_name Campaign
extends RefCounted
## Mission rules and serializable run state. The caller supplies world facts.

const FEATURES: Array[String] = ["economy", "market", "military", "stances", "diplomacy", "crowns"]
const GOAL_TYPES: Array[String] = ["building", "bank_sold", "trained", "road_posts", "stance",
	"raids_survived", "battle_wins", "forts", "alliance", "crowns"]
const CHECK_EVERY_S := 1.0

var mission_id: String = ""
var story_skipped: bool = false
var mid_told: bool = false
var road_posts: Dictionary = {}
var bank_sold: Dictionary = {}
var stances_used: Dictionary = {}
var next_raid: int = 0
var raid_armies: Array[int] = []
var raids_survived: int = 0
var rows: Array[Dictionary] = []
var announced: Dictionary = {}
var check_at: float = CHECK_EVERY_S


static func missions() -> Array:
	return Defs.campaign.get("missions", [])


static func mission(id: String) -> Dictionary:
	for entry: Dictionary in missions():
		if String(entry["id"]) == id:
			return entry
	return {}


static func next_id(id: String) -> String:
	var entries: Array = missions()
	for i: int in entries.size() - 1:
		if String(entries[i]["id"]) == id:
			return String(entries[i + 1]["id"])
	return ""


static func building_feature(id: String) -> String:
	match String(Defs.building(id).get("kind", "")):
		"trade":
			return "market"
		"military", "intel":
			return "military"
		"diplomacy":
			return "diplomacy"
	return "economy"


func active() -> bool:
	return mission_id != ""


func definition() -> Dictionary:
	return mission(mission_id)


func allows(feature: String) -> bool:
	return not active() or (definition().get("features", []) as Array).has(feature)


static func apply_start(town: Town, start: Dictionary) -> void:
	for resource: String in (start.get("stock", {}) as Dictionary):
		var amount: float = float(start["stock"][resource])
		town.stock[resource] = int(amount) if resource == "gold" else amount
	for building: String in (start.get("buildings", {}) as Dictionary):
		town.set_level(building, int(start["buildings"][building]))
	if start.has("units"):
		town.units.clear()
		for unit: String in start["units"]:
			town.units[unit] = int(start["units"][unit])


static func goal_value(goal: Dictionary, facts: Dictionary) -> int:
	var kind: String = goal["type"]
	match kind:
		"building":
			return int(facts.get(kind, {}).get(goal["building"], 0))
		"bank_sold":
			return int(facts.get(kind, {}).get(goal["resource"], 0))
		"stance":
			return int(facts.get(kind, {}).has(goal["stance"]))
		"alliance":
			return int(facts.get(kind, []).has(goal["lord"]))
		_:
			return int(facts.get(kind, 0))


## Refreshes the checklist and returns goals checked for the first time.
## Live holdings and treaties can still fall out of the checklist.
func update(facts: Dictionary) -> Array[Dictionary]:
	var defn: Dictionary = definition()
	rows.clear()
	var newly_checked: Array[Dictionary] = []
	for group: String in ["goals", "bonus"]:
		for goal: Dictionary in defn.get(group, []):
			var target: int = int(goal["target"])
			var value: int = goal_value(goal, facts)
			var row: Dictionary = {"id": goal["id"], "text": goal["text"],
				"target": target, "value": mini(target, value), "done": value >= target,
				"bonus": group == "bonus"}
			rows.append(row)
			if bool(row["done"]) and not announced.has(row["id"]):
				announced[row["id"]] = true
				newly_checked.append(row)
	return newly_checked


func won() -> bool:
	if rows.is_empty():
		return false
	for row: Dictionary in rows:
		if not bool(row["bonus"]) and not bool(row["done"]):
			return false
	return true


func stars() -> int:
	var count: int = 0
	for row: Dictionary in rows:
		if bool(row["bonus"]) and bool(row["done"]):
			count += 1
	return count


func time_left(clock: float) -> float:
	var limit: float = float(definition().get("time_limit_s", 0))
	return maxf(0.0, limit - clock) if limit > 0.0 else -1.0

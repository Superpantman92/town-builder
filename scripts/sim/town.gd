class_name Town
extends RefCounted
## One town's state plus its build rules. Scene-independent so it can be
## unit-tested and driven by the AI later. Economy math lives in Economy.

const FIELD_LAYOUT: Array[String] = [
	"woodcutter", "woodcutter", "quarry", "quarry",
	"iron_mine", "iron_mine", "farm", "farm",
]

var id: String = ""
var display_name: String = ""
## "player", "baron", "warlord" or "merchant".
var owner: String = ""
var color: Color = Color.WHITE
var is_capital: bool = true
var stock: Dictionary = {}
## Inner building id -> level.
var levels: Dictionary = {}
## 8 outer plots: {"type": field id, "level": int, "burned": bool}.
var fields: Array[Dictionary] = []
## Entries: {"target": String, "to_level": int, "time_total": float, "time_left": float}.
var queue: Array[Dictionary] = []
## Garrison: unit id -> count.
var units: Dictionary = {}
## Blacksmith tool tiers 0..3.
var tools: Dictionary = {"axes": 0, "picks": 0, "ploughs": 0}
var desertion_timer: float = 0.0
## Training queues: building id -> Array of batches
## {"unit": String, "count": int (left), "total": int, "unit_time": float, "time_left": float, "cost": Dictionary}.
var training: Dictionary = {}
## Blacksmith tiers for "weapons" and "armour" (tools live in `tools`).
var research: Dictionary = {"weapons": 0, "armour": 0}
## At most one research at a time: {"line", "to_tier", "time_total", "time_left", "cost"}.
var research_queue: Array[Dictionary] = []
## Units out marching in armies from this town: unit id -> count.
## They still cost pop and grain upkeep.
var away: Dictionary = {}
## Extra production share (forts held by this town's owner).
var production_bonus: float = 0.0
## AI difficulty multiplier on production (Easy 0.8 / Normal 1.0 / Hard 1.25).
var production_mult: float = 1.0
## Neutral forts are Town objects with no economy.
var is_fort: bool = false
## Siege damage shown on the map: "" (intact), "gate" (broken gate) or "wall" (breach gap).
var breach: String = ""


static func create_start(p_id: String, p_name: String, p_owner: String, p_color: Color, p_capital: bool = true) -> Town:
	var t := Town.new()
	t.id = p_id
	t.display_name = p_name
	t.owner = p_owner
	t.color = p_color
	t.is_capital = p_capital
	var start: Dictionary = Defs.start
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = float(start["stock"].get(r, 0))
	for b: String in Defs.inner_building_ids():
		t.levels[b] = int(start["buildings"].get(b, 0))
	for f: String in FIELD_LAYOUT:
		t.fields.append({"type": f, "level": int(start["field_level"]), "burned": false})
	for u: String in (start["units"] as Dictionary):
		t.units[u] = int(start["units"][u])
	return t


func level(building_id: String) -> int:
	return int(levels.get(building_id, 0))


func unit_count() -> int:
	return count_units(units)


static func count_units(d: Dictionary) -> int:
	var n: int = 0
	for u: String in d:
		n += int(d[u])
	return n


static func add_units(d: Dictionary, add: Dictionary, sign_mult: int = 1) -> void:
	for u: String in add:
		var v: int = int(d.get(u, 0)) + int(add[u]) * sign_mult
		if v > 0:
			d[u] = v
		else:
			d.erase(u)


## Creates a neutral fort with a fixed garrison and wall and no economy.
static func create_fort(p_id: String, p_name: String, garrison: Dictionary, wall_level: int) -> Town:
	var t := Town.new()
	t.id = p_id
	t.display_name = p_name
	t.owner = "neutral"
	t.color = Color(0.85, 0.85, 0.8)
	t.is_capital = false
	t.is_fort = true
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = 0.0
	for b: String in Defs.inner_building_ids():
		t.levels[b] = 0
	t.levels["wall"] = wall_level
	for u: String in garrison:
		t.units[u] = int(garrison[u])
	return t


## Indices of plots of one field type.
func plots_of(field_type: String) -> Array[int]:
	var out: Array[int] = []
	for i: int in fields.size():
		if fields[i]["type"] == field_type:
			out.append(i)
	return out


# --- Build targets -------------------------------------------------------
# A target is an inner building id ("barracks") or a plot key ("field:3").

static func field_target(index: int) -> String:
	return "field:%d" % index


static func is_field_target(target: String) -> bool:
	return target.begins_with("field:")


static func field_index(target: String) -> int:
	return int(target.substr(6))


func def_of(target: String) -> Dictionary:
	if is_field_target(target):
		return Defs.building(fields[field_index(target)]["type"])
	return Defs.building(target)


func target_level(target: String) -> int:
	if is_field_target(target):
		return int(fields[field_index(target)]["level"])
	return level(target)


## Level the target will have after everything already queued completes.
func planned_level(target: String) -> int:
	var lv: int = target_level(target)
	for entry: Dictionary in queue:
		if entry["target"] == target:
			lv = maxi(lv, int(entry["to_level"]))
	return lv


func upgrade_cost(target: String) -> Dictionary:
	return Economy.level_cost(def_of(target), planned_level(target))


func upgrade_time(target: String) -> float:
	return Economy.build_time(planned_level(target), level("town_hall"))


func queue_slots() -> int:
	var slots: int = int(Defs.econ("base_queue_slots"))
	if level("town_hall") >= int(Defs.econ("extra_queue_slot_town_hall_level")):
		slots += 1
	return slots


func can_afford(cost: Dictionary) -> bool:
	for r: String in cost:
		if float(stock.get(r, 0.0)) < float(cost[r]):
			return false
	return true


## Returns "" when the upgrade can start, otherwise a short reason for the UI.
func upgrade_block_reason(target: String) -> String:
	var d: Dictionary = def_of(target)
	if d.is_empty():
		return "Unknown building"
	var next: int = planned_level(target) + 1
	if next > int(d["max_level"]):
		return "Max level"
	if is_field_target(target) and bool(fields[field_index(target)]["burned"]):
		return "Burned"
	if d["location"] == "inside" and target != "town_hall":
		var cap: int = level("town_hall") * int(Defs.econ("level_cap_per_town_hall_level"))
		if next > cap:
			return "Needs Town Hall %d" % ceili(next / float(Defs.econ("level_cap_per_town_hall_level")))
	var req: Dictionary = d["requires"]
	for b: String in req:
		if level(b) < int(req[b]):
			return "Needs %s %d" % [Defs.building(b)["name"], int(req[b])]
	if d["kind"] == "workshop":
		var need: int = int(Defs.econ("workshop_field_level_required"))
		for i: int in plots_of(d["field"]):
			if int(fields[i]["level"]) < need:
				return "Needs both %ss at L%d" % [Defs.building(d["field"])["name"], need]
	if d["location"] == "inside" and target != "houses":
		if Economy.population(self) + int(Defs.econ("pop_per_building_level")) > Economy.pop_cap(self):
			return "Needs more Houses"
	if queue.size() >= queue_slots():
		return "Build queue full"
	if not can_afford(upgrade_cost(target)):
		return "Not enough resources"
	return ""


func can_upgrade(target: String) -> bool:
	return upgrade_block_reason(target) == ""


## Deducts the cost and queues the upgrade. Returns false if blocked.
func start_upgrade(target: String) -> bool:
	if not can_upgrade(target):
		return false
	var cost: Dictionary = upgrade_cost(target)
	var time: float = upgrade_time(target)
	for r: String in cost:
		stock[r] = float(stock[r]) - float(cost[r])
	queue.append({"target": target, "to_level": planned_level(target) + 1, "time_total": time, "time_left": time, "cost": cost})
	return true


## Cancels queued build `index` and refunds its full cost. Later builds of
## the same target move down one level.
func cancel_upgrade(index: int) -> bool:
	if index < 0 or index >= queue.size():
		return false
	var entry: Dictionary = queue[index]
	var cost: Dictionary = entry.get("cost", {})
	for r: String in cost:
		stock[r] = float(stock.get(r, 0.0)) + float(cost[r])
	queue.remove_at(index)
	for e: Dictionary in queue:
		if e["target"] == entry["target"] and int(e["to_level"]) > int(entry["to_level"]):
			e["to_level"] = int(e["to_level"]) - 1
	return true


## Advances queued builds in parallel. Returns the entries that finished.
func advance_queue(dt: float) -> Array[Dictionary]:
	var done: Array[Dictionary] = []
	for entry: Dictionary in queue:
		entry["time_left"] = float(entry["time_left"]) - dt
		if float(entry["time_left"]) <= 0.0:
			done.append(entry)
	for entry: Dictionary in done:
		queue.erase(entry)
		_apply_level(entry["target"], int(entry["to_level"]))
	return done


func _apply_level(target: String, new_level: int) -> void:
	if is_field_target(target):
		fields[field_index(target)]["level"] = new_level
	else:
		levels[target] = new_level


# --- Field repair (GDD section 5) -----------------------------------------

## 50% of the cost of the plot's last upgrade (level - 1 -> level).
func repair_cost(index: int) -> Dictionary:
	var plot: Dictionary = fields[index]
	var full: Dictionary = Economy.level_cost(Defs.building(plot["type"]), maxi(int(plot["level"]) - 1, 0))
	var out: Dictionary = {}
	for r: String in full:
		out[r] = roundf(float(full[r]) * float(Defs.mil("repair_cost_share")))
	return out


func repair_field(index: int) -> bool:
	if index < 0 or index >= fields.size() or not bool(fields[index]["burned"]):
		return false
	var cost: Dictionary = repair_cost(index)
	if not can_afford(cost):
		return false
	for r: String in cost:
		stock[r] = float(stock[r]) - float(cost[r])
	fields[index]["burned"] = false
	return true

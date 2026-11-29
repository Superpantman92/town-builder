class_name Military
extends RefCounted
## Static military rules (GDD sections 3 and 4): training queues per
## building, Blacksmith research and effective combat stats. State lives on
## Town; numbers live in data/units.json.


static func training_building(unit_id: String) -> String:
	return String(Defs.unit(unit_id).get("trained_at", ""))


static func units_for(building_id: String) -> Array[String]:
	var out: Array[String] = []
	for u: String in Defs.unit_order:
		if training_building(u) == building_id:
			out.append(u)
	return out


static func queue_of(town: Town, building_id: String) -> Array:
	if not town.training.has(building_id):
		town.training[building_id] = []
	return town.training[building_id]


## Units waiting in every training queue (they reserve pop).
static func queued_units(town: Town) -> int:
	var n: int = 0
	for b: String in town.training:
		for batch: Dictionary in town.training[b]:
			n += int(batch["count"])
	return n


static func batch_cost(unit_id: String, count: int) -> Dictionary:
	var out: Dictionary = {}
	var base: Dictionary = Defs.unit(unit_id).get("cost", {})
	for r: String in base:
		if float(base[r]) > 0.0:
			out[r] = float(base[r]) * count
	return out


## "" when the unit type is unlocked in this town, else the missing requirement.
static func requirement_reason(town: Town, unit_id: String) -> String:
	var u: Dictionary = Defs.unit(unit_id)
	if u.is_empty():
		return "Unknown unit"
	var req: Dictionary = u.get("requires", {})
	for b: String in req:
		if town.level(b) < int(req[b]):
			return "Needs %s %d" % [Defs.building(b)["name"], int(req[b])]
	return ""


## Seconds for one unit: train_time x the building's `train_time_mult` at
## its level (Barracks L3: -25%).
static func unit_train_time(town: Town, unit_id: String) -> float:
	var u: Dictionary = Defs.unit(unit_id)
	var b: String = training_building(unit_id)
	return float(u["train_time"]) * maxf(float(Defs.effect_at(b, "train_time_mult", town.level(b), 1.0)), 0.1)


## "" when a batch can be queued, otherwise a short reason for the UI.
static func train_block_reason(town: Town, unit_id: String, count: int) -> String:
	var reason: String = requirement_reason(town, unit_id)
	if reason != "":
		return reason
	if count < 1 or count > int(Defs.mil("max_batch_size")):
		return "Bad batch size"
	var b: String = training_building(unit_id)
	if queue_of(town, b).size() >= int(Defs.mil("max_batches_per_queue")):
		return "Queue full"
	if float(town.stock.get("gold", 0.0)) <= 0.0:
		return "No gold"
	if not town.can_afford(batch_cost(unit_id, count)):
		return "Not enough resources"
	return ""


## Deducts the cost and queues a batch. Returns false if blocked.
static func queue_training(town: Town, unit_id: String, count: int) -> bool:
	if train_block_reason(town, unit_id, count) != "":
		return false
	var cost: Dictionary = batch_cost(unit_id, count)
	for r: String in cost:
		town.stock[r] = float(town.stock[r]) - float(cost[r])
	var t: float = unit_train_time(town, unit_id)
	queue_of(town, training_building(unit_id)).append({
		"unit": unit_id, "count": count, "total": count, "unit_time": t, "time_left": t, "cost": cost,
	})
	return true


## Cancels a queued batch and refunds what it has not trained yet.
static func cancel_training(town: Town, building_id: String, index: int) -> bool:
	var q: Array = queue_of(town, building_id)
	if index < 0 or index >= q.size():
		return false
	var batch: Dictionary = q[index]
	var share: float = float(batch["count"]) / float(batch["total"])
	for r: String in (batch["cost"] as Dictionary):
		town.stock[r] = float(town.stock.get(r, 0.0)) + float(batch["cost"][r]) * share
	q.remove_at(index)
	return true


## Advances the head batch of every queue. Returns {"unit", "count"} entries
## for units that joined the garrison this step.
static func advance_training(town: Town, dt: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b: String in town.training:
		var q: Array = town.training[b]
		var left: float = dt
		var trained: Dictionary = {}
		while not q.is_empty() and left > 0.0:
			var batch: Dictionary = q[0]
			var step: float = minf(left, float(batch["time_left"]))
			batch["time_left"] = float(batch["time_left"]) - step
			left -= step
			if float(batch["time_left"]) > 0.0:
				break
			var u: String = batch["unit"]
			town.units[u] = int(town.units.get(u, 0)) + 1
			trained[u] = int(trained.get(u, 0)) + 1
			batch["count"] = int(batch["count"]) - 1
			batch["time_left"] = float(batch["unit_time"])
			if int(batch["count"]) <= 0:
				q.remove_at(0)
		for u: String in trained:
			out.append({"unit": u, "count": int(trained[u])})
	return out


# --- Blacksmith research --------------------------------------------------

static func tier(town: Town, line: String) -> int:
	if line == "tools":
		var lo: int = 3
		for k: String in town.tools:
			lo = mini(lo, int(town.tools[k]))
		return lo
	return int(town.research.get(line, 0))


static func planned_tier(town: Town, line: String) -> int:
	var t: int = tier(town, line)
	for r: Dictionary in town.research_queue:
		if r["line"] == line:
			t = maxi(t, int(r["to_tier"]))
	return t


## Cost of researching `to_tier`: base x growth^(to_tier - 1).
static func research_cost(to_tier: int) -> Dictionary:
	var rd: Dictionary = Defs.research
	var mult: float = pow(float(rd["cost_growth"]), to_tier - 1)
	var out: Dictionary = {}
	for r: String in (rd["base_cost"] as Dictionary):
		if float(rd["base_cost"][r]) > 0.0:
			out[r] = roundf(float(rd["base_cost"][r]) * mult)
	return out


static func research_time(to_tier: int) -> float:
	var rd: Dictionary = Defs.research
	return float(rd["base_time_s"]) * pow(float(rd["time_growth"]), to_tier - 1)


static func research_block_reason(town: Town, line: String) -> String:
	var rd: Dictionary = Defs.research
	if not (rd["lines"] as Array).has(line):
		return "Unknown research"
	var next: int = planned_tier(town, line) + 1
	if next > int(rd["max_tier"]):
		return "Max tier"
	if town.level("blacksmith") < next:
		return "Needs Blacksmith %d" % next
	if not town.research_queue.is_empty():
		return "Research busy"
	if not town.can_afford(research_cost(next)):
		return "Not enough resources"
	return ""


static func start_research(town: Town, line: String) -> bool:
	if research_block_reason(town, line) != "":
		return false
	var next: int = planned_tier(town, line) + 1
	var cost: Dictionary = research_cost(next)
	for r: String in cost:
		town.stock[r] = float(town.stock[r]) - float(cost[r])
	var t: float = research_time(next)
	town.research_queue.append({"line": line, "to_tier": next, "time_total": t, "time_left": t, "cost": cost})
	return true


## Returns finished research entries.
static func advance_research(town: Town, dt: float) -> Array[Dictionary]:
	var done: Array[Dictionary] = []
	for r: Dictionary in town.research_queue:
		r["time_left"] = float(r["time_left"]) - dt
		if float(r["time_left"]) <= 0.0:
			done.append(r)
	for r: Dictionary in done:
		town.research_queue.erase(r)
		set_tier(town, r["line"], int(r["to_tier"]))
	return done


static func set_tier(town: Town, line: String, value: int) -> void:
	if line == "tools":
		for k: String in town.tools:
			town.tools[k] = value
	else:
		town.research[line] = value


# --- Combatant stats (used by the battle resolver and phase 3) -------------

## Effective stats of one unit type for a town: base + Blacksmith tiers.
## Keys: hp, armour, damage_min, damage_max, damage_avg, range, accuracy,
## attack_interval, speed, carry, upkeep, class, flags.
static func combatant_stats(unit_id: String, town: Town) -> Dictionary:
	var u: Dictionary = Defs.unit(unit_id)
	var rd: Dictionary = Defs.research
	var weapons: int = tier(town, "weapons") if town != null else 0
	var armour: int = tier(town, "armour") if town != null else 0
	var dmg_mult: float = 1.0 + float(rd["weapons_damage_per_tier"]) * weapons
	# Phase E2: while gold is at 0, wage-drawing units fight at -30% damage.
	var unpaid: bool = town != null and float(u.get("gold_upkeep", 0.0)) > 0.0 \
		and float(town.stock.get("gold", 0.0)) <= 0.0
	if unpaid:
		dmg_mult *= float(Defs.econ("gold_unpaid_damage_mult"))
	var dmin: float = float(u["damage_min"]) * dmg_mult
	var dmax: float = float(u["damage_max"]) * dmg_mult
	return {
		"hp": float(u["hp"]),
		"armour": float(u["armour"]) + float(rd["armour_per_tier"]) * armour,
		"damage_min": dmin,
		"damage_max": dmax,
		"damage_avg": (dmin + dmax) / 2.0,
		"range": float(u["range"]),
		"accuracy": float(u["accuracy"]),
		"attack_interval": float(u["attack_interval"]),
		"speed": float(u["speed"]),
		"carry": float(u["carry"]),
		"upkeep": float(u["upkeep"]),
		"gold_upkeep": float(u.get("gold_upkeep", 0.0)),
		"wages_unpaid": unpaid,
		"class": String(u.get("class", "")),
		"flags": u.get("flags", {}),
	}

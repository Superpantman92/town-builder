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
## its level (Military L3: -25%).
static func unit_train_time(town: Town, unit_id: String) -> float:
	var u: Dictionary = Defs.unit(unit_id)
	var b: String = training_building(unit_id)
	return float(u["train_time"]) * maxf(float(Defs.effect_at(b, "train_time_mult", town.level(b), 1.0)), 0.1)


## Parallel training slots for a building at its current level. Data lives in
## data/economy.json under the building's "effects.train_slots".
static func train_slots(town: Town, building_id: String) -> int:
	var lv: int = town.level(building_id)
	if lv <= 0:
		return 0
	return maxi(0, int(Defs.effect_at(building_id, "train_slots", lv, 1)))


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
	if Treasury.gold(town) <= 0:
		return "No money"
	if not town.can_afford(batch_cost(unit_id, count)):
		return "Not enough resources"
	return ""


## Deducts the cost and queues a batch. Every unit starts on its own timer as
## soon as a training slot is free. `spawn_to` is recorded now: "garrison" or a
## formed army id ("" = auto).
static func queue_training(town: Town, unit_id: String, count: int, spawn_to: String = "") -> bool:
	if train_block_reason(town, unit_id, count) != "":
		return false
	var cost: Dictionary = batch_cost(unit_id, count)
	town._pay(cost)
	var t: float = unit_train_time(town, unit_id)
	var timers: Array[float] = []
	timers.resize(count)
	timers.fill(-1.0)
	queue_of(town, training_building(unit_id)).append({
		"unit": unit_id, "count": count, "total": count, "unit_time": t, "time_left": t,
		"timers": timers, "spawn_to": spawn_to, "cost": cost,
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
		town.credit(r, float(batch["cost"][r]) * share)
	q.remove_at(index)
	return true


## Starts waiting units until every free slot is busy.
static func _start_waiting(q: Array, slots: int) -> void:
	var active: int = 0
	for batch: Dictionary in q:
		for timer: float in (batch["timers"] as Array):
			if float(timer) > 0.0:
				active += 1
	if active >= slots:
		return
	for batch: Dictionary in q:
		var timers: Array = batch["timers"]
		for i: int in timers.size():
			if float(timers[i]) <= 0.0:
				timers[i] = float(batch["unit_time"])
				active += 1
				if active >= slots:
					return


static func _advance_timers(q: Array, step: float) -> void:
	for batch: Dictionary in q:
		var timers: Array = batch["timers"]
		for i: int in timers.size():
			if float(timers[i]) > 0.0:
				timers[i] = maxf(float(timers[i]) - step, 0.0)


## Next completion for display (waiting batches show one full train time).
static func _refresh_batch_time(batch: Dictionary) -> void:
	var next_t: float = INF
	for timer: float in (batch["timers"] as Array):
		if float(timer) > 0.0:
			next_t = minf(next_t, float(timer))
	batch["time_left"] = float(batch["unit_time"]) if next_t == INF else next_t


## Advances every active unit on its own timer, starting waiting units as slots
## free. Returns {"unit", "count", "spawn_to"} entries for finished units.
static func advance_training(town: Town, dt: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b: String in town.training:
		var q: Array = town.training[b]
		if q.is_empty():
			continue
		var slots: int = train_slots(town, b)
		if slots <= 0:
			continue
		var left: float = dt
		var entries: Array[Dictionary] = []
		var by_key: Dictionary = {}
		while left > 0.0:
			_start_waiting(q, slots)
			var next_t: float = INF
			for batch: Dictionary in q:
				for timer: float in (batch["timers"] as Array):
					if float(timer) > 0.0:
						next_t = minf(next_t, float(timer))
			if next_t == INF:
				break
			var step: float = minf(left, next_t)
			_advance_timers(q, step)
			left -= step
			if step + 0.000001 < next_t:
				break
			for batch: Dictionary in q.duplicate():
				var u: String = batch["unit"]
				var spawn: String = String(batch.get("spawn_to", ""))
				var timers: Array = batch["timers"]
				var finished: int = 0
				var i: int = timers.size() - 1
				while i >= 0:
					if float(timers[i]) >= 0.0 and float(timers[i]) <= 0.000001:
						timers.remove_at(i)
						finished += 1
					i -= 1
				if finished <= 0:
					continue
				town.units[u] = int(town.units.get(u, 0)) + finished
				batch["count"] = int(batch["count"]) - finished
				var key: String = u + "\u0001" + spawn
				if by_key.has(key):
					var at: int = int(by_key[key])
					entries[at]["count"] = int(entries[at]["count"]) + finished
				else:
					by_key[key] = entries.size()
					entries.append({"unit": u, "count": finished, "spawn_to": spawn})
				if int(batch["count"]) <= 0:
					q.erase(batch)
			if q.is_empty():
				break
		for batch: Dictionary in q:
			_refresh_batch_time(batch)
		for entry: Dictionary in entries:
			out.append(entry)
	return out


# --- Blacksmith research --------------------------------------------------

## Display name of a Blacksmith line or a Watchtower intel research.
static func research_name(line: String) -> String:
	if Intel.is_research(line):
		return String(Intel.research_def(line)["name"])
	return String(Defs.research["names"].get(line, line))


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
	town._pay(cost)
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

## Data-driven Wall defender bonus at `level` (0.15 / 0.30 / 0.50 / 0.75 / 1.00).
static func wall_defence_bonus(level: int) -> float:
	if level <= 0:
		return 0.0
	var arr: Array = (Defs.building("wall").get("effects", {}) as Dictionary).get("defender_bonus", [])
	if arr.is_empty():
		return 0.0
	return float(arr[clampi(level, 1, arr.size()) - 1])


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
		and Treasury.gold(town) <= 0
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

class_name Economy
extends RefCounted
## Static economy formulas (GDD section 2 and 3). Rates are per minute.

const PRODUCED: Array[String] = ["wood", "stone", "iron", "grain"]
const TOOL_FOR: Dictionary = {"wood": "axes", "stone": "picks", "iron": "picks", "grain": "ploughs"}


static func field_rate(field_level: int, burned: bool = false) -> float:
	if burned or field_level <= 0:
		return 0.0
	return float(Defs.econ("field_base_per_min")) * pow(float(Defs.econ("field_growth")), field_level - 1)


## min(level x average of its fields, sum of its fields).
static func workshop_rate(workshop_level: int, field_rates: Array[float]) -> float:
	if workshop_level <= 0 or field_rates.is_empty():
		return 0.0
	var total: float = 0.0
	for r: float in field_rates:
		total += r
	var avg: float = total / field_rates.size()
	return minf(workshop_level * avg, total)


static func tool_multiplier(town: Town, resource: String) -> float:
	var tier: int = clampi(int(town.tools.get(TOOL_FOR.get(resource, ""), 0)), 0, 3)
	var bonus: Array = Defs.econ("tool_bonus_per_tier")
	return 1.0 + float(bonus[tier])


static func field_rates_for(town: Town, resource: String) -> Array[float]:
	var out: Array[float] = []
	for plot: Dictionary in town.fields:
		if Defs.building(plot["type"])["resource"] == resource:
			out.append(field_rate(int(plot["level"]), bool(plot["burned"])))
	return out


static func workshop_for(resource: String) -> String:
	for w: String in Defs.ids_of_kind("workshop"):
		if Defs.building(w)["resource"] == resource:
			return w
	return ""


## Gross production of wood/stone/iron/grain per minute, tools included.
static func production(town: Town) -> Dictionary:
	var out: Dictionary = {}
	for r: String in PRODUCED:
		var rates: Array[float] = field_rates_for(town, r)
		var outer: float = 0.0
		for v: float in rates:
			outer += v
		var inner: float = workshop_rate(town.level(workshop_for(r)), rates)
		out[r] = (outer + inner) * tool_multiplier(town, r) * (1.0 + town.production_bonus) * town.production_mult
	return out


static func upkeep(town: Town) -> float:
	var total: float = 0.0
	for d: Dictionary in [town.units, town.away]:
		for u: String in d:
			total += float(Defs.unit(u).get("upkeep", 0)) * int(d[u])
	return total


static func population(town: Town) -> int:
	var lv: int = 0
	for b: String in town.levels:
		lv += int(town.levels[b])
	return lv * int(Defs.econ("pop_per_building_level")) + (town.unit_count() + Town.count_units(town.away)) * int(Defs.econ("pop_per_unit"))


static func pop_cap(town: Town) -> int:
	return town.level("houses") * int(Defs.econ("pop_cap_per_house_level"))


static func taxes(town: Town, grain_net: float) -> float:
	var gold: float = population(town) / 10.0 * float(Defs.econ("gold_per_10_pop_per_min"))
	if grain_net > 0.0:
		gold *= float(Defs.econ("tax_grain_surplus_mult"))
	return gold


## Net change per minute for every resource (grain minus upkeep, gold = taxes).
static func net_rates(town: Town) -> Dictionary:
	var out: Dictionary = production(town)
	out["grain"] = float(out["grain"]) - upkeep(town)
	out["gold"] = taxes(town, out["grain"])
	return out


static func storage_cap(store_level: int) -> float:
	return float(Defs.econ("storage_base")) * pow(float(Defs.econ("storage_growth")), store_level)


static func cap(town: Town, resource: String) -> float:
	var store: String = Defs.resources[resource]["capped_by"]
	if store == "":
		return INF
	return storage_cap(town.level(store))


static func level_cost(def: Dictionary, current_level: int) -> Dictionary:
	var out: Dictionary = {}
	var mult: float = pow(float(Defs.econ("cost_growth")), current_level)
	var base: Dictionary = def.get("base_cost", {})
	for r: String in base:
		if float(base[r]) > 0.0:
			out[r] = roundf(float(base[r]) * mult)
	return out


## Seconds to go from current_level to current_level + 1.
static func build_time(current_level: int, town_hall_level: int) -> float:
	var t: float = float(Defs.econ("build_time_base_s")) * pow(float(Defs.econ("build_time_growth")), current_level)
	return t / (1.0 + float(Defs.econ("town_hall_build_speed_per_level")) * town_hall_level)


## Advances stock by dt seconds, clamps to caps and handles desertion.
## Returns the ids of units that deserted.
static func tick(town: Town, dt: float, rng: RandomNumberGenerator) -> Array[String]:
	var net: Dictionary = net_rates(town)
	for r: String in Defs.RESOURCE_IDS:
		var v: float = float(town.stock.get(r, 0.0)) + float(net[r]) * dt / 60.0
		town.stock[r] = clampf(v, 0.0, cap(town, r))
	var deserted: Array[String] = []
	if float(town.stock["grain"]) <= 0.0 and float(net["grain"]) < 0.0 and town.unit_count() > 0:
		town.desertion_timer += dt
		var interval: float = float(Defs.econ("desertion_interval_s"))
		while town.desertion_timer >= interval and town.unit_count() > 0:
			town.desertion_timer -= interval
			deserted.append(_desert_one(town, rng))
	else:
		town.desertion_timer = 0.0
	return deserted


static func _desert_one(town: Town, rng: RandomNumberGenerator) -> String:
	var pick: int = rng.randi_range(0, town.unit_count() - 1)
	for u: String in town.units:
		pick -= int(town.units[u])
		if pick < 0:
			town.units[u] = int(town.units[u]) - 1
			if int(town.units[u]) <= 0:
				town.units.erase(u)
			return u
	return ""

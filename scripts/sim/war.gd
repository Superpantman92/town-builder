class_name War
extends RefCounted
## Static raid and capture consequences (GDD section 5). Pure logic so the
## AI and the phase 3 battle scene can reuse it.

const LOOTABLE: Array[String] = ["wood", "stone", "iron", "grain"]


## Share of stock a raid can reach (the Hideout protects 15%).
static func lootable_share(town: Town) -> float:
	return 1.0 - (float(Defs.mil("hideout_share")) if town.level("hideout") > 0 else 0.0)


## Takes loot out of `town` and returns it: gold first (max 25% of the
## treasury), then resources in proportion, all within `carry`.
static func take_loot(town: Town, carry: float) -> Dictionary:
	var loot: Dictionary = {}
	var left: float = maxf(carry, 0.0)
	var gold: float = floorf(minf(float(town.stock.get("gold", 0.0)) * float(Defs.mil("raid_gold_share")), left))
	if gold > 0.0:
		loot["gold"] = gold
		town.stock["gold"] = float(town.stock["gold"]) - gold
		left -= gold
	var share: float = lootable_share(town)
	var avail: Dictionary = {}
	var total: float = 0.0
	for r: String in LOOTABLE:
		avail[r] = floorf(float(town.stock.get(r, 0.0)) * share)
		total += float(avail[r])
	if total <= 0.0 or left <= 0.0:
		return loot
	var frac: float = minf(left / total, 1.0)
	for r: String in LOOTABLE:
		var take: float = floorf(float(avail[r]) * frac)
		if take > 0.0:
			loot[r] = take
			town.stock[r] = float(town.stock[r]) - take
	return loot


## Burns up to `count` of the highest-level unburned plots. Returns indices.
static func burn_fields(town: Town, count: int) -> Array[int]:
	var order: Array[int] = []
	for i: int in town.fields.size():
		if not bool(town.fields[i]["burned"]):
			order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return int(town.fields[a]["level"]) > int(town.fields[b]["level"]))
	var burned: Array[int] = []
	for i: int in order.slice(0, count):
		town.fields[i]["burned"] = true
		burned.append(i)
	return burned


static func can_capture(survivors: Dictionary) -> bool:
	return Town.count_units(survivors) >= int(Defs.mil("capture_min_units"))


## Hands the town to its new owner: every building -1 level, stock halved,
## queues cleared, survivors become the garrison. Old-owner away units stop
## counting at once; `production_mult` follows the new owner's difficulty.
static func apply_capture(town: Town, new_owner: String, new_color: Color, garrison: Dictionary,
		production_mult: float = 1.0) -> void:
	town.owner = new_owner
	town.color = new_color
	town.units = garrison.duplicate()
	town.away = {}
	town.production_mult = production_mult
	town.queue.clear()
	town.training.clear()
	town.research_queue.clear()
	if town.is_fort:
		return
	for b: String in town.levels:
		var min_lv: int = int(Defs.building(b).get("min_level", 0))
		town.levels[b] = maxi(int(town.levels[b]) - 1, min_lv)
	for plot: Dictionary in town.fields:
		var min_lv: int = int(Defs.building(plot["type"]).get("min_level", 1))
		plot["level"] = maxi(int(plot["level"]) - 1, min_lv)
	for r: String in town.stock:
		town.stock[r] = floorf(float(town.stock[r]) / 2.0)

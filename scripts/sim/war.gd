class_name War
extends RefCounted
## Static raid and capture consequences (GDD section 5). Pure logic so the
## AI and the phase 3 battle scene can reuse it.

const LOOTABLE: Array[String] = ["wood", "stone", "iron", "grain"]


## Share of stock a raid can reach (a Storehouse L2+ is the Hideout: 15% safe).
static func lootable_share(town: Town) -> float:
	return 1.0 - (float(Defs.econ("hideout_share")) if Economy.has_hideout(town) else 0.0)


## Takes loot out of `town` and returns it: gold first (max 25% of the
## treasury), then resources in proportion, all within `carry`.
static func take_loot(town: Town, carry: float) -> Dictionary:
	var loot: Dictionary = {}
	var left: float = maxf(carry, 0.0)
	var gold: float = floorf(minf(float(Treasury.total_silver(town)) * float(Defs.mil("raid_gold_share")), left))
	if gold > 0.0:
		var taken: int = Treasury.take(town, int(gold))
		if taken > 0:
			loot["gold"] = taken
			left -= float(taken)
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


## Burns up to `count` of the highest-level unburned OUTSIDE buildings
## (inside buildings are safe until a capture). Returns plot indices.
static func burn_fields(town: Town, count: int) -> Array[int]:
	var order: Array[int] = []
	for i: int in town.outside_plots():
		if town.plots[i]["building"] != "" and int(town.plots[i]["level"]) > 0 and not bool(town.plots[i]["burned"]):
			order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return int(town.plots[a]["level"]) > int(town.plots[b]["level"]))
	var burned: Array[int] = []
	for i: int in order.slice(0, count):
		town.plots[i]["burned"] = true
		burned.append(i)
	return burned


static func can_capture(survivors: Dictionary) -> bool:
	return Town.count_units(survivors) >= int(Defs.mil("capture_min_units"))


## Hands the town to its new owner: every building -1 level (down to L1;
## a Wall at 0 stays 0), unfinished buildings are lost, stock halved, queues
## cleared, survivors become the garrison. Old-owner away units stop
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
	var loss: int = int(Defs.econ("capture_level_loss"))
	var floor_lv: int = int(Defs.econ("capture_min_level"))
	for b: String in town.levels:
		var lv: int = int(town.levels[b])
		if lv > 0:
			town.levels[b] = maxi(lv - loss, mini(floor_lv, lv))
	for i: int in town.plots.size():
		var plot: Dictionary = town.plots[i]
		if plot["building"] == "":
			continue
		if int(plot["level"]) <= 0:
			town.clear_plot(i)
			continue
		plot["level"] = maxi(int(plot["level"]) - loss, floor_lv)
	for r: String in town.stock:
		if r == "gold":
			town.stock[r] = int(town.stock[r]) / 2
		elif r == "silver":
			town.stock[r] = clampi(int(town.stock[r]) / 2, 0, Treasury.silver_cap())
		else:
			town.stock[r] = floorf(float(town.stock[r]) / 2.0)

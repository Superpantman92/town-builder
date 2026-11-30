class_name Economy
extends RefCounted
## Static economy formulas (docs/REDESIGN_ECONOMY_SLOTS.md sections 1-2).
## Rates are per minute at 1x; numbers live in data/economy.json.
##
## Nothing produces until its building exists and the Town Hall itself
## produces nothing. Production and economic buildings make their output by
## level, +25% on an outside plot, 0 while burned. The only flat income is
## the Town Hall's taxes (0 / 1 / 2 gold per minute).

const PRODUCED: Array[String] = ["wood", "stone", "iron", "grain"]
const TOOL_FOR: Dictionary = {"wood": "axes", "stone": "picks", "iron": "picks", "grain": "ploughs"}


## True for buildings with an "output" table (production and economic).
static func is_producer(building_id: String) -> bool:
	return not (Defs.building(building_id).get("output", {}) as Dictionary).is_empty()


## Base output per minute of `building_id` at `lv` (no bonuses).
static func base_output(building_id: String, lv: int) -> Dictionary:
	var out: Dictionary = {}
	var table: Dictionary = Defs.building(building_id).get("output", {})
	if lv < 1:
		return out
	for r: String in table:
		var arr: Array = table[r]
		if not arr.is_empty():
			out[r] = float(arr[mini(lv, arr.size()) - 1])
	return out


## Output per minute of plot `index`: base by level, +25% outside, 0 when burned or empty.
static func plot_output(town: Town, index: int) -> Dictionary:
	var p: Dictionary = town.plots[index]
	if p["building"] == "" or bool(p["burned"]) or int(p["level"]) < 1:
		return {}
	var out: Dictionary = base_output(p["building"], int(p["level"]))
	if not bool(p["inside"]):
		var mult: float = 1.0 + float(Defs.econ("outside_bonus"))
		for r: String in out:
			out[r] = float(out[r]) * mult
	return out


static func tool_multiplier(town: Town, resource: String) -> float:
	if not TOOL_FOR.has(resource):
		return 1.0
	var tier: int = clampi(int(town.tools.get(TOOL_FOR[resource], 0)), 0, 3)
	var bonus: Array = Defs.econ("tool_bonus_per_tier")
	return 1.0 + float(bonus[tier])


## Gross production per minute of wood/stone/iron/grain and gold from
## buildings, tools, fort / difficulty bonuses and the population bonus
## included (no taxes).
static func production(town: Town) -> Dictionary:
	return _production(town, population_bonus(town))


## Production with `pop_bonus` as the population share (wood/stone/iron/grain only).
static func _production(town: Town, pop_bonus: float) -> Dictionary:
	var out: Dictionary = {}
	for r: String in PRODUCED:
		out[r] = 0.0
	out["gold"] = 0.0
	for i: int in town.plots.size():
		var o: Dictionary = plot_output(town, i)
		for r: String in o:
			out[r] = float(out.get(r, 0.0)) + float(o[r])
	# Fort bonus and difficulty first; the population workforce stacks on top.
	var mult: float = (1.0 + town.production_bonus) * town.production_mult
	for r: String in out:
		var pop_mult: float = (1.0 + pop_bonus) if PRODUCED.has(r) else 1.0
		out[r] = float(out[r]) * mult * pop_mult * tool_multiplier(town, r) * float(town.life_mult.get(r, 1.0))
	return out


# --- Population (Build Population, issue #144) ----------------------------------

static func _pop_value(key: String) -> float:
	return float((Defs.econ("population") as Dictionary).get(key, 0.0))


## Full civilian grain demand per minute (rises with population).
static func civilian_upkeep(town: Town) -> float:
	if town.is_fort:
		return 0.0
	return _pop_value("grain_upkeep_per_min") * town.population


## Production bonus the citizens give when fully fed (0.02 each: 10 = +20%).
static func population_bonus_full(town: Town) -> float:
	if town.is_fort:
		return 0.0
	return _pop_value("bonus_per_pop") * town.population


## Share (0..1) of civilian food that is covered. It is 1 while the granary
## holds grain. With the granary empty, units eat first and the citizens get
## what is left. The bonus also lifts grain output, so the share is solved as
## the point where grain in equals grain eaten.
static func food_share(town: Town) -> float:
	var c: float = civilian_upkeep(town)
	if c <= 0.0 or float(town.stock.get("grain", 0.0)) > 0.0:
		return 1.0
	var b: float = float(_production(town, 0.0)["grain"])
	var u: float = upkeep(town)
	var net_zero: float = b - u
	var net_full: float = b * (1.0 + population_bonus_full(town)) - u - c
	if net_full >= 0.0:
		return 1.0
	if net_zero <= 0.0:
		return 0.0
	return clampf(net_zero / (net_zero - net_full), 0.0, 1.0)


## Production bonus actually applied: the full bonus times the food share.
static func population_bonus(town: Town) -> float:
	var full: float = population_bonus_full(town)
	if full <= 0.0:
		return 0.0
	return full * food_share(town)


## Grain the citizens actually eat per minute (less than civilian_upkeep when short).
static func civilian_eaten(town: Town) -> float:
	return civilian_upkeep(town) * food_share(town)


static func upkeep(town: Town) -> float:
	var total: float = 0.0
	for d: Dictionary in [town.units, town.away]:
		for u: String in d:
			total += float(Defs.unit(u).get("upkeep", 0)) * int(d[u])
	return total


## Gold wages per minute for the garrison and units away (Phase E2). Skilled
## and siege units draw wages; cheap units cost only grain upkeep.
static func gold_upkeep(town: Town) -> float:
	var total: float = 0.0
	for d: Dictionary in [town.units, town.away]:
		for u: String in d:
			total += float(Defs.unit(u).get("gold_upkeep", 0)) * int(d[u])
	return total


## True while gold is at 0 and at least one unit is owed wages. These units
## fight at reduced damage and no new units train until gold comes in.
static func wages_unpaid(town: Town) -> bool:
	return Treasury.gold(town) <= 0 and gold_upkeep(town) > 0.0


## Flat Town Hall taxes, gold per minute.
static func taxes(town: Town) -> float:
	if town.is_fort:
		return 0.0
	return float(Defs.effect_at("town_hall", "taxes_gold_per_min", town.level("town_hall"), 0.0))


## Net change per minute for every resource (grain minus unit and civilian
## upkeep, gold plus taxes minus gold wages).
static func net_rates(town: Town) -> Dictionary:
	var share: float = food_share(town)
	var out: Dictionary = _production(town, population_bonus_full(town) * share)
	out["grain"] = float(out["grain"]) - upkeep(town) - civilian_upkeep(town) * share
	if share < 1.0:
		# Short citizens eat every spare grain: never a float speck of surplus
		# that would refill the granary and flip the share back to 1.
		out["grain"] = minf(float(out["grain"]), 0.0)
	out["gold"] = float(out["gold"]) + taxes(town) - gold_upkeep(town)
	return out


## Storage cap per resource: Town Hall cap plus the Storehouse bonus.
static func storage_cap(town: Town) -> float:
	var base: float = float(Defs.effect_at("town_hall", "storage_cap", maxi(town.level("town_hall"), 1), 0.0))
	return base + float(Defs.effect_at("storehouse", "storage_bonus", town.level("storehouse"), 0.0))


static func cap(town: Town, resource: String) -> float:
	if String(Defs.resources[resource].get("capped_by", "")) == "":
		return INF
	return storage_cap(town)


## Total time a burned tile is offline (smoulder + repair), derived from the
## defender's NEXT Town Hall level so it follows the building data. At the
## max Town Hall level it uses the max level's build time. Game seconds at
## 1x; the world clock applies the game-speed multiplier like every timer.
static func raid_downtime_s(town: Town) -> float:
	if town == null:
		return 0.0
	var cfg: Dictionary = Defs.econ("raid_downtime")
	if String(cfg.get("match", "town_hall_next_level")) != "town_hall_next_level":
		return 0.0
	var levels: Array = Defs.building("town_hall").get("levels", [])
	if levels.is_empty():
		return 0.0
	var current: int = maxi(int(town.level("town_hall")), 1)
	var next: int = mini(current + 1, levels.size())
	var build_time: float = float((levels[next - 1] as Dictionary).get("time", 0.0))
	return maxf(0.0, build_time * float(cfg.get("mult", 1.0)))


## First part of the downtime: the tile smoulders and no repair may start.
static func raid_smoulder_s(town: Town) -> float:
	var share: float = clampf(float((Defs.econ("raid_downtime") as Dictionary).get("smoulder_share", 0.0)), 0.0, 1.0)
	return raid_downtime_s(town) * share


## Remaining downtime once the smoulder ends: the repair job's duration.
static func raid_repair_s(town: Town) -> float:
	return maxf(0.0, raid_downtime_s(town) - raid_smoulder_s(town))


## True when the Storehouse is high enough to work as the Hideout.
static func has_hideout(town: Town) -> bool:
	var from: int = int((Defs.building("storehouse").get("effects", {}) as Dictionary).get("hideout_from_level", 99))
	return town.level("storehouse") >= from


## Advances stock by dt seconds, clamps to caps, settles pending trade
## refunds and handles grain / gold desertion. Returns the ids of units that
## deserted.
static func tick(town: Town, dt: float, rng: RandomNumberGenerator) -> Array[String]:
	var share: float = food_share(town)
	var net: Dictionary = net_rates(town)
	# Units eat before citizens, so desertion only looks at unit upkeep.
	var unit_net_grain: float = float(net["grain"]) + civilian_upkeep(town) * share
	for r: String in Defs.RESOURCE_IDS:
		if r == "gold":
			continue
		var v: float = float(town.stock.get(r, 0.0)) + float(net.get(r, 0.0)) * dt / 60.0
		town.stock[r] = clampf(v, 0.0, cap(town, r))
	_tick_treasury(town, float(net.get("gold", 0.0)) * dt / 60.0)
	_flush_pending_refunds(town)
	var deserted: Array[String] = []
	# Citizens short of food: the bonus has already dropped with the share.
	# While the shortage lasts, one citizen starves every starve_interval_s.
	if town.population > 0 and share < 1.0:
		town.starve_timer += dt
		var starve_every: float = maxf(_pop_value("starve_interval_s"), 1.0)
		while town.starve_timer >= starve_every and town.population > 0:
			town.starve_timer -= starve_every
			town.population -= 1
	else:
		town.starve_timer = 0.0
	# Grain shortfall: one unit every interval, cheapest first.
	if float(town.stock["grain"]) <= 0.0 and unit_net_grain < 0.0 and town.unit_count() > 0:
		town.desertion_timer += dt
		var interval: float = float(Defs.econ("desertion_interval_s"))
		while town.desertion_timer >= interval and town.unit_count() > 0:
			town.desertion_timer -= interval
			var gone: String = _desert_one(town, false)
			if gone == "":
				break
			town.grain_desertions += 1
			deserted.append(gone)
	else:
		town.desertion_timer = 0.0
	# Gold shortfall: after the grace period, wage-drawing units leave one
	# every interval. Unpaid units also fight at reduced damage (Military).
	if wages_unpaid(town) and _wage_unit_count(town) > 0:
		town.gold_unpaid_timer += dt
		var grace: float = float(Defs.econ("gold_unpaid_grace_s"))
		var wage_interval: float = float(Defs.econ("gold_desertion_interval_s"))
		while town.gold_unpaid_timer >= grace and _wage_unit_count(town) > 0:
			var unpaid_deserter: String = _desert_one(town, true)
			if unpaid_deserter == "":
				break
			town.gold_desertions += 1
			deserted.append(unpaid_deserter)
			town.gold_unpaid_timer -= wage_interval
	else:
		town.gold_unpaid_timer = 0.0
	return deserted


## The treasury holds whole gold only. Fractional income accrues on the town
## and is credited once it crosses 1g; a fractional charge likewise waits for
## the next whole gold. If the treasury is empty the unpaid remainder is
## dropped (wages are already handled by wages_unpaid / desertion). Each whole
## credit/debit goes through Treasury.
static func _tick_treasury(town: Town, delta: float) -> void:
	town.gold_remainder += delta
	var whole: int = 0
	if town.gold_remainder >= 1.0:
		whole = int(floorf(town.gold_remainder))
	elif town.gold_remainder <= -1.0:
		whole = -int(floorf(-town.gold_remainder))
	if whole == 0:
		return
	town.gold_remainder -= float(whole)
	if whole > 0:
		Treasury.add(town, whole)
	else:
		var paid: int = Treasury.take(town, -whole)
		if paid < -whole:
			town.gold_remainder = 0.0


## Credits pending trade refunds back into stock as room appears.
static func _flush_pending_refunds(town: Town) -> void:
	if town.pending_refunds.is_empty():
		return
	for r: String in town.pending_refunds.keys():
		var amount: float = float(town.pending_refunds[r])
		if amount <= 0.0:
			town.pending_refunds.erase(r)
			continue
		var max_v: float = cap(town, r)
		var room: float = INF if is_inf(max_v) else maxf(0.0, max_v - float(town.stock.get(r, 0.0)))
		var credit: float = minf(amount, room)
		if credit > 0.0:
			town.stock[r] = float(town.stock.get(r, 0.0)) + credit
			amount -= credit
		if amount <= 0.000001:
			town.pending_refunds.erase(r)
		else:
			town.pending_refunds[r] = amount


static func _wage_unit_count(town: Town) -> int:
	var n: int = 0
	for u: String in town.units:
		if float(Defs.unit(u).get("gold_upkeep", 0.0)) > 0.0:
			n += int(town.units[u])
	return n


## Cheapest unit in the garrison (by total listed cost). `wage_only` limits
## the pick to units that draw gold wages.
static func _desert_one(town: Town, wage_only: bool) -> String:
	var pick: String = ""
	var pick_value: float = INF
	for u: String in Defs.unit_order:
		if int(town.units.get(u, 0)) <= 0:
			continue
		var d: Dictionary = Defs.unit(u)
		if wage_only and float(d.get("gold_upkeep", 0.0)) <= 0.0:
			continue
		var cost: Dictionary = d.get("cost", {})
		var value: float = float(Treasury.cost_gold(cost))
		for r: String in ["wood", "stone", "iron", "grain"]:
			value += float(cost.get(r, 0.0))
		if value < pick_value:
			pick_value = value
			pick = u
	if pick == "":
		return ""
	town.units[pick] = int(town.units[pick]) - 1
	if int(town.units[pick]) <= 0:
		town.units.erase(pick)
	return pick

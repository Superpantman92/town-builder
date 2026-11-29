class_name Outskirts
extends RefCounted
## The outskirts ring outside a town's walls with its 10 outside plots
## (docs/REDESIGN_ARMIES_UI.md 1.5): field positions on the map, which
## fields raiders go for, and what one looted field yields. Pure logic.

## Gap (radians) around the gate where no field is placed.
const GATE_GAP := 1.2


static func inner_radius() -> float:
	return float(Defs.mil("outskirts_inner"))


static func outer_radius() -> float:
	return float(Defs.mil("outskirts_outer"))


## Yaw of a site's visual: its gate (+Z) faces the map centre.
static func site_yaw(pos: Vector3) -> float:
	if pos.length() <= 0.1:
		return 0.0
	return atan2(-pos.x, -pos.z)


## Angle around the ring, skipping a gap centred on the gate (+Z).
static func ring_angle(i: int, count: int, gap: float = GATE_GAP) -> float:
	var span: float = TAU - gap
	return gap / 2.0 + span * (float(i) + 0.5) / float(count)


## World position of plot `index` of the town at `town_pos` (outside plots
## sit on the field ring; inside plots return the town centre).
static func field_position(town_pos: Vector3, town: Town, index: int) -> Vector3:
	var outside: Array[int] = town.outside_plots()
	var k: int = outside.find(index)
	if k < 0:
		return town_pos
	var a: float = ring_angle(k, outside.size()) + site_yaw(town_pos)
	var r: float = float(Defs.mil("field_ring"))
	return town_pos + Vector3(sin(a) * r, 0.0, cos(a) * r)


## True when `p` lies in the outskirts ring of the town at `town_pos`.
static func in_ring(town_pos: Vector3, p: Vector3) -> bool:
	return _flat(town_pos).distance_to(_flat(p)) <= outer_radius()


## True when `p` is in the inner 0-20 m of the outskirts (wall archers' reach).
static func in_archer_reach(town_pos: Vector3, p: Vector3) -> bool:
	var d: float = _flat(town_pos).distance_to(_flat(p)) - inner_radius()
	return d <= float(Defs.mil("wall_archer_reach"))


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## Main resource the building on plot `index` makes ("" for none).
static func field_resource(town: Town, index: int) -> String:
	var b: String = town.plots[index]["building"]
	for r: String in (Defs.building(b).get("output", {}) as Dictionary):
		if r != "gold":
			return r
	return ""


## Built outside plots: what raiders can reach.
static func raidable_plots(town: Town) -> Array[int]:
	var out: Array[int] = []
	for i: int in town.outside_plots():
		if town.plots[i]["building"] != "" and int(town.plots[i]["level"]) > 0:
			out.append(i)
	return out


## What raiding plot `index` would take now (no carry limit): its share of
## the stock of its resource (by level among raidable plots of that
## resource, Hideout share protected), plus a third of the raidable gold.
static func field_share(town: Town, index: int) -> Dictionary:
	var res: String = field_resource(town, index)
	var out: Dictionary = {}
	if res != "":
		var total_lv: int = 0
		for i: int in raidable_plots(town):
			if field_resource(town, i) == res:
				total_lv += maxi(int(town.plots[i]["level"]), 1)
		var mine: float = float(maxi(int(town.plots[index]["level"]), 1)) / float(maxi(total_lv, 1))
		var amt: float = floorf(float(town.stock.get(res, 0.0)) * War.lootable_share(town) * mine)
		if amt > 0.0:
			out[res] = amt
	var gold: float = floorf(float(town.stock.get("gold", 0.0)) * float(Defs.mil("raid_gold_share")) / float(Defs.mil("raid_max_fields")))
	if gold > 0.0:
		out["gold"] = gold
	return out


static func _sum(d: Dictionary) -> float:
	var t: float = 0.0
	for k: String in d:
		t += float(d[k])
	return t


## The `count` richest built outside plots, richest first (ties: lower index).
static func richest_fields(town: Town, count: int) -> Array[int]:
	var idx: Array[int] = []
	var value: Dictionary = {}
	for i: int in raidable_plots(town):
		idx.append(i)
		value[i] = _sum(field_share(town, i))
	idx.sort_custom(func(a: int, b: int) -> bool:
		if not is_equal_approx(float(value[a]), float(value[b])):
			return float(value[a]) > float(value[b])
		return a < b)
	return idx.slice(0, count)


## Loots field `index`: takes its share out of the stock, within `carry`.
static func loot_field(town: Town, index: int, carry: float) -> Dictionary:
	var share: Dictionary = field_share(town, index)
	var total: float = _sum(share)
	var out: Dictionary = {}
	if total <= 0.0 or carry <= 0.0:
		return out
	var frac: float = minf(carry / total, 1.0)
	for r: String in share:
		var take: float = floorf(float(share[r]) * frac)
		if take > 0.0:
			out[r] = take
			town.stock[r] = float(town.stock[r]) - take
	return out


## Arrow damage per second the town's wall archers deal into the inner
## outskirts: garrison ranged units (up to the wall's slots) x mean hit
## minus the target's armour x accuracy / interval x efficiency.
## `extra_units`: ranged units in wall-stationed armies (already removed from
## `town.units` when the army formed), counted under the same slot cap.
static func wall_archer_dps(town: Town, target_unit: String, extra_units: Dictionary = {},
		target_town: Town = null) -> float:
	if town.level("wall") <= 0 or target_unit == "":
		return 0.0
	var armour: float = float(Military.combatant_stats(target_unit, target_town)["armour"])
	var slots: int = int(Defs.mil("wall_slots_per_segment")) * int(Defs.mil("wall_front_segments"))
	var pool: Dictionary = town.units.duplicate()
	for u: String in extra_units:
		pool[u] = int(pool.get(u, 0)) + int(extra_units[u])
	var dps: float = 0.0
	for u: String in Defs.unit_order:
		var n: int = int(pool.get(u, 0))
		if n <= 0 or String(Defs.unit(u).get("class", "")) != "ranged":
			continue
		n = mini(n, slots)
		slots -= n
		var st: Dictionary = Military.combatant_stats(u, town)
		var hit: float = maxf((float(st["damage_min"]) + float(st["damage_max"])) * 0.5 - armour, 1.0)
		dps += float(n) * hit * float(st["accuracy"]) / maxf(float(st["attack_interval"]), 0.1)
		if slots <= 0:
			break
	return dps * float(Defs.mil("wall_archer_efficiency"))

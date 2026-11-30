class_name Town
extends RefCounted
## One town's state plus its build rules (docs/REDESIGN_ECONOMY_SLOTS.md
## sections 1-4). Scene-independent so it can be unit-tested and driven by
## the AI. Economy math lives in Economy; numbers in data/economy.json.
##
## A town has 8 inside and 12 outside plots (inside first). Data drives which
## building may go where: every economy.json building has a "zone" ("outside"
## raw production, "inside" everything else); the Town Hall and Wall skip
## plots and the Bank is a Market-L1 town-centre service with no plot.

var id: String = ""
var display_name: String = ""
## "player", "baron", "warlord" or "merchant".
var owner: String = ""
var color: Color = Color.WHITE
var is_capital: bool = true
var stock: Dictionary = {}
## Levels of the buildings without a plot: "town_hall" and "wall".
var levels: Dictionary = {}
## 20 plots: {"building": id or "" (empty), "level": int (0 = under
## construction), "burned": bool, "inside": bool}. Inside plots come first.
var plots: Array[Dictionary] = []
## Entries: {"target": "town_hall" / "wall" / "plot:N", "building": id,
## "to_level": int, "time_total": float, "time_left": float, "cost": Dictionary,
## "repair": bool}.
var queue: Array[Dictionary] = []
## Garrison: unit id -> count.
var units: Dictionary = {}
## Refunds that could not fit in the store when an offer was cancelled or
## expired. Economy.tick moves them into stock as room appears; they are never
## clamped away.
var pending_refunds: Dictionary = {}
## Exchange trades in the rolling volume window: [{"at": game seconds,
## "units": resource units}]. Both buy and sell units count toward
## Market.exchange_volume_per_min(level).
var exchange_volume_events: Array[Dictionary] = []
## Trade bonuses paid in the rolling 60s cap window: [{"at", "gold"}].
var trade_bonus_events: Array[Dictionary] = []
## Last L3 Bulk Sell timestamp (game seconds).
var bulk_sell_at: float = -10000.0
## Blacksmith tool tiers 0..3.
var tools: Dictionary = {"axes": 0, "picks": 0, "ploughs": 0}
var desertion_timer: float = 0.0
## Seconds of unpaid gold wages since the treasury last had gold.
var gold_unpaid_timer: float = 0.0
## Fractional gold per minute not yet credited to / charged from the
## integer treasury (Economy.tick). Keeps tax, income and wage rates smooth.
var gold_remainder: float = 0.0
## Lifetime counters, used by balance tests.
var grain_desertions: int = 0
var gold_desertions: int = 0
## Training queues: building id -> Array of batches
## {"unit": String, "count": int (units left), "total": int, "unit_time": float,
## "timers": Array[float] (>0 training / -1 waiting), "time_left": float,
## "spawn_to": String, "cost": Dictionary}. `time_left` is the next completion
## for display; each unit in `timers` trains on its own slot.
var training: Dictionary = {}
## Train panel "Spawn to" choice: "garrison" or a formed army id string.
## New batches copy it so changing the selector never reroutes old batches.
var train_spawn_to: String = ""
## Issue #191: army id new recruits join first (-1 = the home army).
var rally_army: int = -1
## Blacksmith tiers for "weapons" and "armour" (tools live in `tools`).
var research: Dictionary = {"weapons": 0, "armour": 0}
## At most one research at a time: {"line", "to_tier", "time_total", "time_left", "cost"}.
var research_queue: Array[Dictionary] = []
## Citizens bought at the town centre (Build Population, issue #144). Each
## adds data/economy.json population.bonus_per_pop to production and eats
## population.grain_upkeep_per_min grain (Economy.population_mult / food_share).
var population: int = 0
## Seconds civilians have gone short of food; one starves per
## population.starve_interval_s (Economy.tick).
var starve_timer: float = 0.0
## Units out marching in armies from this town: unit id -> count.
## They still cost pop and grain upkeep.
var away: Dictionary = {}
## Extra production share (forts held by this town's owner).
var production_bonus: float = 0.0
## AI difficulty multiplier on production (Easy 0.8 / Normal 1.0 / Hard 1.25).
var production_mult: float = 1.0
## Issue #209: per-resource production multiplier from mood, strikes and
## edicts (TownMood via Game._life_apply). Missing resources count as 1.0.
var life_mult: Dictionary = {}
## Issue #209: recruit speed multiplier from mood and edicts.
var life_train: float = 1.0
## Issue #209: change to the Market swap ratio (Market Charter: -1).
var life_swap: float = 0.0
## Neutral forts are Town objects with no economy.
var is_fort: bool = false
## Siege damage shown on the map: "" (intact), "gate" (broken gate) or "wall" (breach gap).
var breach: String = ""
## Issue #212: damage on each wall section (SiegeWarfare). A section at full
## damage is a breach that stays until repaired.
var wall_damage: Array = []


static func create_start(p_id: String, p_name: String, p_owner: String, p_color: Color, p_capital: bool = true) -> Town:
	var t := Town.new()
	t.id = p_id
	t.display_name = p_name
	t.owner = p_owner
	t.color = p_color
	t.is_capital = p_capital
	var start: Dictionary = Defs.start
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = maxi(0, int(start["stock"].get(r, 0))) if r == "gold" else float(start["stock"].get(r, 0))
	t._init_plots()
	for b: String in ["town_hall", "wall"]:
		t.levels[b] = int(Defs.building(b).get("start_level", 0))
	for u: String in (start["units"] as Dictionary):
		t.units[u] = int(start["units"][u])
	return t


func _init_plots() -> void:
	plots.clear()
	var n_in: int = int(Defs.econ("plots")["inside"])
	var n_out: int = int(Defs.econ("plots")["outside"])
	for i: int in n_in + n_out:
		plots.append({"building": "", "level": 0, "burned": false, "smoulder_until": 0.0, "inside": i < n_in})


## The four raw-production buildings (fallback if a definition has no zone).
const RAW_PRODUCTION: Array[String] = ["woodcutter", "quarry", "iron_mine", "farm"]


## The zone a building needs, from data/economy.json. The four raw producers
## are "outside"; every other building is "inside". Missing data falls back to
## the old raw-production list so partial test data still behaves.
static func zone_of(building_id: String) -> String:
	var zone: String = String(Defs.building(building_id).get("zone", ""))
	if zone == "outside" or zone == "inside":
		return zone
	return "outside" if RAW_PRODUCTION.has(building_id) else "inside"


static func is_raw_production(building_id: String) -> bool:
	return zone_of(building_id) == "outside"


## True when `building_id` may go on plot `index`: outside plots accept only
## zone "outside", inside plots only zone "inside".
func plot_allows_building(index: int, building_id: String) -> bool:
	if not _plot_ok(index):
		return false
	if not uses_plot(building_id) or Defs.building(building_id).is_empty():
		return false
	var inside: bool = bool(plots[index]["inside"])
	return (zone_of(building_id) == "inside") == inside


## Named helper used by placement paths and tests: building on a plot side.
func can_place(building_id: String, index: int) -> bool:
	return plot_allows_building(index, building_id)


## Every building the Build UI may list for plot `index` (data order).
func allowed_buildings_for_plot(index: int) -> Array[String]:
	var out: Array[String] = []
	for b: String in Defs.plot_building_ids():
		if plot_allows_building(index, b):
			out.append(b)
	return out


static func uses_plot(building_id: String) -> bool:
	return bool(Defs.building(building_id).get("uses_plot", true))


## Working level of a building: the Town Hall / Wall level, else the highest
## level among its unburned plots (a burned building does nothing).
func level(building_id: String) -> int:
	if not uses_plot(building_id):
		return int(levels.get(building_id, 0))
	var best: int = 0
	for p: Dictionary in plots:
		if p["building"] == building_id and not bool(p["burned"]):
			best = maxi(best, int(p["level"]))
	return best


## Number of plots holding `building_id` (built or under construction).
func count_of(building_id: String) -> int:
	var n: int = 0
	for p: Dictionary in plots:
		if p["building"] == building_id:
			n += 1
	return n


## Plot indices holding `building_id`.
func plots_of(building_id: String) -> Array[int]:
	var out: Array[int] = []
	for i: int in plots.size():
		if plots[i]["building"] == building_id:
			out.append(i)
	return out


## Setup helper (tests, scenarios): sets the level of the Town Hall / Wall or
## of a building's plot, placing it on a free plot first (production on an
## outside plot, the rest inside when there is room). Level 0 clears it.
func set_level(building_id: String, lv: int) -> void:
	if not Defs.buildings.has(building_id):
		return
	if not uses_plot(building_id):
		levels[building_id] = lv
		return
	var at: Array[int] = plots_of(building_id)
	if lv <= 0:
		for i: int in at:
			clear_plot(i)
		return
	var i: int = at[0] if not at.is_empty() else free_plot_for(building_id)
	if i < 0:
		return
	plots[i]["building"] = building_id
	plots[i]["level"] = lv


## First empty plot, inside first when `prefer_inside`, else outside first; -1 if none.
func free_plot(prefer_inside: bool = true) -> int:
	var order: Array[int] = []
	for i: int in plots.size():
		order.append(i)
	if not prefer_inside:
		order.reverse()
	for want_inside: bool in ([true, false] if prefer_inside else [false, true]):
		for i: int in order:
			if plots[i]["building"] == "" and bool(plots[i]["inside"]) == want_inside:
				return i
	return -1


## True when `building_id` belongs inside the walls (economic and civic),
## false for raw production, which goes on outside plots.
static func zone_inside(building_id: String) -> bool:
	return zone_of(building_id) == "inside"


## True when `building_id` may be placed on a plot on that side.
static func zone_allows(building_id: String, inside: bool) -> bool:
	return zone_inside(building_id) == inside


## "" when `building_id` may go on plot `index`, else "Inside the walls only"
## or "Outside only".
func zone_block_reason(index: int, building_id: String) -> String:
	if not _plot_ok(index):
		return "No such plot"
	if zone_allows(building_id, bool(plots[index]["inside"])):
		return ""
	return "Inside the walls only" if zone_inside(building_id) else "Outside only"


## First empty plot on the side `building_id` is allowed on; -1 if none.
func free_plot_for(building_id: String) -> int:
	var want_inside: bool = zone_inside(building_id)
	for i: int in plots.size():
		if plots[i]["building"] == "" and bool(plots[i]["inside"]) == want_inside:
			return i
	return -1


func clear_plot(i: int) -> void:
	plots[i]["building"] = ""
	plots[i]["level"] = 0
	plots[i]["burned"] = false
	plots[i]["smoulder_until"] = 0.0


func plots_used() -> int:
	var n: int = 0
	for p: Dictionary in plots:
		if p["building"] != "":
			n += 1
	return n


func plot_cap() -> int:
	return mini(int(Defs.effect_at("town_hall", "plot_cap", level("town_hall"), 0)), plots.size())


## Inside plot indices (empty or built).
func inside_plots() -> Array[int]:
	var out: Array[int] = []
	for i: int in plots.size():
		if bool(plots[i]["inside"]):
			out.append(i)
	return out


## Outside plot indices (empty or built).
func outside_plots() -> Array[int]:
	var out: Array[int] = []
	for i: int in plots.size():
		if not bool(plots[i]["inside"]):
			out.append(i)
	return out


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
		t.stock[r] = 0 if r == "gold" else 0.0
	t._init_plots()
	t.levels["town_hall"] = 0
	t.levels["wall"] = wall_level
	for u: String in garrison:
		t.units[u] = int(garrison[u])
	return t


# --- Build targets -------------------------------------------------------
# A target is "town_hall", "wall" or a plot key ("plot:3").

static func plot_target(index: int) -> String:
	return "plot:%d" % index


static func is_plot_target(target: String) -> bool:
	return target.begins_with("plot:")


static func plot_index(target: String) -> int:
	return int(target.substr(5))


func _plot_ok(index: int) -> bool:
	return index >= 0 and index < plots.size()


## Building id of a target ("" for an empty plot).
func building_of(target: String) -> String:
	if is_plot_target(target):
		var i: int = plot_index(target)
		return String(plots[i]["building"]) if _plot_ok(i) else ""
	return target


func def_of(target: String) -> Dictionary:
	return Defs.building(building_of(target))


func target_level(target: String) -> int:
	if is_plot_target(target):
		var i: int = plot_index(target)
		return int(plots[i]["level"]) if _plot_ok(i) else 0
	return int(levels.get(target, 0))


func is_burned(target: String) -> bool:
	if not is_plot_target(target):
		return false
	var i: int = plot_index(target)
	return _plot_ok(i) and bool(plots[i]["burned"])


## Level the target will have after everything already queued completes.
func planned_level(target: String) -> int:
	var lv: int = target_level(target)
	for entry: Dictionary in queue:
		if entry["target"] == target and not bool(entry.get("repair", false)):
			lv = maxi(lv, int(entry["to_level"]))
	return lv


static func level_cost(building_id: String, lv: int) -> Dictionary:
	return (Defs.level_def(building_id, lv).get("cost", {}) as Dictionary).duplicate()


static func level_time(building_id: String, lv: int) -> float:
	return float(Defs.level_def(building_id, lv).get("time", 0.0))


func upgrade_cost(target: String) -> Dictionary:
	return level_cost(building_of(target), planned_level(target) + 1)


func upgrade_time(target: String) -> float:
	return level_time(building_of(target), planned_level(target) + 1)


func queue_slots() -> int:
	return maxi(int(Defs.effect_at("town_hall", "build_queue_slots", level("town_hall"), 1)), 1)


func can_afford(cost: Dictionary) -> bool:
	for r: String in cost:
		if is_currency(r):
			continue
		if float(stock.get(r, 0.0)) < float(cost[r]):
			return false
	return Treasury.can_afford_cost(self, cost)


## Adds a refund / credit without ever destroying the overflow: what does not
## fit in the store is parked in pending_refunds and Economy.tick moves it in
## as room appears (the same rule the trade board uses).
func credit(resource: String, amount: float) -> void:
	if amount <= 0.0:
		return
	if resource == "gold":
		Treasury.add(self, Currency.round_half_up(float(amount)))
		return
	var cap: float = Economy.cap(self, resource)
	var room: float = INF if is_inf(cap) else maxf(0.0, cap - float(stock.get(resource, 0.0)))
	var now: float = minf(amount, room)
	if now > 0.0:
		stock[resource] = float(stock.get(resource, 0.0)) + now
	var leftover: float = amount - now
	if leftover > 0.000001:
		pending_refunds[resource] = float(pending_refunds.get(resource, 0.0)) + leftover


# --- Exchange volume (data/economy.json -> market.trader) ------------------

## Resource units this town may still trade at the Exchange in the current
## rolling window. 0 without a working Market.
func exchange_volume_cap() -> float:
	return float(Market.exchange_volume_per_min(level("market")))


func exchange_volume_used(now: float) -> float:
	_prune_exchange_volume(now)
	var used: float = 0.0
	for e: Dictionary in exchange_volume_events:
		used += float(e.get("units", 0.0))
	return used


func exchange_volume_left(now: float) -> float:
	return maxf(0.0, exchange_volume_cap() - exchange_volume_used(now))


## Records `units` bought/sold now. False when it would exceed the allowance.
func spend_exchange_volume(units: float, now: float) -> bool:
	if units <= 0.0:
		return true
	if exchange_volume_cap() <= 0.0 or units > exchange_volume_left(now) + 0.000001:
		return false
	exchange_volume_events.append({"at": now, "units": units})
	return true


func _prune_exchange_volume(now: float) -> void:
	var window: float = Market.exchange_volume_window()
	for i: int in range(exchange_volume_events.size() - 1, -1, -1):
		if now - float(exchange_volume_events[i].get("at", now)) >= window:
			exchange_volume_events.remove_at(i)


# --- Trade bonuses (Market v2: rolling 60s cap per town) --------------------

func trade_bonus_cap() -> int:
	return Market.trade_bonus_cap(level("market"))


func _prune_trade_bonus(now: float) -> void:
	var window: float = Market.trade_bonus_window()
	for i: int in range(trade_bonus_events.size() - 1, -1, -1):
		if now - float(trade_bonus_events[i].get("at", now)) >= window:
			trade_bonus_events.remove_at(i)


func trade_bonus_used(now: float) -> int:
	_prune_trade_bonus(now)
	var used: int = 0
	for e: Dictionary in trade_bonus_events:
		used += int(e.get("gold", 0))
	return used


func trade_bonus_left(now: float) -> int:
	return maxi(0, trade_bonus_cap() - trade_bonus_used(now))


## Credits a trade bonus up to the rolling cap. Returns the whole gold paid
## and whether any part of `raw` was capped away.
func credit_trade_bonus(raw: int, now: float) -> Dictionary:
	var amount: int = maxi(raw, 0)
	if amount <= 0:
		return {"gold": 0, "capped": false}
	var left: int = trade_bonus_left(now)
	var paid: int = mini(amount, left)
	if paid > 0:
		Treasury.add(self, paid)
		trade_bonus_events.append({"at": now, "gold": paid})
	return {"gold": paid, "capped": paid < amount}


## Deducts resources and gold. Gold goes through Treasury.
func _pay(cost: Dictionary) -> void:
	for r: String in cost:
		if is_currency(r):
			continue
		stock[r] = float(stock.get(r, 0.0)) - float(cost[r])
	Treasury.pay_cost(self, cost)


## True for the gold key (not a resource).
static func is_currency(key: String) -> bool:
	return key == "gold"


## Whole gold in the treasury.
func gold() -> int:
	return Treasury.gold(self)


## Town Hall level a building needs to reach level `lv`: the level itself
## (no building above the Town Hall), its own `town_hall_for_level` when it
## lists one, or the Town Hall's max level when it has `needs_max_town_hall`
## (the Siege Workshop, issue #158).
static func town_hall_needed(building_id: String, lv: int) -> int:
	if building_id == "town_hall":
		return 0
	var d: Dictionary = Defs.building(building_id)
	if bool(d.get("needs_max_town_hall", false)):
		return int(Defs.building("town_hall").get("max_level", 1))
	var per: Array = d.get("town_hall_for_level", [])
	if lv >= 1 and lv <= per.size():
		return int(per[lv - 1])
	return lv


## "" when `building_id` can be built on empty plot `index`, else a short
## reason for the UI ("Plots 7/7", "Needs Town Hall 2", ...).
func build_block_reason(index: int, building_id: String) -> String:
	var d: Dictionary = Defs.building(building_id)
	if d.is_empty() or not uses_plot(building_id):
		return "Unknown building"
	if not _plot_ok(index):
		return "No such plot"
	if plots[index]["building"] != "":
		return "Plot taken"
	var zone: String = zone_block_reason(index, building_id)
	if zone != "":
		return zone
	if bool(d.get("unique", false)) and count_of(building_id) > 0:
		return "Already built"
	if plots_used() >= plot_cap():
		return "Plots %d/%d" % [plots_used(), plot_cap()]
	var th: int = town_hall_needed(building_id, 1)
	if level("town_hall") < th:
		return "Needs Town Hall %d" % th
	if queue.size() >= queue_slots():
		return "Build queue full"
	if not can_afford(level_cost(building_id, 1)):
		return "Not enough resources"
	return ""


func can_build(index: int, building_id: String) -> bool:
	return build_block_reason(index, building_id) == ""


## Pays and queues `building_id` on empty plot `index` (it holds the plot at
## level 0 while under construction). Returns false if blocked.
func start_build(index: int, building_id: String) -> bool:
	if not can_build(index, building_id):
		return false
	var cost: Dictionary = level_cost(building_id, 1)
	var time: float = level_time(building_id, 1)
	_pay(cost)
	plots[index]["building"] = building_id
	plots[index]["level"] = 0
	plots[index]["burned"] = false
	plots[index]["smoulder_until"] = 0.0
	queue.append({"target": plot_target(index), "building": building_id, "to_level": 1,
		"time_total": time, "time_left": time, "cost": cost, "repair": false})
	return true


## Returns "" when the upgrade can start, otherwise a short reason for the UI.
func upgrade_block_reason(target: String) -> String:
	var b: String = building_of(target)
	var d: Dictionary = Defs.building(b)
	if d.is_empty():
		return "Empty plot" if is_plot_target(target) else "Unknown building"
	if _repairing(target):
		return "Repairing"
	# One upgrade per plot at a time: the build queue runs entries in parallel,
	# so a second entry on the same target would finish both timers at once.
	if _queued(target):
		return "Already queued"
	var next: int = planned_level(target) + 1
	if next > int(d["max_level"]):
		return "Max level"
	if is_burned(target):
		return "Burned"
	var th: int = town_hall_needed(b, next)
	if level("town_hall") < th:
		return "Needs Town Hall %d" % th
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
	_pay(cost)
	queue.append({"target": target, "building": building_of(target), "to_level": planned_level(target) + 1,
		"time_total": time, "time_left": time, "cost": cost, "repair": false})
	return true


## Cancels queued build `index` and refunds its full cost. Later builds of
## the same target move down one level; a cancelled new building frees its plot.
func cancel_upgrade(index: int) -> bool:
	if index < 0 or index >= queue.size():
		return false
	var entry: Dictionary = queue[index]
	var cost: Dictionary = entry.get("cost", {})
	for r: String in cost:
		credit(r, float(cost[r]))
	queue.remove_at(index)
	if bool(entry.get("repair", false)):
		return true
	for e: Dictionary in queue:
		if e["target"] == entry["target"] and int(e["to_level"]) > int(entry["to_level"]) and not bool(e.get("repair", false)):
			e["to_level"] = int(e["to_level"]) - 1
	var target: String = entry["target"]
	if is_plot_target(target) and target_level(target) == 0 and planned_level(target) == 0:
		clear_plot(plot_index(target))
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
		if bool(entry.get("repair", false)):
			var i: int = plot_index(entry["target"])
			if _plot_ok(i):
				plots[i]["burned"] = false
				plots[i]["smoulder_until"] = 0.0
		else:
			_apply_level(entry["target"], int(entry["to_level"]))
	return done


func _apply_level(target: String, new_level: int) -> void:
	if is_plot_target(target):
		var i: int = plot_index(target)
		if _plot_ok(i) and plots[i]["building"] != "":
			plots[i]["level"] = maxi(int(plots[i]["level"]), new_level)
	else:
		levels[target] = maxi(int(levels.get(target, 0)), new_level)


## Name for a queue entry: "Woodcutter" or "Repair Woodcutter".
func queue_label(entry: Dictionary) -> String:
	var b: String = String(entry.get("building", building_of(String(entry.get("target", "")))))
	var n: String = String(Defs.building(b).get("name", "Build"))
	return "Repair " + n if bool(entry.get("repair", false)) else n


func _repairing(target: String) -> bool:
	for e: Dictionary in queue:
		if e["target"] == target and bool(e.get("repair", false)):
			return true
	return false


func _queued(target: String) -> bool:
	for e: Dictionary in queue:
		if e["target"] == target:
			return true
	return false


# --- Demolish (section 1) -------------------------------------------------

## Wood and stone handed back: 50% of what all its levels cost.
func demolish_refund(index: int) -> Dictionary:
	var out: Dictionary = {}
	if not _plot_ok(index) or plots[index]["building"] == "":
		return out
	var b: String = plots[index]["building"]
	var share: float = float(Defs.econ("demolish_refund_share"))
	for lv: int in range(1, int(plots[index]["level"]) + 1):
		var cost: Dictionary = level_cost(b, lv)
		for r: String in (Defs.econ("demolish_refund_resources") as Array):
			if cost.has(r):
				out[r] = float(out.get(r, 0.0)) + float(cost[r])
	for r: String in out.keys():
		out[r] = floorf(float(out[r]) * share)
		if float(out[r]) <= 0.0:
			out.erase(r)
	return out


func demolish_block_reason(index: int) -> String:
	if not _plot_ok(index) or plots[index]["building"] == "":
		return "Empty plot"
	if _queued(plot_target(index)):
		return "Busy: cancel its build first"
	return ""


## Free and instant: refunds 50% of the wood and stone and frees the plot.
func demolish(index: int) -> bool:
	if demolish_block_reason(index) != "":
		return false
	var refund: Dictionary = demolish_refund(index)
	for r: String in refund:
		credit(r, float(refund[r]))
	clear_plot(index)
	return true


# --- Repair (section 4) ---------------------------------------------------

## 50% of the plot building's last upgrade cost, resources only. Phase E2:
## repairs never cost gold; that is a unit-economy currency.
func repair_cost(index: int) -> Dictionary:
	var out: Dictionary = {}
	if not _plot_ok(index) or plots[index]["building"] == "":
		return out
	var full: Dictionary = level_cost(plots[index]["building"], maxi(int(plots[index]["level"]), 1))
	for r: String in full:
		if is_currency(r):
			continue
		var v: float = roundf(float(full[r]) * float(Defs.econ("repair_cost_share")))
		if v > 0.0:
			out[r] = v
	return out


## Repair time: the part of the town's raid downtime that is left after the
## smoulder. The total follows the NEXT Town Hall level's build time (data),
## so it needs no separate repair constant.
func repair_time(index: int) -> float:
	if not _plot_ok(index) or plots[index]["building"] == "":
		return 0.0
	return Economy.raid_repair_s(self)


func _now(now: float = -1.0) -> float:
	return Game.clock if now < 0.0 else now


## Marks plot `index` burned and (re)starts its smoulder timer. Re-burning an
## already smouldering tile resets the timer.
func burn_plot(index: int, now: float = -1.0) -> bool:
	if not _plot_ok(index) or plots[index]["building"] == "":
		return false
	plots[index]["burned"] = true
	plots[index]["smoulder_until"] = _now(now) + Economy.raid_smoulder_s(self)
	return true


## Seconds of smoulder left on a burned plot (0 when it may be repaired).
func smoulder_left(index: int, now: float = -1.0) -> float:
	if not _plot_ok(index) or not bool(plots[index]["burned"]):
		return 0.0
	return maxf(0.0, float(plots[index].get("smoulder_until", 0.0)) - _now(now))


## Seconds until the plot is back online: smoulder left plus the repair that
## still has to run (queued or not). 0 when the tile is working. For the UI.
func tile_downtime_left(index: int, now: float = -1.0) -> float:
	if not _plot_ok(index) or not bool(plots[index]["burned"]):
		return 0.0
	var left: float = smoulder_left(index, now)
	var target: String = plot_target(index)
	for e: Dictionary in queue:
		if e["target"] == target and bool(e.get("repair", false)):
			return left + maxf(0.0, float(e["time_left"]))
	return left + repair_time(index)


func repair_block_reason(index: int, now: float = -1.0) -> String:
	if not _plot_ok(index) or not bool(plots[index]["burned"]):
		return "Not burned"
	var smoulder: float = smoulder_left(index, now)
	if smoulder > 0.0:
		return "Still smouldering (%s)" % Game.format_clock(ceilf(smoulder))
	if _repairing(plot_target(index)):
		return "Repairing"
	if queue.size() >= queue_slots():
		return "Build queue full"
	if not can_afford(repair_cost(index)):
		return "Not enough resources"
	return ""


## Pays and queues the repair; the building works again when it finishes.
func repair_plot(index: int) -> bool:
	if repair_block_reason(index) != "":
		return false
	var cost: Dictionary = repair_cost(index)
	var time: float = repair_time(index)
	_pay(cost)
	queue.append({"target": plot_target(index), "building": plots[index]["building"], "to_level": int(plots[index]["level"]),
		"time_total": time, "time_left": time, "cost": cost, "repair": true})
	return true

class_name AiController
extends RefCounted
## One AI rival town (GDD section 8). Every `loop_interval` seconds of game
## time it: 1) fixes its biggest economic deficit and keeps grain positive,
## 2) spends on its personality's weighted build / train lists, 3) picks a
## target by power ratio and raids or captures, 4) answers warnings (meet on
## road if strong enough, else hold at town), 5) does trade and diplomacy.
## Uses the same Game calls and costs as the player.

const FIELD_FOR := {"wood": "woodcutter", "stone": "quarry", "iron": "iron_mine", "grain": "farm"}
const ECONOMIC_FOR := {"wood": "sawmill", "stone": "stonemason", "iron": "foundry", "grain": "mill"}
const SIEGE := ["catapult", "siege_engine"]
const GOLD_BUILDINGS := ["sawmill", "stonemason", "foundry", "mill"]

var town_id: String = ""
var owner: String = ""
var personality: Dictionary = {}
var timer: float = 0.0
var rng := RandomNumberGenerator.new()
## Warned army ids already answered.
var _answered: Dictionary = {}
## Last decision, for tests and debugging: {"fix", "build", "train", "attack", "defend"}.
var last: Dictionary = {}
## Issue #187: true for a controller that plays the player's town like a
## human (HumanLikePlayer). Quiet spells skip a player town run by a plain AI.
var human_stand_in: bool = false
## Challenge 1: "legacy" keeps the old if/else chain below; "utility" runs
## the goal planner in scripts/ai/planner/. Read from data/ai.json planner.mode
## (Game.planner_mode_override is a harness / test override).
var planner_mode: String = "legacy"
var _planner: AiPlanner = null


func _init(p_town_id: String, p_owner: String) -> void:
	town_id = p_town_id
	owner = p_owner
	personality = Defs.ai["personalities"].get(p_owner, Defs.ai["personalities"]["baron"])
	rng.seed = hash(p_town_id) + Game.rng.seed
	planner_mode = Game.planner_mode_override if Game.planner_mode_override != "" else AiPlanner.mode_from_config()
	if planner_mode == "utility":
		_planner = AiPlanner.new(owner, personality)


func update(dt: float) -> void:
	if _planner != null:
		var thought: bool = _planner.update(dt, self)
		if Game.ai_trace and thought:
			var line: String = _planner.trace_line(self)
			if line != "":
				print(line)
		return
	timer += dt
	var interval: float = float(Defs.ai["loop_interval"]) * _diff("ai_think_interval")
	while timer >= interval:
		timer -= interval
		think()


## Issue #167: a difficulty multiplier for this AI (1.0 for a playtest player AI).
func _diff(key: String) -> float:
	return 1.0 if owner == Game.PLAYER_TOWN else Difficulty.mult(key, Game.difficulty)


## The town this AI plays from: its home town, or any town it still holds.
func home() -> Town:
	var t: Town = Game.town(town_id)
	if t != null and t.owner == owner:
		return t
	for id: String in Game.town_order:
		if (Game.towns[id] as Town).owner == owner:
			return Game.towns[id]
	return null


func think() -> void:
	var t: Town = home()
	if t == null:
		return
	if _planner != null:
		last = {}
		last["planner"] = _planner.think(self)
		return
	last = {}
	recall_idle()
	last["defend"] = defend(t)
	last["repair"] = repair_burned(t)
	last["asks"] = Game.ai_set_asks(t.id)
	last["buy"] = Game.ai_buy_needs(t.id)
	last["fix"] = fix_deficit(t)
	last["build"] = spend_build(t)
	last["train"] = spend_train(t)
	last["attack"] = attack(t)
	# Issue #195: wonders and royal titles.
	last["late"] = LateGameAi.act(self, t)
	diplomacy(t)


## Challenge 1: the utility planner's current goal / trace ({} in legacy mode).
func planner_trace() -> Dictionary:
	return _planner.last_trace.duplicate(true) if _planner != null else {}


func planner_goal() -> String:
	return _planner.current_id if _planner != null else ""


# --- 1) Economy -----------------------------------------------------------

## Economy on plots (docs/REDESIGN_ECONOMY_SLOTS.md): the opening (see
## spend_build) comes first; then for the most-needed resource (grain first
## when its net rate is not positive) it builds a production building on a
## free outside plot up to `max_producers_by_town_hall`, else upgrades its
## lowest building of that resource, else its economic building.
## Returns the target queued or "".
func _econ(key: String, fallback: float) -> float:
	return float((Defs.ai.get("economy", {}) as Dictionary).get(key, fallback))


func fix_deficit(t: Town) -> String:
	if _saving_for_repair(t) or _saving_for_town_hall(t) or _saving_for_late_military(t):
		return ""
	var grain_net: float = float(Economy.net_rates(t)["grain"])
	var res: String = "grain" if grain_net <= _econ("grain_upgrade_threshold", 0.1) else Trade.deficit(t)
	if res == "":
		res = _missing_resource(t)
	if res == "":
		return ""
	var reserve: int = int(_econ("military_plot_reserve", 1)) if t.count_of("military") == 0 else 0
	if opening_done(t) and t.plots_used() + reserve < t.plot_cap() and producers(t) < max_producers(t):
		var plot: int = t.free_plot_for(FIELD_FOR[res])
		if plot >= 0 and t.can_build(plot, FIELD_FOR[res]) and Game.request_build(t.id, plot, FIELD_FOR[res]):
			return Town.plot_target(plot)
	var plots: Array[int] = t.plots_of(FIELD_FOR[res])
	plots.sort_custom(func(a: int, b: int) -> bool: return int(t.plots[a]["level"]) < int(t.plots[b]["level"]))
	for i: int in plots:
		var target: String = Town.plot_target(i)
		if t.can_upgrade(target) and Game.request_upgrade(t.id, target):
			return target
	for i: int in t.plots_of(ECONOMIC_FOR[res]):
		var target: String = Town.plot_target(i)
		if t.can_upgrade(target) and Game.request_upgrade(t.id, target):
			return target
	return ""


## How many of `b` the opening wants (data/ai.json opening_counts, default 1).
static func opening_wanted(b: String) -> int:
	var counts: Dictionary = Defs.ai.get("opening_counts", {})
	return maxi(1, int(counts.get(b, 1)))


## True once every building of the opening (data/ai.json) exists.
static func opening_done(t: Town) -> bool:
	for b: String in (Defs.ai.get("opening", []) as Array):
		if t.count_of(b) < opening_wanted(b):
			return false
	return true


## Production buildings it has (built or under construction).
static func producers(t: Town) -> int:
	var n: int = 0
	for r: String in FIELD_FOR:
		n += t.count_of(FIELD_FOR[r])
	return n


## How many production buildings the AI wants at its Town Hall level
## (data/ai.json economy.max_producers_by_town_hall), leaving the other
## plots for its personality's buildings.
func max_producers(t: Town) -> int:
	var arr: Array = (Defs.ai.get("economy", {}) as Dictionary).get("max_producers_by_town_hall", [4, 6, 8])
	return int(arr[clampi(t.level("town_hall"), 1, arr.size()) - 1])


## First resource with no production building yet ("" when all four flow).
func _missing_resource(t: Town) -> String:
	for r: String in ["wood", "stone", "grain", "iron"]:
		if t.count_of(FIELD_FOR[r]) == 0:
			return r
	return ""


## True while a burned farm (or other plot) still needs a repair that the
## town cannot pay for. The AI stops discretionary building so the wood and
## stone pile up for the repair instead of being spent elsewhere.
func _saving_for_repair(t: Town) -> bool:
	for i: int in t.plots.size():
		if not bool(t.plots[i]["burned"]):
			continue
		var reason: String = t.repair_block_reason(i)
		if reason == "Not enough resources" or reason.begins_with("Still smouldering") or reason == "Build queue full":
			return true
	return false


## True while the AI is stockpiling for its next Town Hall. It keeps building
## its opening and production base (fix_deficit still runs) but stops
## discretionary building, training and Bank liquidation so the 120/240 wood
## class of cost can actually be reached.
func _saving_for_town_hall(t: Town) -> bool:
	if t.level("town_hall") >= int(Defs.building("town_hall").get("max_level", 3)):
		return false
	if not opening_done(t) or t.can_upgrade("town_hall"):
		return false
	if producers(t) < max_producers(t):
		return false
	# Wait for a gold building only while one can actually be built; a town
	# whose plots are full must still save for TH3 instead of spending forever.
	if t.level("town_hall") >= 2 and not _has_gold_building(t) and _gold_building(t) != "":
		return false
	return true


## After Town Hall 3 the AI builds a Siege Workshop then finishes Military 3,
## saving stock instead of spending it on more producer upgrades. Military 2
## (crossbows) comes first: without it the late army has no armoured answer.
## This is what makes a late-game capture possible at all.
static func _saving_for_late_military(t: Town) -> bool:
	if t.level("town_hall") < 3:
		return false
	if t.level("military") < 2:
		return true
	if t.count_of("siege_workshop") == 0:
		return true
	return t.level("military") < 3


## True once the town has any of the gold-producing economic buildings.
static func _has_gold_building(t: Town) -> bool:
	for b: String in GOLD_BUILDINGS:
		if t.count_of(b) > 0:
			return true
	return false


## Preferred gold-producing economic building from the personality weights
## (falling back to a Mill), or "" when none is in the build list.
func _gold_building(t: Town) -> String:
	var pick: String = _weighted_pick(personality["build"], func(b: String) -> bool:
		return GOLD_BUILDINGS.has(b) and float(personality["build"].get(b, 0.0)) > 0.0 \
			and build_target(t, b) != "")
	if pick != "":
		return pick
	for b: String in GOLD_BUILDINGS:
		if build_target(t, b) != "":
			return b
	return ""


## Repairs burned plots when it can pay.
func repair_burned(t: Town) -> String:
	for i: int in t.plots.size():
		if bool(t.plots[i]["burned"]) and t.repair_block_reason(i) == "" and Game.request_repair(t.id, i):
			return Town.plot_target(i)
	return ""


# --- 2) Personality spending ---------------------------------------------

func _weighted_pick(weights: Dictionary, ok: Callable) -> String:
	var total: float = 0.0
	var pool: Array[String] = []
	for k: String in weights:
		if float(weights[k]) > 0.0 and ok.call(k):
			pool.append(k)
			total += float(weights[k])
	if pool.is_empty():
		return ""
	var roll: float = rng.randf() * total
	for k: String in pool:
		roll -= float(weights[k])
		if roll <= 0.0:
			return k
	return pool[pool.size() - 1]


## Picks a building from the personality's weights that it can build (on a
## free plot) or upgrade now, and queues it. Returns the building id or "".
func spend_build(t: Town) -> String:
	# After Town Hall 3 the late-game buildings jump the repair-saving gate
	# whenever they are actually affordable: raids otherwise keep a burned
	# plot blocking every discretionary build for the rest of the match.
	if t.level("town_hall") >= 3 and t.count_of("siege_workshop") == 0:
		var late_siege: String = build_target(t, "siege_workshop")
		if late_siege.begins_with("new:") and Game.request_build(t.id, int(late_siege.substr(4)), "siege_workshop"):
			return "siege_workshop"
	if t.level("town_hall") >= 3 and t.level("military") < 3:
		var late_mil: String = build_target(t, "military")
		if late_mil.begins_with("plot:") and Game.request_upgrade(t.id, late_mil):
			return "military"
	if _saving_for_repair(t):
		return ""
	# Opening (data/ai.json "opening"): the first missing one is built before
	# anything else, saving up for it when short.
	for b: String in (Defs.ai.get("opening", []) as Array):
		if t.count_of(b) >= opening_wanted(b):
			continue
		if t.count_of(b) == 0:
			var first: String = build_target(t, b)
			if first.begins_with("new:") and Game.request_build(t.id, int(first.substr(4)), b):
				return b
		else:
			var plot: int = t.free_plot_for(b)
			if plot >= 0 and t.can_build(plot, b) and Game.request_build(t.id, plot, b):
				return b
		if t.plots_used() < t.plot_cap():
			return ""
	# Once the opening is done, get the Military up as soon as TH2 frees a
	# plot: without it the AI can never form an army.
	if opening_done(t) and t.count_of("military") == 0:
		var military_target: String = build_target(t, "military")
		if military_target.begins_with("new:") and Game.request_build(t.id, int(military_target.substr(4)), "military"):
			return "military"
	# Town Hall priority: the next level is the AI's main goal, so take it the
	# moment it is affordable instead of rolling a personality weight.
	if opening_done(t) and t.can_upgrade("town_hall"):
		if Game.request_upgrade(t.id, "town_hall"):
			return "town_hall"
	# Late game: Military 2 (crossbows), Siege Workshop, then Military 3
	# before any other build.
	if t.level("town_hall") >= 3:
		if t.level("military") < 2:
			var early_mil: String = build_target(t, "military")
			if early_mil.begins_with("plot:") and Game.request_upgrade(t.id, early_mil):
				return "military"
			return ""
		if t.count_of("siege_workshop") == 0:
			var siege_target: String = build_target(t, "siege_workshop")
			if siege_target.begins_with("new:") and Game.request_build(t.id, int(siege_target.substr(4)), "siege_workshop"):
				return "siege_workshop"
			return ""
		if t.level("military") < 3:
			var late_mil: String = build_target(t, "military")
			if late_mil.begins_with("plot:") and Game.request_upgrade(t.id, late_mil):
				return "military"
			return ""
	# Under sustained raiding the Wall comes first: every level is a large
	# defender bonus (data/economy.json wall.effects.defender_bonus).
	if Game.raids_suffered_recent(owner) >= 2 and t.can_upgrade("wall"):
		if Game.request_upgrade(t.id, "wall"):
			return "wall"
	# Let fix_deficit fill the production slots and build one gold producer
	# before discretionary spending starts.
	if opening_done(t) and producers(t) < max_producers(t):
		return ""
	if opening_done(t) and t.level("town_hall") >= 2 and not _has_gold_building(t):
		var gold_building: String = _gold_building(t)
		if gold_building == "":
			return ""
		var gold_target: String = build_target(t, gold_building)
		if gold_target.begins_with("new:") and Game.request_build(t.id, int(gold_target.substr(4)), gold_building):
			return gold_building
		return ""
	# Crossbows before the Town Hall saving gate: Military 2 is the armoured
	# answer the late army needs, and it is cheap enough not to delay TH3.
	if t.level("town_hall") >= 2 and t.level("military") < 2:
		var crossbow_mil: String = build_target(t, "military")
		if crossbow_mil.begins_with("plot:") and Game.request_upgrade(t.id, crossbow_mil):
			return "military"
	# A diplomatic lord needs one Embassy before the Town Hall saving gate.
	if Game.arc_enabled and float(personality["build"].get("embassy", 0.0)) > 0.0 and t.count_of("embassy") == 0:
		var embassy: String = build_target(t, "embassy")
		if embassy.begins_with("new:") and Game.request_build(t.id, int(embassy.substr(4)), "embassy"):
			return "embassy"
	# Stockpiling for the Town Hall: no wall, market or other luxury now.
	if _saving_for_town_hall(t):
		return ""
	# Issue #195: hold discretionary builds while funding a wonder stage.
	if LateGameAi.saving(self, t):
		return ""
	# Plots full: other spending must leave the Town Hall cost alone.
	var th_cost: Dictionary = {}
	if t.plots_used() >= t.plot_cap() and t.upgrade_block_reason("town_hall") not in ["Max level", "Unknown building"]:
		th_cost = t.upgrade_cost("town_hall")
	var pick: String = _weighted_pick(personality["build"], func(b: String) -> bool:
		var target: String = build_target(t, b)
		return target != "" and (th_cost.is_empty() or _leaves(t, _cost_of(t, b, target), th_cost)))
	if pick == "":
		return ""
	var target: String = build_target(t, pick)
	if target.begins_with("new:"):
		return pick if Game.request_build(t.id, int(target.substr(4)), pick) else ""
	return pick if Game.request_upgrade(t.id, target) else ""


func _cost_of(t: Town, b: String, target: String) -> Dictionary:
	return Town.level_cost(b, 1) if target.begins_with("new:") else t.upgrade_cost(target)


## True when paying `cost` still leaves `keep` in stock.
static func _leaves(t: Town, cost: Dictionary, keep: Dictionary) -> bool:
	for r: String in ["wood", "stone", "iron", "grain"]:
		if float(t.stock.get(r, 0.0)) - float(cost.get(r, 0.0)) < float(keep.get(r, 0.0)):
			return false
	if Treasury.gold(t) - Treasury.cost_gold(cost) < Treasury.cost_gold(keep):
		return false
	return true


## How the AI would advance `b` now: "town_hall" / "wall" / "plot:N" to
## upgrade, "new:N" to build on free plot N, or "" when blocked.
static func build_target(t: Town, b: String) -> String:
	if not Defs.buildings.has(b):
		return ""
	if not Town.uses_plot(b):
		return b if t.can_upgrade(b) else ""
	var at: Array[int] = t.plots_of(b)
	if at.is_empty():
		var plot: int = t.free_plot_for(b)
		return "new:%d" % plot if plot >= 0 and t.can_build(plot, b) else ""
	for i: int in at:
		if t.can_upgrade(Town.plot_target(i)):
			return Town.plot_target(i)
	return ""


## Gold kept back for wages and the next purchase (data/ai.json economy).
func _gold_reserve(t: Town) -> float:
	var wages: float = Economy.gold_upkeep(t)
	var reserve: float = maxf(_econ("gold_reserve_min", 12.0), wages * _econ("gold_wage_reserve_minutes", 3.0))
	# Keep the next Town Hall's gold cost: the AI's only reliable gold early is
	# its 30 starting coins plus raid loot and TH2 taxes.
	if t.level("town_hall") < int(Defs.building("town_hall").get("max_level", 3)):
		reserve = maxf(reserve, float(Treasury.cost_gold(t.upgrade_cost("town_hall"))))
	return reserve


func _can_train(t: Town, u: String, count: int) -> bool:
	if not Defs.units.has(u) or Military.train_block_reason(t, u, count) != "":
		return false
	var coin_cost: int = Treasury.cost_gold(Military.batch_cost(u, count))
	return float(Treasury.gold(t) - coin_cost) >= _gold_reserve(t)


## Trains the largest affordable batch while grain stays net positive and a
## gold reserve remains for wages. Phase E2: gold buys soldiers, so an AI
## that spends it all cannot train or pay its skilled units.
func spend_train(t: Town) -> String:
	var grain_net: float = float(Economy.net_rates(t)["grain"])
	if grain_net < _econ("grain_train_threshold", 0.3):
		return ""
	# Stockpiling: once the minimum army exists, new units wait for the Town
	# Hall. The starting garrison plus one batch is enough to raid and defend.
	if _saving_for_town_hall(t) and t.unit_count() >= int(_econ("town_hall_save_min_army", Defs.ai["min_army"])):
		return ""
	# Late game: once the Town Hall is maxed, field a siege crew and a few
	# crossbows before generic training. Without a catapult the AI can never
	# choose a capture, however strong its army is.
	if t.level("town_hall") >= 3 and t.count_of("siege_workshop") > 0 and not _has_siege_units(t):
		if _can_train(t, "catapult", 1) and Game.request_training(t.id, "catapult", 1):
			return "catapult"
		return ""
	if t.level("military") >= 2 and _fielded(t, "crossbowman") < 2:
		if _can_train(t, "crossbowman", 1) and Game.request_training(t.id, "crossbowman", 1):
			return "crossbowman"
		return ""
	# Saving for the Siege Workshop / Military 3: no generic units until then.
	if _saving_for_late_military(t) and t.unit_count() >= int(Defs.ai["min_army"]):
		return ""
	var count: int = clampi(int(grain_net / _econ("batch_grain_divisor", 0.2)), 1, 5)
	# Under sustained raiding (>= 2 in the last 300s) train bowmen first and
	# keep them home: ranged defenders are the answer to outskirts raids.
	if Game.raids_suffered_recent(owner) >= 2 and _can_train(t, "bowman", count):
		if Game.request_training(t.id, "bowman", count):
			return "bowman"
	# Mixed armies (issue #158): every unit trains at the one Military, so
	# while infantry or ranged is under `train_min_class_share` of what the
	# town fields, the AI trains that class only, saving up for it when it
	# is unlocked but not yet affordable (cheap slingers would win otherwise).
	var short: String = short_class(t, _econ("train_min_class_share", 0.0))
	var only_short: bool = short != "" and _class_unlocked(t, short)
	for c: int in range(count, 0, -1):
		var pick: String = _weighted_pick(personality["train"], func(u: String) -> bool:
			return (not only_short or Intel.unit_class(u) == short) and _can_train(t, u, c))
		if pick != "" and Game.request_training(t.id, pick, c):
			return pick
	return ""


## Units of `u` in the garrison, away or already training.
static func _fielded(t: Town, u: String) -> int:
	var n: int = int(t.units.get(u, 0)) + int(t.away.get(u, 0))
	for b: String in t.training:
		for batch: Dictionary in t.training[b]:
			if String(batch["unit"]) == u:
				n += int(batch["count"])
	return n


## True while the town fields or is training any siege unit.
static func _has_siege_units(t: Town) -> bool:
	for u: String in SIEGE:
		if _fielded(t, u) > 0:
			return true
	return false


## True when the personality trains some unit of `klass` this town has unlocked.
func _class_unlocked(t: Town, klass: String) -> bool:
	for u: String in (personality["train"] as Dictionary):
		if float(personality["train"][u]) > 0.0 and Defs.units.has(u) and Intel.unit_class(u) == klass \
				and Military.requirement_reason(t, u) == "":
			return true
	return false


## "infantry" or "ranged" when that class is under `min_share` of the units
## the town fields (garrison, out marching and in training), else "".
static func short_class(t: Town, min_share: float) -> String:
	if min_share <= 0.0:
		return ""
	var counts: Dictionary = {"infantry": 0, "ranged": 0, "siege": 0}
	var total: int = 0
	for src: Dictionary in [t.units, t.away]:
		for u: String in src:
			counts[Intel.unit_class(u)] = int(counts[Intel.unit_class(u)]) + int(src[u])
			total += int(src[u])
	for b: String in t.training:
		for batch: Dictionary in t.training[b]:
			var k: String = Intel.unit_class(String(batch["unit"]))
			counts[k] = int(counts[k]) + int(batch["count"])
			total += int(batch["count"])
	if total <= 0:
		return ""
	for k: String in ["infantry", "ranged"]:
		if float(counts[k]) / float(total) < min_share:
			return k
	return ""


# --- 3) Attacks ----------------------------------------------------------

static func power(p_units: Dictionary) -> float:
	var p: float = 0.0
	for u: String in p_units:
		var d: Dictionary = Defs.unit(u)
		p += int(p_units[u]) * float(d.get("hp", 100)) * (float(d.get("damage_min", 10)) + float(d.get("damage_max", 10))) / 2.0
	return p


## True defence of a site: garrison power x wall bonus. Only fair when the
## AI can see it (see known_defence).
static func defence(site: Town) -> float:
	return power(site.units) * wall_mult(site.level("wall"))


static func wall_mult(level: int) -> float:
	return 1.0 + Military.wall_defence_bonus(level)


# --- Intel (E3 section 8): each AI acts on its own intel level --------------

static func _estimate_cfg() -> Dictionary:
	return Intel.config()["ai_estimate"]


## Defence of `site` as this AI knows it. At the inspect level (Spy Network)
## it is exact; below that it is estimated from the AI's own advisor report
## (exact L3 score, L2 band, nothing at L0-L1) and an assumed wall. Neutral
## forts use their published starting garrison and wall (data/map.json).
func known_defence(s: Town) -> float:
	var level: int = Game.intel_level(owner)
	if level >= int(Intel.config()["inspect_level"]):
		return defence(s)
	if s.owner == "neutral":
		for f: Dictionary in Defs.map.get("forts", []):
			if String(f["id"]) == s.id:
				return power(f["garrison"]) * wall_mult(int(f["wall"]))
	return estimated_garrison_power(s) * wall_mult(int(_estimate_cfg()["unknown_wall_level"]))


## Garrison power guess for a rival site from the AI's latest report.
func estimated_garrison_power(s: Town) -> float:
	var footman: float = power({"footman": 1})
	var value: float = -1.0
	var report: Dictionary = Game.ai_reports.get(owner, {})
	for row: Dictionary in (report.get("military", {}) as Dictionary).get("rows", []):
		if String(row.get("owner", "")) != s.owner:
			continue
		if row.has("score"):
			value = float(row["score"])
		elif row.has("band"):
			value = _band_value(String(row["band"]))
	if value < 0.0:
		return float(_estimate_cfg()["unknown_town_footmen"]) * footman
	var held: int = maxi(Game.towns_held(s.owner) + _forts_held(s.owner), 1)
	var footman_value: float = AdvisorReport._unit_value({"footman": 1})
	return value / float(held) / maxf(footman_value, 1.0) * footman


## Middle of a military band (data/economy.json intel.military_bands).
static func _band_value(band: String) -> float:
	var bounds: Array = Intel.config()["military_bands"]
	var i: int = AdvisorReport.BANDS.find(band)
	if i < 0:
		return -1.0
	var lo: float = 0.0 if i == 0 else float(bounds[i - 1])
	var hi: float = float(bounds[i]) if i < bounds.size() else float(bounds.back()) * float(_estimate_cfg()["top_band_mult"])
	return (lo + hi) / 2.0


static func _forts_held(p_owner: String) -> int:
	var n: int = 0
	for f: String in Game.forts:
		if (Game.forts[f] as Town).owner == p_owner:
			n += 1
	return n


## True only when the AI's intel shows the site's garrison is empty.
func known_empty(s: Town) -> bool:
	return Game.intel_level(owner) >= int(Intel.config()["inspect_level"]) and s.unit_count() == 0


## Forms an army from the garrison and gives it an order through the same
## Game.create_army / Game.issue_order API the player uses. AI armies
## disband into the garrison when they get home. Returns null on failure.
func order_army(t: Town, p_units: Dictionary, order: Army.Order, target: String) -> Army:
	var a: Army = Game.create_army(t.id, p_units)
	if a == null:
		return null
	a.disband_on_return = true
	if not Game.issue_order(a.id, order, target):
		Game.disband_army(a.id)
		return null
	return a


## Sends idle or halted armies home once no warned attacker is left.
func recall_idle() -> void:
	var threatened: bool = not Game.warnings_for(owner).is_empty()
	for a: Army in Game.armies_of(owner):
		if a.name == "" or not Game.ops.op_of_army(a.id).is_empty() or not Game.camp_of_army(a.id).is_empty():
			continue
		if a.state == Army.State.IDLE and a.location() == a.origin:
			Game.disband_army(a.id)
		elif not threatened and (a.state == Army.State.HALTED or a.state == Army.State.DEPLOYED):
			Game.issue_order(a.id, Army.Order.RETURN)


func _has_army_out() -> bool:
	for a: Army in Game.armies:
		if a.owner == owner and a.mode != Army.Mode.RETURN:
			return true
	return false


## Units it would send: army_share of the garrison.
func strike_force(t: Town) -> Dictionary:
	var out: Dictionary = {}
	var share: float = float(personality.get("army_share", 0.5))
	var keep_archers: bool = Game.raids_suffered_recent(owner) >= 2
	for u: String in t.units:
		if keep_archers and String(Defs.unit(u).get("class", "")) == "ranged":
			continue
		# Bring the siege crews even when the escort leaves a reserve at home.
		var n: int = int(t.units[u]) if SIEGE.has(u) else int(floor(int(t.units[u]) * share))
		if n > 0:
			out[u] = n
	return out


## Candidate targets with their power ratio, best first.
func rank_targets(t: Town, force: Dictionary) -> Array[Dictionary]:
	var own: float = power(force)
	var out: Array[Dictionary] = []
	var ids: Array[String] = Game.town_order.duplicate()
	for f: String in Game.forts:
		ids.append(f)
	for id: String in ids:
		var s: Town = Game.site(id)
		if s == null or s.owner == owner or Game.at_peace(owner, s.owner):
			continue
		if s.owner == Game.PLAYER_TOWN and Difficulty.in_grace(Game.clock, Game.difficulty):
			continue
		# Fort capture plans are dropped while forts are disabled (data/map.json).
		if s.is_fort and not MapGen.forts_enabled():
			continue
		var def: float = known_defence(s)
		if s.is_fort and not bool(personality.get("prefers_forts", false)) and own < def * 2.5:
			continue
		var ratio: float = own / maxf(def, 1.0) if def > 0.0 else 99.0
		var raid_value: float = 0.0
		var reward: int = Game.raid_reward_pct(s.owner)
		var send_cost: int = 0
		if not s.is_fort:
			var pv: Dictionary = Game.raid_preview(t.id, id, force)
			send_cost = int(pv.get("send_cost_gold", 0))
			for r: String in (pv.get("expected_loot", {}) as Dictionary):
				var amt: float = float(pv["expected_loot"][r])
				raid_value += amt if r == "gold" else Game.market_value(r, amt)
		out.append({"id": id, "ratio": ratio, "defence": def, "fort": s.is_fort,
			"raid_score": raid_value - float(send_cost), "reward": reward})
	if bool(personality.get("target_weakest", false)):
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["defence"]) < float(b["defence"]))
	else:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["ratio"]) > float(b["ratio"]))
	return out


## Mode for a target at `ratio`, or -1 for no attack.
func choose_mode(ratio: float, has_siege: bool, target_empty: bool, is_fort: bool) -> int:
	var need: float = maxf(float(personality.get("attack_ratio", 1.2)), float(Defs.ai["raid_ratio"])) * _diff("ai_attack_ratio")
	if is_fort and not MapGen.forts_enabled():
		return -1
	if ratio > float(Defs.ai["capture_ratio"]) and (has_siege or is_fort):
		return Army.Mode.CAPTURE
	if is_fort:
		return -1
	if ratio > need or (target_empty and ratio > 0.0):
		return Army.Mode.RAID
	return -1


## Attacks it would launch now, best first: {"mode", "target"}.
func attack_plans(t: Town, force: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if Town.count_units(force) < maxi(1, roundi(float(Defs.ai["min_army"]) * _diff("ai_min_army"))):
		return out
	var has_siege: bool = false
	for u: String in SIEGE:
		if int(force.get(u, 0)) > 0:
			has_siege = true
	for c: Dictionary in rank_targets(t, force):
		var s: Town = Game.site(c["id"])
		var mode: int = choose_mode(float(c["ratio"]), has_siege, known_empty(s), bool(c["fort"]))
		if mode < 0:
			continue
		# A raid must be worth more than its send cost after the target's
		# reward scaling (raid_preview already applies it). High-reward,
		# high-value targets sort first.
		if mode == Army.Mode.RAID and float(c.get("raid_score", 0.0)) <= 0.0:
			continue
		var score: float = float(c.get("raid_score", 0.0)) if mode == Army.Mode.RAID else float(c["ratio"])
		# Issue #164: grudges, declared targets and coalitions bias the pick.
		score *= Game.ai_target_bias(owner, s.owner)
		out.append({"mode": mode, "target": String(c["id"]), "score": score, "ratio": float(c["ratio"])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) > float(b["score"]))
	return out


func attack(t: Town) -> String:
	if _has_army_out():
		return ""
	var force: Dictionary = strike_force(t)
	for plan: Dictionary in attack_plans(t, force):
		var mode: int = int(plan["mode"])
		var a: Army = order_army(t, force, Army.Order.ATTACK if mode == Army.Mode.CAPTURE else Army.Order.RAID, plan["target"])
		if a != null:
			# Combat v2: charge weak targets, shield-wall when outmatched.
			Game.set_army_stance(a.id, Combat.choose_stance(force, float(plan.get("ratio", 1.0))))
			return "%s:%s" % [Army.MODE_NAMES[mode], plan["target"]]
	return ""


## L5 intent line for advisor reports ("The Warlord plans to raid Greywatch"),
## or "" when it has no plan.
func intent_text() -> String:
	var who: String = Game.owner_name(owner)
	for a: Army in Game.armies:
		if a.owner == owner and (a.mode == Army.Mode.RAID or a.mode == Army.Mode.CAPTURE):
			var dest: Town = Game.site(a.order_target if a.order_target != "" else a.target)
			if dest != null:
				return "%s is marching to %s %s" % [who, _verb(a.mode), dest.display_name]
	var t: Town = home()
	if t == null:
		return ""
	var plans: Array[Dictionary] = attack_plans(t, strike_force(t))
	if not plans.is_empty():
		return "%s plans to %s %s" % [who, _verb(int(plans[0]["mode"])), Game.site(plans[0]["target"]).display_name]
	if not t.training.is_empty():
		return "%s is massing troops at %s" % [who, t.display_name]
	return ""


static func _verb(mode: int) -> String:
	return "capture" if mode == Army.Mode.CAPTURE else "raid"


# --- 4) Warnings ---------------------------------------------------------

## Meets warned attackers on the road when its garrison is at least the
## attacker estimate, else holds at town. Returns "meet", "hold" or "".
func defend(t: Town) -> String:
	var answer: String = ""
	for a: Army in Game.warnings_for(owner):
		if _answered.has(a.id):
			continue
		_answered[a.id] = true
		var r: Dictionary = Game.intel_report(a.id, owner)
		var mine: Town = Game.town(String(r.get("town", t.id)))
		if mine == null or mine.owner != owner:
			continue
		var estimate: float = attacker_estimate(a, r, mine)
		var ahead: Array[String] = a.nodes_ahead()
		# It cannot meet what it cannot see (fog): hold the walls instead.
		var meet_at: float = estimate * float(Defs.ai.get("defend_meet_ratio", 1.0))
		if estimate >= 0.0 and Game.army_visible(a, owner) and power(mine.units) >= meet_at \
				and not ahead.is_empty() and mine.unit_count() > 0:
			var meet: Army = order_army(mine, mine.units.duplicate(), Army.Order.HALT, ahead[ahead.size() - 1])
			if meet != null:
				meet.intercept_army = a.id
				Game.set_army_stance(meet.id, Combat.choose_stance(meet.units, power(meet.units) / maxf(estimate, 1.0)))
				answer = "meet"
				continue
		answer = "hold"
	return answer


## Attacker power as this AI's warning shows it: exact units at L4, the size
## band x its garrison at L2-L3, the sighted column size x a footman when the
## army is in sight, else -1 (unknown).
func attacker_estimate(a: Army, r: Dictionary, mine: Town) -> float:
	var footman: float = power({"footman": 1})
	if r.has("units"):
		return power(r["units"])
	if r.has("band"):
		var mids: Array = _estimate_cfg()["band_ratio_mid"]
		var i: int = Intel.BANDS.find(String(r["band"]))
		return float(mids[maxi(i, 0)]) * maxi(mine.unit_count(), 1) * footman
	if Game.army_visible(a, owner):
		return a.size() * footman
	return -1.0


# --- 5) Trade and diplomacy ----------------------------------------------

func diplomacy(t: Town) -> void:
	var bias: int = int(personality.get("ally_bias", 0))
	for other: String in ["baron", "warlord", "merchant"]:
		if other == owner or Game.towns_held(other) == 0:
			continue
		var other_bias: int = int(Defs.ai["personalities"][other].get("ally_bias", 0))
		Game.diplomacy.change(owner, other, signi(bias + other_bias))
		# The match arc handles timed offers on its own proposal cadence.
		if not Game.arc_enabled and bias > 0 and other_bias > 0:
			Game.propose_alliance(owner, other)
	# Bank: sell a surplus at the same standing BUY price the player gets,
	# except while the next Town Hall needs that stock.
	if not _saving_for_town_hall(t):
		Game.ai_bank_sell(t.id)
	# Trade board: post a fair offer from surplus and take a player's lot.
	Game.ai_post_trade(t.id)
	Game.ai_take_trade(t.id)

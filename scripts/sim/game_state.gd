extends Node
## Autoloaded as `Game`. Owns the towns, the road graph and the world clock,
## ticks the economy in real time and tells the scenes what changed.

signal resources_changed(town_id: String)
signal build_started(town_id: String, target: String)
signal build_finished(town_id: String, target: String, new_level: int)
signal unit_deserted(town_id: String, unit_id: String)
signal speed_changed(speed: float)
signal training_finished(town_id: String, unit_id: String, count: int)
signal research_finished(town_id: String, line: String, tier: int)
signal event_logged(text: String)
## Issue #170: the log changed (a new line or a merged repeat).
signal event_log_updated
signal advisor_report_delivered(report: Dictionary)
## The town the player manages (Build, Train, top bar) changed.
signal player_town_changed(town_id: String)
signal army_sent(army: Army)
## A march was routed. Offensive legs are marked for the playtest harness.
signal march_ordered(army: Army, offensive: bool)
signal army_recalled(army: Army)
signal army_arrived(army: Army)
signal army_removed(army_id: int)
signal battle_resolved(army: Army, site_id: String, result: BattleResult)
signal site_captured(site_id: String, new_owner: String)
## Two hostile armies met on a road and fought where they met.
signal road_battle_resolved(attacker: Army, defender: Army, result: BattleResult)
## A hostile army was sent at a town (phase 4 warnings). Everyone hears it;
## the UI shows it when the town is the player's or an ally's.
signal attack_warned(army: Army, town_id: String)
## Win (true) or lose (false) for the player.
signal match_ended(won: bool)
## The player / AI trade board changed (offer posted, lot taken, withdrawn).
signal trade_board_changed
## Issue #232: a town used the Market desk (Sell 10 / Buy 10).
signal market_traded(town_id: String)
## One lot moved on the board (for the strip's bounce and fly).
signal trade_lot_taken(offer: Dictionary, buyer_owner: String, give: String, give_amount: float, want: String, want_amount: float)
## A player/AI trade completed: both sides' whole-gold Market bonuses.
signal trade_completed(offer_id: int, seller_town_id: String, taker_town_id: String, seller_bonus: int, taker_bonus: int)
## A fresh match was created (new_game); live UI clears its board.
signal match_started
signal diplomacy_changed
## Phase B1 map combat: a real-time battle started / ended on the world map.
signal engagement_started(engagement: Engagement)
signal engagement_ended(engagement: Engagement)
## Combat v2 (issue #153): every blow / death in any live fight (callouts, VFX).
signal combat_hit(engagement_id: int, attacker_army: int, defender_army: int, unit_type: String, damage: float, was_counter: bool, tag: String, world_pos: Vector3)
signal combat_casualty(engagement_id: int, killer_army: int, victim_army: int, killer_unit: String, victim_unit: String, world_pos: Vector3)
## A battle report was filed (the player fought or could see the battle).
signal battle_report_filed(report: Dictionary)
## Combat v3 (issue #161): a unit group routed / a commander fell in a live fight.
signal combat_rout(engagement_id: int, army_id: int, unit_type: String, world_pos: Vector3)
signal commander_down(engagement_id: int, army_id: int, killed: bool, world_pos: Vector3)
## A commander was hired, assigned, levelled, wounded, healed or fell.
signal commanders_changed
## A town's field plots changed (raided / burned).
signal fields_changed(town_id: String)
## A hostile raid/capture starts marching on a town (once per send).
signal raid_incoming(target_town_id: String, army_id: int)
signal capture_incoming(target_town_id: String, army_id: int)
## An army was sent: the raid target list / the capture town.
signal raid_launched(army_id: int, targets: Array)
signal capture_launched(army_id: int, target_town_id: String)
## One raided tile finished (gold = base + stolen defender share).
signal tile_raided(town_id: String, plot: int, gold: int)
## A siege broke a town's gate or wall (Town.breach) or the breach was repaired.
signal walls_changed(town_id: String)
## Issue #167 (guided match / tips): an army's stance changed, a town's
## standing ask changed, and UI-only milestones ("report_read", ...).
signal army_stance_changed(army_id: int, stance_id: String)
signal ask_changed(town_id: String, resource: String)
signal ui_milestone(id: String)
## Issue #202 living trade roads.
signal caravan_spawned(caravan: Dictionary)
signal caravan_arrived(caravan: Dictionary)
signal caravan_ambushed(caravan: Dictionary, raider: String, place: String, taken: bool)
signal embargo_changed(by: String, against: String, on: bool)
signal campaign_goals_changed
signal campaign_goal_completed(goal: Dictionary)

## Time controls 1x / 2x / 3x (P pauses). docs/REDESIGN_ARMIES_UI.md 1.8.
## Game speeds on keys 1 / 2 / 3 (data/economy.json "speeds": 1x, 2x, 4x).
var SPEEDS: Array[float] = []
## The player's faction (owner) id. It is also the capital's site id, but
## the town the player manages is `selected_town` (see player_town_id()).
const PLAYER_TOWN := "player"
## Site id of the town the player currently manages (defaults to the capital).
var selected_town: String = PLAYER_TOWN

var towns: Dictionary = {}
var town_order: Array[String] = []
## Neutral forts (Town objects with is_fort): node id -> Town.
var forts: Dictionary = {}
var armies: Array[Army] = []
var roads: RoadGraph
var _next_army_id: int = 1
## Seconds of game time since the match started.
var clock: float = 0.0
var speed: float = 1.0
var paused: bool = false
var rng := RandomNumberGenerator.new()
## Most recent event log lines, oldest first.
var events: Array[String] = []
## "id|id" of army pairs that already fought on the road (no rematches).
var _met: Dictionary = {}
## army id -> {"town": target town id, "skew": fixed ETA skew (Intel)}.
var warnings: Dictionary = {}
var diplomacy := Diplomacy.new()
## Filtered reports kept for the Log. Snapshots stay in the simulation.
var advisor_reports: Array[Dictionary] = []
var _advisor_previous: Dictionary = {}
var _advisor_sample: Dictionary = {}
var _next_advisor_sample: float
var _next_advisor_report: float
## Latest filtered advisor report per AI owner (their own intel level).
var ai_reports: Dictionary = {}
var difficulty: String = "normal"
## Active AI rivals (New Game option, 1-3). The rest stay dormant.
var ai_count: int = 3
## Seed the current match was started with (Restart replays it).
var match_seed: int = 0
var map_style: String = MapGen.CLASSIC
var map_size: String = MapGen.NORMAL
## The original layout (including scenery) stays intact through the match.
var map_data: Dictionary = {}
## Forest tracks charted by player armies. Map-wide intel also reveals them.
var scouted_tracks: Dictionary = {}
## One AiController per AI town id (phase 4). Off in tests unless enabled.
var ai: Dictionary = {}
var ai_enabled: bool = false
## Challenge 1: "legacy" | "utility" for new controllers; "" uses
## data/ai.json planner.mode. The harness sets it with --planner.
var planner_mode_override: String = ""
## Challenge 1 (--ai-trace): print each lord's chosen goal and score.
var ai_trace: bool = false
var match_over: bool = false
## Player match stats for the end screen.
var stats: Dictionary = {}
## Market-tier config (trader limits, trade-bonus shares/caps).
var market := Market.new()
## The global standing-ask order book (Market v3).
var order_book := OrderBook.new()
## Issue #202: caravans, escorts, ambushes and embargoes on the trade roads.
var trade_roads := TradeRoads.new()
## Live player-to-player resource offers. Each: {id, owner, town_id, from,
## give, give_amount, give_per_lot, accepts: [{res, per_lot}], want,
## want_per_lot, lot_size, lots_total, lots_left, trader_level, created_at}.
## Resource-for-resource only; the give side is escrowed. No expiry.
var trade_offers: Array[Dictionary] = []
var _next_trade_offer_id: int = 1
## Next game time the Bank matchmaker scans the board (every 5s).
var _next_trade_match_at: float = 5.0
## AI town id -> next game time its standing asks may be refreshed (30s).
var _ai_ask_at: Dictionary = {}
## Raid-reward bookkeeping: owner -> Array of game times a raid arrived.
var _raid_events: Dictionary = {}
## Set by the main menu / ?stress=1: the main scene opens the 300-unit FPS test.
var stress_test: bool = false
## Tutorial hints already shown this session.
var tutorial_done: bool = false
## Issue #167: the next match runs the guided objective chain (menu "Guided Match").
var guided_match: bool = false
var campaign := Campaign.new()
## Real-time battles on the map (Phase B1).
var engagements: Array[Engagement] = []
var _next_engagement_id: int = 1
## Combat v2 battle reports, newest last (combat.json reports.keep).
var battle_reports: Array[Dictionary] = []
## Combat v3 (issue #161): every commander of the match (alive or fallen).
var commanders: Array[Commander] = []
var _next_commander_id: int = 1
## town id -> commanders hired there (free first one included).
var _commanders_hired: Dictionary = {}
## Where the most recent battle started (Space jumps there).
## Issue #170: engagement id -> recent notable hits for the battle panel:
## [{"t", "text", "n"}] (newest last, Tactics panel.recent_events long).
var battle_feed: Dictionary = {}
var latest_battle_pos: Vector3 = Vector3.ZERO
var has_latest_battle: bool = false
## Where the camera looks (set by the main scene every frame). Engagements
## farther than far_view_distance run the FAR sim at 5 Hz (docs 1.7).
## Issue #170: true right after a save was loaded (main.gd announces it).
var loaded_from_save: bool = false
var view_point: Vector3 = Vector3.ZERO
var has_view: bool = false


func _ready() -> void:
	SPEEDS.clear()
	for v: Variant in (Defs.econ("speeds") as Array):
		SPEEDS.append(float(v))
	_connect_quiet()
	new_game()


## Production multiplier for a town owner (player 1.0; AI by difficulty).
func production_mult_for(owner: String) -> float:
	if owner == PLAYER_TOWN:
		return 1.0
	return Difficulty.ai_income(difficulty)


func new_game(seed_value: int = -1, p_difficulty: String = "", p_ai_count: int = -1,
		p_map_style: String = MapGen.CLASSIC, p_map_size: String = MapGen.NORMAL,
		mission_id: String = "", skip_story: bool = false) -> void:
	campaign = Campaign.new()
	campaign.mission_id = mission_id
	campaign.story_skipped = skip_story
	var mission: Dictionary = campaign.definition()
	var roster: Dictionary = mission.get("rivals", {})
	if p_difficulty != "":
		difficulty = p_difficulty
	if p_ai_count >= 0:
		ai_count = clampi(p_ai_count, 1, 3)
	if seed_value < 0:
		rng.randomize()
		seed_value = rng.randi() % 1000000
	match_seed = seed_value
	_reset_determinism(mission_id, skip_story)
	allow_loose_units = false
	map_style = p_map_style if p_map_style in MapGen.STYLES else MapGen.CLASSIC
	map_size = p_map_size if map_style != MapGen.CLASSIC and p_map_size in MapGen.SIZES else MapGen.NORMAL
	map_data = MapGen.generate(match_seed, map_style, map_size, ai_count, roster)
	scouted_tracks.clear()
	rng.seed = seed_value
	clock = 0.0
	events.clear()
	_log_last_text = ""
	_log_last_at = -1000.0
	_log_repeat = 1
	_met.clear()
	engagements.clear()
	battle_reports.clear()
	commanders.clear()
	_next_commander_id = 1
	_commanders_hired.clear()
	battle_feed.clear()
	_next_engagement_id = 1
	has_latest_battle = false
	latest_battle_pos = Vector3.ZERO
	warnings.clear()
	diplomacy = Diplomacy.new()
	market = Market.new()
	order_book.reset()
	trade_roads.reset(seed_value)
	trade_offers.clear()
	_next_trade_offer_id = 1
	_next_trade_match_at = 5.0
	_ai_ask_at.clear()
	_raid_events.clear()
	match_over = false
	stats = {"battles_won": 0, "battles_lost": 0, "units_trained": 0, "units_lost": 0, "gathered": 0.0}
	towns.clear()
	town_order.clear()
	roads = RoadGraph.from_dict(map_data)
	for t: Dictionary in map_data["towns"]:
		var town := Town.create_start(t["id"], t["name"], t["owner"], Color(t["color"]), bool(t.get("capital", true)))
		if town.owner == PLAYER_TOWN:
			Campaign.apply_start(town, mission.get("start", {}))
		towns[town.id] = town
		town_order.append(town.id)
	for id: String in town_order:
		order_book.ensure_town(id)
	forts.clear()
	armies.clear()
	_next_army_id = 1
	for f: Dictionary in (map_data["forts"] if MapGen.forts_enabled() else []):
		var node: Dictionary = roads.nodes[f["id"]]
		var fort: Dictionary = mission.get("fort_start", {}).get(f["id"], {})
		forts[f["id"]] = Town.create_fort(f["id"], node["name"],
			fort.get("garrison", f["garrison"]), int(fort.get("wall", f["wall"])))
	update_production_bonuses()
	ai.clear()
	var active: int = 0
	for id: String in town_order:
		var t: Town = towns[id]
		t.production_mult = production_mult_for(t.owner)
		if t.owner != PLAYER_TOWN and t.owner != "neutral":
			_scale_start_units(t)
			Campaign.apply_start(t, mission.get("rival_start", {}).get(t.owner, {}))
			# New Game "AI count": rivals past the count stay dormant (they
			# grow and hold their walls but never form armies or march).
			if active < ai_count:
				var controller := AiController.new(id, t.owner)
				if roster.has(t.owner):
					controller.personality = Defs.ai["personalities"][roster[t.owner]]
				ai[id] = controller
				active += 1
	selected_town = PLAYER_TOWN
	advisor_reports.clear()
	ai_reports.clear()
	_advisor_previous = _take_advisor_snapshot()
	_advisor_sample = {}
	_next_advisor_report = float(Intel.config()["report_interval_s"])
	_next_advisor_sample = _next_advisor_report - float(Intel.config()["report_delay_s"])
	_arc_reset()
	if campaign.active():
		for owner: String in mission.get("relations", {}):
			diplomacy.change(PLAYER_TOWN, owner, int(mission["relations"][owner]))
		campaign.update(_campaign_facts())
		_campaign_say("start")
	match_started.emit()
	trade_board_changed.emit()


## Issue #167: difficulty scales an AI town's starting garrison (at least 1 of each).
func _scale_start_units(t: Town) -> void:
	var m: float = Difficulty.mult("ai_start_units", difficulty)
	if is_equal_approx(m, 1.0):
		return
	for u: String in t.units.keys():
		var n: int = int(t.units[u])
		if n > 0:
			t.units[u] = maxi(1, roundi(n * m))


func map_extent() -> float:
	return float(map_data.get("extent", MapGen.BASE_EXTENT))


func town(id: String) -> Town:
	return towns.get(id)


## Whole gold coins in a town's treasury (0 when unknown).
func gold_of(town_id: String) -> int:
	return Treasury.gold(town(town_id))


## Town or fort at a road node, or null.
func site(id: String) -> Town:
	if towns.has(id):
		return towns[id]
	return forts.get(id)


func army(army_id: int) -> Army:
	for a: Army in armies:
		if a.id == army_id:
			return a
	return null


## The town the player manages now: the selected town while the player holds
## it, else the capital, else any town the player still holds. Build, Train,
## the top bar and spending all use it, never a town the player lost.
func player_town() -> Town:
	return town(player_town_id())


func player_town_id() -> String:
	var t: Town = town(selected_town)
	if t != null and t.owner == PLAYER_TOWN:
		return selected_town
	var fallback: String = ""
	if town(PLAYER_TOWN) != null and town(PLAYER_TOWN).owner == PLAYER_TOWN:
		fallback = PLAYER_TOWN
	else:
		for id: String in town_order:
			if (towns[id] as Town).owner == PLAYER_TOWN:
				fallback = id
				break
	if fallback == "":
		# Every town lost: keep the last one so the UI still has something to show.
		return selected_town
	_set_selected_town(fallback)
	return fallback


## Switches the managed town. Only towns the player owns can be selected.
func select_player_town(town_id: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("select_player_town", [town_id])
	var t: Town = town(town_id)
	if t == null or t.is_fort or t.owner != PLAYER_TOWN:
		return false
	_set_selected_town(town_id)
	return true


func _set_selected_town(town_id: String) -> void:
	if selected_town == town_id:
		return
	selected_town = town_id
	player_town_changed.emit(town_id)


func owner_name(owner: String) -> String:
	# Leftover saves used this owner; never show the word "Bandits".
	if owner == "bandits":
		return "Rebels"
	return String(Defs.map.get("owners", {}).get(owner, owner))


## Neutral sites, leftover bandit saves, peasant rebels and foreign hosts.
static func is_npc_faction(o: String) -> bool:
	return o == "" or o == "neutral" or o == "bandits" or o == "rebels" or o == "invaders"


func set_speed(value: float) -> void:
	speed = value
	speed_changed.emit(speed)


func request_upgrade(town_id: String, target: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("request_upgrade", [town_id, target])
	var t: Town = town(town_id)
	if t == null or not campaign_build_allowed(t, t.building_of(target)) or not t.start_upgrade(target):
		return false
	build_started.emit(town_id, target)
	resources_changed.emit(town_id)
	return true


## Queue chip [x]: cancels a queued build and refunds it.
func cancel_upgrade(town_id: String, index: int) -> bool:
	var t: Town = town(town_id)
	if t == null or not t.cancel_upgrade(index):
		return false
	resources_changed.emit(town_id)
	return true


## Queue chip [x]: cancels research `index` and refunds it.
func cancel_research(town_id: String, index: int) -> bool:
	var t: Town = town(town_id)
	if t == null or index < 0 or index >= t.research_queue.size():
		return false
	var cost: Dictionary = t.research_queue[index].get("cost", {})
	for r: String in cost:
		t.credit(r, float(cost[r]))
	t.research_queue.remove_at(index)
	resources_changed.emit(town_id)
	return true


## Repairs a burned plot building (queued, the repair share of the town's
## raid downtime after the smoulder).
func request_repair(town_id: String, index: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("request_repair", [town_id, index])
	var t: Town = town(town_id)
	if t == null or not t.repair_plot(index):
		return false
	build_started.emit(town_id, Town.plot_target(index))
	resources_changed.emit(town_id)
	return true


## Builds `building_id` on empty plot `index`.
func request_build(town_id: String, index: int, building_id: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("request_build", [town_id, index, building_id])
	var t: Town = town(town_id)
	if t == null or not campaign_build_allowed(t, building_id) or not t.start_build(index, building_id):
		return false
	build_started.emit(town_id, Town.plot_target(index))
	fields_changed.emit(town_id)
	resources_changed.emit(town_id)
	return true


## Demolishes the building on plot `index` (free, refunds 50% wood and stone).
func request_demolish(town_id: String, index: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("request_demolish", [town_id, index])
	var t: Town = town(town_id)
	if t == null or not t.demolish(index):
		return false
	fields_changed.emit(town_id)
	resources_changed.emit(town_id)
	return true


## Queue training. `spawn_to` is "garrison" or a formed army id; "" uses the
## town's last-used destination (auto-creating the first army when none exists).
## `at_building` (the Train screen opened from a military building) refuses
## any unit that building does not train. Until Military Intelligence a
## player batch always joins the one army: "garrison" falls back to it.
func request_training(town_id: String, unit_id: String, count: int, spawn_to: String = "", at_building: String = "") -> bool:
	var _cmd_guard: RefCounted = _record_command("request_training", [town_id, unit_id, count, spawn_to, at_building])
	var t: Town = town(town_id)
	if t == null or not campaign.allows("military"):
		return false
	if at_building != "" and Military.training_building(unit_id) != at_building:
		return false
	if spawn_to == "garrison" and not multi_army_unlocked(town_id):
		spawn_to = ""
	var dest: String = spawn_to if spawn_to != "" else default_spawn_to(town_id)
	if not Military.queue_training(t, unit_id, count, dest):
		return false
	t.train_spawn_to = dest
	resources_changed.emit(town_id)
	return true


func cancel_training(town_id: String, building_id: String, index: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("cancel_training", [town_id, building_id, index])
	var t: Town = town(town_id)
	if t == null or not Military.cancel_training(t, building_id, index):
		return false
	resources_changed.emit(town_id)
	return true


func request_research(town_id: String, line: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("request_research", [town_id, line])
	var t: Town = town(town_id)
	if t == null or not campaign.allows("military"):
		return false
	var ok: bool = Intel.start_research(t, line) if Intel.is_research(line) else Military.start_research(t, line)
	if not ok:
		return false
	resources_changed.emit(town_id)
	return true


## Build Population (town centre, issue #144): data/economy.json "population".
func population_cost() -> Dictionary:
	return {"grain": float((Defs.econ("population") as Dictionary)["grain_cost"])}


func population_block_reason(town_id: String) -> String:
	var t: Town = town(town_id)
	if t == null or t.is_fort:
		return "No town"
	if t.population >= int((Defs.econ("population") as Dictionary)["max"]):
		return "Population full (%d)" % t.population
	if not t.can_afford(population_cost()):
		return "Not enough resources"
	return ""


## Spends grain and adds one citizen to the town. False when blocked.
func build_population(town_id: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("build_population", [town_id])
	if population_block_reason(town_id) != "":
		return false
	var t: Town = town(town_id)
	var cost: Dictionary = population_cost()
	t.stock["grain"] = float(t.stock["grain"]) - float(cost["grain"])
	t.population += 1
	resources_changed.emit(town_id)
	if t.owner == PLAYER_TOWN:
		log_event("%s grows: population %d" % [t.display_name, t.population])
	return true


## Gold a launch costs: RAID 2g + 0.2g/unit (1g per 5 units), CAPTURE
## 15g + 0.5g/unit; the whole total rounds up. Every other mode is free.
static func send_cost_gold(p_units: Dictionary, mode: Army.Mode) -> int:
	var key: String = ""
	if mode == Army.Mode.RAID:
		key = "raid"
	elif mode == Army.Mode.CAPTURE:
		key = "capture"
	if key == "":
		return 0
	var cfg: Dictionary = Defs.econ("army_send_cost").get(key, {})
	var base: Variant = cfg.get("base", 0)
	var per_unit: Variant = cfg.get("per_unit", 0)
	var units: int = Town.count_units(p_units)
	var amount: float = 0.0
	if base is Dictionary:
		amount = float((base as Dictionary).get("gold", 0.0))
	else:
		amount = float(base)
	if per_unit is Dictionary:
		amount += float((per_unit as Dictionary).get("gold", 0.0)) * float(units)
	else:
		amount += float(per_unit) * float(units)
	return int(ceili(amount - 0.000001)) if amount > 0.0 else 0


## "" when the sending town can pay, else "Needs Ng".
## Issue #191: joint attacks share supply: their launch costs this share.
var march_cost_mult: float = 1.0


func send_cost_block_reason(from_town: String, p_units: Dictionary, mode: Army.Mode) -> String:
	var cost: int = ceili(send_cost_gold(p_units, mode) * march_cost_mult)
	if cost <= 0:
		return ""
	var t: Town = town(from_town)
	if t == null:
		return "No town"
	if not Treasury.can_pay(t, cost):
		return "Needs %s" % Currency.format(cost - Treasury.gold(t))
	return ""


func _pay_send_cost(from_town: String, p_units: Dictionary, mode: Army.Mode) -> bool:
	var cost: int = ceili(send_cost_gold(p_units, mode) * march_cost_mult)
	if cost <= 0:
		return true
	var t: Town = town(from_town)
	if t == null or not Treasury.pay(t, cost):
		return false
	if t.owner == PLAYER_TOWN:
		log_event("%s launch: -%s from %s" % [Army.MODE_NAMES[mode], Currency.format(cost), t.display_name])
	resources_changed.emit(from_town)
	return true


## "" when the army can be sent, otherwise a short reason for the UI.
func send_block_reason(from_town: String, target: String, p_units: Dictionary, mode: Army.Mode) -> String:
	if not campaign.allows("military"):
		return "Armies unlock in a later mission"
	var t: Town = town(from_town)
	var dest: Town = site(target)
	if t == null or dest == null:
		return "Unknown site"
	if from_town == target:
		return "Already there"
	var n: int = 0
	var pool: Dictionary = _formable_units(t)
	for u: String in p_units:
		var c: int = int(p_units[u])
		if c < 0 or c > int(pool.get(u, 0)):
			return "Not enough units"
		n += c
	if n <= 0:
		return "Pick some units"
	if mode == Army.Mode.REINFORCE and dest.owner != t.owner and not diplomacy.allied(dest.owner, t.owner):
		return "Can only reinforce your own or allied sites"
	if (mode == Army.Mode.RAID or mode == Army.Mode.CAPTURE) and dest.owner == t.owner:
		return "That site is yours"
	if (mode == Army.Mode.RAID or mode == Army.Mode.CAPTURE) and diplomacy.allied(dest.owner, t.owner):
		return "Allies can't attack each other"
	if (mode == Army.Mode.RAID or mode == Army.Mode.CAPTURE) and peace_block_reason(t.owner, dest.owner) != "":
		return peace_block_reason(t.owner, dest.owner)
	if mode == Army.Mode.RETURN:
		return "Bad mode"
	if roads.shortest_path(from_town, target).is_empty():
		return "No road"
	var cost_reason: String = send_cost_block_reason(from_town, p_units, mode)
	if cost_reason != "":
		return cost_reason
	return ""


## Takes units out of the garrison and marches them to `target`. RAID and
## CAPTURE go through the order API (RAID / ATTACK orders), so every road and
## outskirts fight they meet is a live Engagement on the map, never instant.
func send_army(from_town: String, target: String, p_units: Dictionary, mode: Army.Mode, burn_fields: bool = false) -> Army:
	var _cmd_guard: RefCounted = _record_command("send_army", [from_town, target, p_units, mode, burn_fields])
	if send_block_reason(from_town, target, p_units, mode) != "":
		return null
	var t: Town = town(from_town)
	var picked: Dictionary = {}
	for u: String in p_units:
		if int(p_units[u]) > 0:
			picked[u] = int(p_units[u])
	_pull_home_units(t, picked)
	Town.add_units(t.units, picked, -1)
	Town.add_units(t.away, picked)
	var a := Army.create(_next_army_id, t.owner, from_town, target, mode, picked, roads)
	_next_army_id += 1
	# Deprecated: every raid burns now. Kept on the field for old saves/UI.
	a.burn_fields = burn_fields and mode == Army.Mode.RAID
	a.raid_targets = []
	armies.append(a)
	if mode == Army.Mode.RAID or mode == Army.Mode.CAPTURE:
		# Stand in the square, then take the matching order (it routes, warns
		# the target and logs). disband_on_return stays true.
		a.station(from_town)
		if not issue_order(a.id, Army.Order.RAID if mode == Army.Mode.RAID else Army.Order.ATTACK, target):
			armies.erase(a)
			Town.add_units(t.away, picked, -1)
			Town.add_units(t.units, picked)
			return null
		army_sent.emit(a)
		resources_changed.emit(from_town)
		return a
	march_ordered.emit(a, false)
	army_sent.emit(a)
	resources_changed.emit(from_town)
	if t.owner == "player":
		log_event("%s sent: %d units to %s, ETA %s" % [a.mode_name(), a.size(), site(target).display_name, format_clock(army_eta(a))])
	return a


## "" when `targets` is a valid multi-target raid from `from_town`: 1-5
## {town_id, plot} outer plots of rival towns, each reachable by road.
func raid_targets_block_reason(from_town: String, targets: Array, p_units: Dictionary = {}) -> String:
	if not campaign.allows("military"):
		return "Armies unlock in a later mission"
	var max_targets: int = int(Defs.econ("raid_max_targets"))
	if targets.is_empty():
		return "Pick at least one tile"
	if targets.size() > max_targets:
		return "At most %d raid tiles" % max_targets
	var seen: Dictionary = {}
	var first_town: String = ""
	var home: Town = town(from_town)
	if home == null:
		return "No town"
	for raw: Variant in targets:
		if not (raw is Dictionary):
			return "Bad target"
		var tgt: Dictionary = raw
		var town_id: String = String(tgt.get("town_id", ""))
		var plot: int = int(tgt.get("plot", -1))
		var dest: Town = site(town_id)
		if dest == null or dest.is_fort:
			return "Outer plots of towns only"
		if dest.owner == home.owner or diplomacy.allied(dest.owner, home.owner):
			return "That site is yours"
		if plot < 0 or plot >= dest.plots.size() or bool(dest.plots[plot]["inside"]):
			return "Outer plots only"
		if dest.plots[plot]["building"] == "" or int(dest.plots[plot]["level"]) <= 0:
			return "Empty plot"
		var key: String = "%s:%d" % [town_id, plot]
		if seen.has(key):
			return "Duplicate tile"
		seen[key] = true
		if first_town == "":
			first_town = town_id
		if roads.shortest_path(from_town, town_id).is_empty():
			return "No road"
	if not p_units.is_empty():
		var reason: String = send_block_reason(from_town, first_town, p_units, Army.Mode.RAID)
		if reason != "":
			return reason
	return ""


## Launches a raid on up to `raid_max_targets` outer plots across towns. The
## send cost is paid once at launch; the army visits them in order and walks
## the roads between towns. Old single-target send_army still works.
func send_raid(from_town: String, targets: Array, p_units: Dictionary) -> Army:
	var _cmd_guard: RefCounted = _record_command("send_raid", [from_town, targets, p_units])
	var reason: String = raid_targets_block_reason(from_town, targets, p_units)
	if reason != "":
		return null
	var t: Town = town(from_town)
	var picked: Dictionary = {}
	for u: String in p_units:
		if int(p_units[u]) > 0:
			picked[u] = int(p_units[u])
	if picked.is_empty():
		return null
	var first_town: String = String((targets[0] as Dictionary)["town_id"])
	Town.add_units(t.units, picked, -1)
	Town.add_units(t.away, picked)
	var a := Army.create(_next_army_id, t.owner, from_town, first_town, Army.Mode.RAID, picked, roads)
	_next_army_id += 1
	for raw: Variant in targets:
		var tgt: Dictionary = raw
		a.raid_targets.append({"town_id": String(tgt["town_id"]), "plot": int(tgt["plot"])})
	armies.append(a)
	a.station(from_town)
	if not issue_order(a.id, Army.Order.RAID, first_town):
		armies.erase(a)
		Town.add_units(t.away, picked, -1)
		Town.add_units(t.units, picked)
		return null
	army_sent.emit(a)
	resources_changed.emit(from_town)
	return a


## Changes an existing army to a multi-target raid (cost paid once here).
func issue_raid(army_id: int, targets: Array) -> bool:
	var _cmd_guard: RefCounted = _record_command("issue_raid", [army_id, targets])
	var a: Army = army(army_id)
	if a == null:
		return false
	var reason: String = raid_targets_block_reason(a.origin, targets)
	if reason != "":
		return false
	if order_block_reason(a.id, Army.Order.RAID, String((targets[0] as Dictionary)["town_id"])) != "":
		return false
	a.raid_targets.clear()
	for raw: Variant in targets:
		var tgt: Dictionary = raw
		a.raid_targets.append({"town_id": String(tgt["town_id"]), "plot": int(tgt["plot"])})
	return issue_order(a.id, Army.Order.RAID, String((targets[0] as Dictionary)["town_id"]))


func _warn(a: Army, target: String) -> void:
	var victim: String = (towns[target] as Town).owner
	warnings[a.id] = {"town": target, "skew": Intel.roll_skew(rng)}
	diplomacy.on_raid(a.owner, victim, all_owners())
	diplomacy_changed.emit()
	if watches(PLAYER_TOWN, target):
		log_event("WARNING: %s" % Intel.describe(intel_report(a.id, PLAYER_TOWN), owner_name(a.owner)))
	attack_warned.emit(a, target)


func all_owners() -> Array[String]:
	var out: Array[String] = []
	for id: String in town_order:
		if not out.has((towns[id] as Town).owner):
			out.append((towns[id] as Town).owner)
	for start: Dictionary in map_data["towns"]:
		var o: String = start["owner"]
		if o != "neutral" and not out.has(o):
			out.append(o)
	return out


## True when `viewer` gets warnings about attacks on `town_id` (owns it or is allied).
func watches(viewer: String, town_id: String) -> bool:
	var t: Town = site(town_id)
	return t != null and (t.owner == viewer or diplomacy.allied(t.owner, viewer))


## Best intel across the viewer's towns and direct allies: the Watchtower
## level, raised to 4 / 5 by Spy Network / Royal Cartographers research.
func intel_level(viewer: String) -> int:
	var owners: Array[String] = diplomacy.allies_of(viewer)
	owners.append(viewer)
	var best: int = 0
	for id: String in town_order:
		var tt: Town = towns[id]
		if owners.has(tt.owner):
			best = maxi(best, Intel.town_level(tt))
	return best


## L4 inspect of an enemy town or fort (see Intel.inspect), or {} when the
## viewer's intel is too low or the site is its own.
func inspect_town(site_id: String, viewer: String = PLAYER_TOWN) -> Dictionary:
	var t: Town = site(site_id)
	if t == null or t.owner == viewer or intel_level(viewer) < int(Intel.config()["inspect_level"]):
		return {}
	return Intel.inspect(t)


## Intel dictionary (see Intel.report) on a warned army, or {}.
func intel_report(army_id: int, viewer: String) -> Dictionary:
	var a: Army = army(army_id)
	if a == null or not warnings.has(army_id) or not watches(viewer, warnings[army_id]["town"]):
		return {}
	var w: Dictionary = warnings[army_id]
	var t: Town = site(w["town"])
	var level: int = intel_level(viewer)
	var r: Dictionary = Intel.report(a, level, t.unit_count(), float(w["skew"]))
	r["eta"] = army_eta(a) * (1.0 if level >= 1 else float(w["skew"]))
	r["town"] = w["town"]
	return r


## Active hostile armies heading for towns `viewer` watches.
func warnings_for(viewer: String) -> Array[Army]:
	var out: Array[Army] = []
	for id: int in warnings:
		var a: Army = army(id)
		if a != null and a.mode != Army.Mode.RETURN and watches(viewer, warnings[id]["town"]):
			out.append(a)
	return out


## Enemy sightings extend from town outskirts and the viewer's territory.
## Alliance intel raises the range, which is measured from the viewer's sites.
func _visible_road_nodes(viewer: String, level: int) -> Dictionary:
	var config: Dictionary = Intel.config()
	var territory: Array[String] = []
	for id: String in town_order:
		if town(id).owner == viewer:
			territory.append(id)
	for id: String in forts:
		if site(id).owner == viewer:
			territory.append(id)
	var nodes: Dictionary = roads.nodes_within(town_order, int(config["base_road_hops"]))
	var hops: Array = config["territory_road_hops"]
	nodes.merge(roads.nodes_within(territory, int(hops[clampi(level, 0, hops.size() - 1)])))
	return nodes


func track_charted(from: String, to: String) -> bool:
	return scouted_tracks.has(RoadGraph.edge_key(from, to)) \
		or intel_level(PLAYER_TOWN) >= int(Intel.config()["map_wide_level"])


func _army_in_sight(a: Army, viewer: String, nodes: Dictionary) -> bool:
	if a.owner == viewer:
		return true
	if a.off_road:
		var battle: Engagement = engagement(a.engagement_id)
		if battle != null and battle.site_id != "":
			return towns.has(battle.site_id) or nodes.has(battle.site_id)
	var position: Vector3 = a.position(roads)
	for id: String in town_order:
		if Outskirts.in_ring(roads.position_of(id), position):
			return true
	return Intel.road_army_visible(a, roads, nodes)


func army_visible(a: Army, viewer: String) -> bool:
	if a == null:
		return false
	var level: int = intel_level(viewer)
	return level >= int(Intel.config()["map_wide_level"]) or _army_in_sight(a, viewer, _visible_road_nodes(viewer, level))


func visible_armies(viewer: String) -> Array[Army]:
	var level: int = intel_level(viewer)
	if level >= int(Intel.config()["map_wide_level"]):
		return armies.duplicate()
	var nodes: Dictionary = _visible_road_nodes(viewer, level)
	var out: Array[Army] = []
	for a: Army in armies:
		if _army_in_sight(a, viewer, nodes):
			out.append(a)
	return out


func engagement_visible(e: Engagement, viewer: String) -> bool:
	var level: int = intel_level(viewer)
	if level >= int(Intel.config()["map_wide_level"]):
		return true
	var nodes: Dictionary = _visible_road_nodes(viewer, level)
	if e.site_id != "" and nodes.has(e.site_id):
		return true
	for side: Array in e.sides:
		for a: Army in side:
			if not e.left.has(a.id) and _army_in_sight(a, viewer, nodes):
				return true
	return false


## Defender choice "Meet on road": intercept warned army `army_id` at `node_id`
## with units from the threatened town (or another town the owner holds).
func meet_on_road(army_id: int, node_id: String, p_units: Dictionary, from_town: String = "") -> Army:
	if not warnings.has(army_id):
		return null
	if from_town == "":
		from_town = warnings[army_id]["town"]
	return intercept(army_id, from_town, node_id, p_units)


func recall_army(army_id: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("recall_army", [army_id])
	var a: Army = army(army_id)
	if a == null:
		return false
	if not a.recall():
		return false
	army_recalled.emit(a)
	if a.owner == PLAYER_TOWN:
		var who: String = a.name if a.name != "" else "Army"
		var carried: int = int(a.loot.get("gold", 0))
		if carried > 0:
			log_event("%s recalled — returning with +%s" % [who, Currency.format(carried)])
		else:
			log_event("%s recalled — returning home" % who)
	return true


func update_production_bonuses() -> void:
	var per: float = float(Defs.mil("fort_production_bonus"))
	for id: String in town_order:
		var t: Town = towns[id]
		var held: int = 0
		for f: String in forts:
			if t.owner != "neutral" and (forts[f] as Town).owner == t.owner:
				held += 1
		t.production_bonus = per * held


## Issue #217: live play advances the sim in fixed TICK steps, never by the
## frame delta, so the same commands on the same ticks give the same match.
func _process(delta: float) -> void:
	if paused:
		return
	_tick_acc += delta * speed
	var n: int = 0
	while _tick_acc >= TICK - 0.0000001 and n < MAX_TICKS_PER_FRAME:
		_tick_acc -= TICK
		advance_tick()
		n += 1
		if paused:
			_tick_acc = 0.0
			break
	if n >= MAX_TICKS_PER_FRAME:
		# A very slow frame: drop the backlog instead of spiralling.
		_tick_acc = 0.0


## Advances the world by dt seconds of game time.
func step(dt: float) -> void:
	var was_in: bool = _in_step
	_in_step = true
	_step_body(dt)
	_in_step = was_in


func _step_body(dt: float) -> void:
	var remaining: float = dt
	if campaign.active():
		var left: float = campaign.time_left(clock)
		if left == 0.0:
			_campaign_step()
			return
		if left > 0.0:
			remaining = minf(dt, left)
	while remaining > 0.0 and not match_over:
		var boundary: float = _next_advisor_sample if _advisor_sample.is_empty() else _next_advisor_report
		if campaign.active() and clock < campaign.check_at and campaign.check_at < boundary:
			var slice: float = minf(remaining, campaign.check_at - clock)
			_step_world(slice)
			remaining -= slice
			continue
		var until_boundary: float = boundary - clock
		# Snap very small floating-point errors at the boundary (e.g. 60 FPS).
		if remaining < until_boundary - 0.00000001:
			_step_world(remaining)
			return
		_step_world(until_boundary)
		remaining -= until_boundary
		if match_over:
			return
		if _advisor_sample.is_empty():
			_advisor_sample = _take_advisor_snapshot()
			# L5 live reports sample and deliver at the same moment.
			if _next_advisor_report <= clock + 0.00000001:
				_deliver_advisor_report()
		else:
			_deliver_advisor_report()


func _take_advisor_snapshot() -> Dictionary:
	var sites: Array[Town] = []
	for id: String in town_order:
		sites.append(town(id))
	for id: String in forts:
		sites.append(site(id))
	return AdvisorReport.snapshot(clock, all_owners(), sites, armies, engagements, diplomacy)


func _deliver_advisor_report() -> void:
	var level: int = intel_level(PLAYER_TOWN)
	var live: bool = level >= int(Intel.config()["live_level"])
	if live or _advisor_sample.is_empty():
		_advisor_sample = _take_advisor_snapshot()
	var intents: Array[String] = []
	if live:
		intents = ai_intents()
	var report: Dictionary = AdvisorReport.reveal(_advisor_sample, _advisor_previous, PLAYER_TOWN, level, clock,
		_report_towns(PLAYER_TOWN, level), intents)
	for id: String in ai:
		var owner: String = (ai[id] as AiController).owner
		var lv: int = intel_level(owner)
		ai_reports[owner] = AdvisorReport.reveal(_advisor_sample, _advisor_previous, owner, lv, clock)
	_advisor_previous = _advisor_sample
	_advisor_sample = {}
	if live:
		_schedule_live_reports(clock)
	else:
		_next_advisor_report += float(Intel.config()["report_interval_s"])
		_next_advisor_sample = _next_advisor_report - float(Intel.config()["report_delay_s"])
	advisor_reports.append(report)
	log_event("Advisor report available")
	advisor_report_delivered.emit(report)


## L5 (Royal Cartographers): live reports every live_report_interval_s. The
## sample is taken at delivery, so there is no delay.
func _schedule_live_reports(from: float) -> void:
	_next_advisor_report = minf(_next_advisor_report, from + float(Intel.config()["live_report_interval_s"])) \
		if _next_advisor_report > from else from + float(Intel.config()["live_report_interval_s"])
	_advisor_sample = {}
	_next_advisor_sample = _next_advisor_report


## L4 town intel for every rival town of `viewer`, or [] below L4.
func _report_towns(viewer: String, level: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if level < int(Intel.config()["inspect_level"]):
		return out
	for id: String in town_order:
		var t: Town = towns[id]
		if t.owner != viewer and t.owner != "neutral":
			out.append(Intel.inspect(t))
	return out


## L5 AI intent lines, e.g. "The Warlord plans to raid Greywatch".
func ai_intents() -> Array[String]:
	var out: Array[String] = []
	for id: String in ai:
		var c: AiController = ai[id]
		if towns_held(c.owner) == 0:
			continue
		var line: String = c.intent_text()
		if line != "":
			out.append(line)
	return out


func _step_world(dt: float) -> void:
	if match_over:
		return
	clock += dt
	_heal_commanders(dt)
	var pt: Town = player_town()
	if pt != null and pt.owner == PLAYER_TOWN:
		var prod: Dictionary = Economy.production(pt)
		for r: String in prod:
			stats["gathered"] = float(stats["gathered"]) + float(prod[r]) * dt / 60.0
	var _t: int = SimProfiler.now()
	for id: String in town_order:
		var t: Town = towns[id]
		var pop_before: int = t.population
		var deserted: Array[String] = Economy.tick(t, dt, rng)
		if t.owner == PLAYER_TOWN and t.population < pop_before:
			log_event("%s: a citizen starved (population %d, grain empty)" % [t.display_name, t.population])
		for u: String in deserted:
			unit_deserted.emit(id, u)
		if t.owner == PLAYER_TOWN and not deserted.is_empty():
			log_event("%s: %s deserted (grain or wages empty)" % [t.display_name, _unit_counts_text(deserted)])
		for entry: Dictionary in t.advance_queue(dt):
			build_finished.emit(id, entry["target"], int(entry["to_level"]))
			if t.owner == PLAYER_TOWN:
				var name: String = String(Defs.building(String(entry.get("building", ""))).get("name", "Building"))
				if bool(entry.get("repair", false)):
					log_event("Repair complete: %s" % name)
				else:
					log_event("%s L%d complete" % [name, int(entry["to_level"])])
		for done: Dictionary in Military.advance_training(t, dt * t.life_train):
			_assign_trained(t, String(done["unit"]), int(done["count"]), String(done.get("spawn_to", "")))
			training_finished.emit(id, done["unit"], int(done["count"]))
			if t.owner == PLAYER_TOWN:
				stats["units_trained"] = int(stats["units_trained"]) + int(done["count"])
			if t.owner == "player":
				log_event("Training complete: %d %s" % [int(done["count"]), Defs.unit(done["unit"])["name"]])
		for r: Dictionary in Military.advance_research(t, dt):
			research_finished.emit(id, r["line"], int(r["to_tier"]))
			if t.owner == "player":
				if Intel.is_research(String(r["line"])):
					log_event("Research complete: %s (intel L%d)" % [Military.research_name(r["line"]), intel_level(PLAYER_TOWN)])
				else:
					log_event("Research complete: %s tier %d" % [Military.research_name(r["line"]), int(r["to_tier"])])
			if Intel.is_research(String(r["line"])) and intel_level(PLAYER_TOWN) >= int(Intel.config()["live_level"]) \
					and _next_advisor_sample != _next_advisor_report:
				_schedule_live_reports(clock)
		resources_changed.emit(id)
	if SimProfiler.enabled:
		SimProfiler.lap("towns_economy_queues", _t)
	_t = SimProfiler.now()
	_assign_step()
	_life_step(dt)
	_siege_step(dt)
	_step_trade_maintenance()
	trade_roads.step(dt)
	if ai_enabled and campaign.allows("diplomacy"):
		trade_roads.ai_step(lords(), _is_ai_lord)
	if SimProfiler.enabled:
		SimProfiler.lap("life_siege_trade", _t)
	_t = SimProfiler.now()
	_step_armies(dt)
	for id: int in warnings.keys():
		var w: Army = army(id)
		if w == null or w.mode == Army.Mode.RETURN:
			warnings.erase(id)
	if SimProfiler.enabled:
		SimProfiler.lap("armies_battles", _t)
	_t = SimProfiler.now()
	if ai_enabled:
		for id: String in ai:
			(ai[id] as AiController).update(dt)
	if SimProfiler.enabled:
		SimProfiler.lap("ai_controllers", _t)
	_t = SimProfiler.now()
	_arc_step(dt)
	if SimProfiler.enabled:
		SimProfiler.lap("arc_events_crowns", _t)
	if campaign.active():
		_campaign_step()


## Sends a defending army from `from_town` to wait at road node `node_id` so
## the incoming army `army_id` runs into it there (phase 4 "meet on road").
func intercept(army_id: int, from_town: String, node_id: String, p_units: Dictionary) -> Army:
	var t: Town = town(from_town)
	if t == null or not roads.nodes.has(node_id) or army(army_id) == null:
		return null
	var picked: Dictionary = {}
	for u: String in p_units:
		var c: int = int(p_units[u])
		if c < 0 or c > int(t.units.get(u, 0)):
			return null
		if c > 0:
			picked[u] = c
	if picked.is_empty() or roads.shortest_path(from_town, node_id).is_empty():
		return null
	Town.add_units(t.units, picked, -1)
	Town.add_units(t.away, picked)
	var a := Army.create(_next_army_id, t.owner, from_town, node_id, Army.Mode.INTERCEPT, picked, roads)
	_next_army_id += 1
	a.intercept_army = army_id
	armies.append(a)
	army_sent.emit(a)
	resources_changed.emit(from_town)
	if t.owner == "player":
		log_event("Intercept: %d units to %s" % [a.size(), roads.nodes[node_id].get("name", node_id)])
	return a


static func _pair_key(a: Army, b: Army) -> String:
	return "%d|%d" % [mini(a.id, b.id), maxi(a.id, b.id)]


func hostile(a: Army, b: Army) -> bool:
	return a.owner != b.owner and not at_peace(a.owner, b.owner) \
		and not (a.mode == Army.Mode.RETURN and b.mode == Army.Mode.RETURN)


## Hostile armies on the same road edge within road_meet_distance fight a
## ROAD battle where they meet.
func _check_meetings() -> void:
	var reach: float = float(Defs.mil("road_meet_distance"))
	var list: Array[Army] = armies.duplicate()
	for i: int in list.size():
		for j: int in range(i + 1, list.size()):
			var a: Army = list[i]
			var b: Army = list[j]
			if not armies.has(a) or not armies.has(b) or not hostile(a, b) or _met.has(_pair_key(a, b)):
				continue
			if a.size() <= 0 or b.size() <= 0 or a.engagement_id >= 0 or b.engagement_id >= 0:
				continue
			if not _on_road(a) or not _on_road(b):
				continue
			if a.position(roads).distance_to(b.position(roads)) > reach or not Army.share_edge(a, b):
				continue
			_met[_pair_key(a, b)] = true
			# The waiting / homeward army defends; otherwise the older army attacks.
			var att: Army = a
			var def: Army = b
			if a.state == Army.State.HALTED or a.mode == Army.Mode.INTERCEPT or (a.mode == Army.Mode.RETURN and b.mode != Army.Mode.INTERCEPT):
				att = b
				def = a
			_road_battle(att, def)


## Marching or HALTed armies meet on roads; armies standing in a town do not.
static func _on_road(a: Army) -> bool:
	return not a.off_road and (a.state == Army.State.MARCHING or a.state == Army.State.HALTED)


## Road encounter: both armies stop and fight in place in real time.
func _road_battle(att: Army, def: Army) -> void:
	_start_engagement(att, att.position(roads), def, def.position(roads))


func _count_battle(winner: String, loser: String, player_losses: Dictionary) -> void:
	_arc_battle(winner, loser)
	if winner == PLAYER_TOWN:
		stats["battles_won"] = int(stats["battles_won"]) + 1
	elif loser == PLAYER_TOWN:
		stats["battles_lost"] = int(stats["battles_lost"]) + 1
	else:
		return
	stats["units_lost"] = int(stats["units_lost"]) + Town.count_units(player_losses)


func towns_held(owner: String) -> int:
	var n: int = 0
	for id: String in town_order:
		if (towns[id] as Town).owner == owner:
			n += 1
	return n


## The Classic target, scaled to the number of towns on generated maps.
func town_victory_target() -> int:
	var classic_target: int = int(Defs.ai.get("win_towns", 3))
	if map_style == MapGen.CLASSIC:
		return classic_target
	return ceili(float(town_order.size()) * classic_target / (Defs.map["towns"] as Array).size())


## Win by territory. Lose when the last town falls.
func check_match_end() -> void:
	if match_over:
		return
	var held: int = towns_held(PLAYER_TOWN)
	if campaign.active():
		if held == 0:
			campaign.update(_campaign_facts())
			_finish_campaign(false, "defeat")
		return
	if held >= town_victory_target():
		match_over = true
		log_event("Victory! You hold %d towns." % held)
		_arc_classic_end(true)
		match_ended.emit(true)
	elif held == 0:
		match_over = true
		log_event("Defeat. Your last town has fallen.")
		_arc_classic_end(false)
		match_ended.emit(false)


func _remove_army(a: Army) -> void:
	# Beaten or disbanded armies no longer need a warning banner.
	warnings.erase(a.id)
	armies.erase(a)
	if a.commander != null:
		# Combat v3: the commander goes back to the reserve.
		a.commander.army_id = -1
		a.commander = null
		commanders_changed.emit()
	army_removed.emit(a.id)


## Drops `units` from a town's away books only while it is still `owner`'s.
## A captured town has already cleared its old owner's away units.
func _remove_away(home: Town, owner: String, units: Dictionary) -> void:
	if home != null and home.owner == owner:
		Town.add_units(home.away, units, -1)


func _on_arrival(a: Army) -> void:
	if a.reinforce_target >= 0:
		_step_walker(a, 0.0)
		return
	if _siege_relief_arrival(a):
		return
	if a.order != Army.Order.NONE and a.order != Army.Order.ATTACK and a.order != Army.Order.RAID:
		_on_order_reached(a)
		return
	if a.mode == Army.Mode.INTERCEPT:
		# Waits at the node until the incoming army is met or turns back.
		var incoming: Army = army(a.intercept_army)
		if incoming == null or incoming.mode == Army.Mode.RETURN:
			a.turn_home()
		return
	army_arrived.emit(a)
	var home: Town = town(a.origin)
	var dest: Town = site(a.target)
	if a.mode == Army.Mode.RETURN and not a.disband_on_return:
		_arrive_home(a)
		return
	if a.mode == Army.Mode.RETURN:
		if home != null:
			_remove_away(home, a.owner, a.units)
			if home.owner == a.owner:
				Town.add_units(home.units, a.units)
				for r: String in a.loot:
					if r == "gold":
						Treasury.add(home, int(a.loot[r]))
					else:
						home.stock[r] = minf(float(home.stock.get(r, 0.0)) + float(a.loot[r]), Economy.cap(home, r))
			resources_changed.emit(home.id)
		if a.owner == "player":
			log_event("Army home in %s: %d units%s" % [home.display_name, a.size(), _loot_text(a.loot, ", carrying ")])
		_remove_army(a)
		return
	if dest == null:
		a.turn_home()
		return
	if a.mode == Army.Mode.REINFORCE and dest.owner != a.owner and diplomacy.allied(dest.owner, a.owner):
		# Allied reinforcements join the ally's garrison and defend it.
		_remove_away(home, a.owner, a.units)
		Town.add_units(dest.units, a.units)
		if a.owner == PLAYER_TOWN or dest.owner == PLAYER_TOWN:
			log_event("Allied reinforcements reached %s: %d units" % [dest.display_name, a.size()])
		_remove_army(a)
		return
	if dest.owner == a.owner:
		# Reinforce (or the target became ours on the way).
		_remove_away(home, a.owner, a.units)
		Town.add_units(dest.units, a.units)
		if a.owner == "player":
			log_event("Reinforcements arrived at %s: %d units" % [dest.display_name, a.size()])
		_remove_army(a)
		return
	if a.mode == Army.Mode.REINFORCE:
		a.turn_home()
		return
	_battle(a, home, dest)


func _battle(a: Army, home: Town, dest: Town) -> void:
	if a.order == Army.Order.NONE:
		# Legacy armies without an order: give them the matching order so no
		# fight bypasses the live map combat (no instant resolve, no battle view).
		a.order = Army.Order.RAID if a.mode == Army.Mode.RAID else Army.Order.ATTACK
		a.order_target = dest.id
	if a.order == Army.Order.RAID and towns.has(dest.id):
		_begin_raid(a)
		return
	_order_battle(a, home, dest)


static func _loot_text(loot: Dictionary, prefix: String) -> String:
	var parts: PackedStringArray = []
	for r: String in Defs.RESOURCE_IDS:
		if float(loot.get(r, 0.0)) > 0.0:
			parts.append("%d %s" % [int(loot[r]), r])
	return "" if parts.is_empty() else prefix + ", ".join(parts)


## "2 Footman, 1 Spearman" for a list of unit ids, in data order.
static func _unit_counts_text(unit_ids: Array[String]) -> String:
	var counts: Dictionary = {}
	for u: String in unit_ids:
		counts[u] = int(counts.get(u, 0)) + 1
	var parts: PackedStringArray = []
	for u: String in Defs.unit_order:
		if counts.has(u):
			parts.append("%d %s" % [int(counts[u]), String(Defs.unit(u).get("name", u))])
	return ", ".join(parts)


## Issue #170: the same line again within LOG_MERGE_S folds into the last
## entry as "(x3)" (no new toast); the log keeps the newest 50 lines.
const LOG_MERGE_S := 30.0
var _log_last_text: String = ""
var _log_last_at: float = -1000.0
var _log_repeat: int = 1


func log_event(text: String) -> void:
	if text == _log_last_text and clock - _log_last_at <= LOG_MERGE_S and not events.is_empty():
		_log_repeat += 1
		_log_last_at = clock
		events[-1] = "[%s] %s (x%d)" % [format_clock(clock), text, _log_repeat]
		event_log_updated.emit()
		return
	_log_last_text = text
	_log_last_at = clock
	_log_repeat = 1
	var line: String = "[%s] %s" % [format_clock(clock), text]
	events.append(line)
	if events.size() > 50:
		events.remove_at(0)
	event_logged.emit(line)
	event_log_updated.emit()


static func format_clock(seconds: float) -> String:
	var s: int = int(seconds)
	return "%02d:%02d" % [s / 60, s % 60]


# --- Trade and diplomacy (phase 4) -----------------------------------------

## "" when the player can post `give_amt` of `give` with their merchants.
func trade_block_reason(from_town: String, give_amt: float) -> String:
	if not campaign.allows("market"):
		return "The Market unlocks in a later mission"
	var t: Town = town(from_town)
	if t == null or t.level("market") < 1:
		return "Build a Market"
	if give_amt <= 0.0:
		return "Choose an amount"
	if give_amt > Trade.capacity(t):
		return "Merchants carry %d at most" % int(Trade.capacity(t))
	return ""


## Player offer to an AI town: give `give_amt` of `give`, want `want_amt` of `want`.
## Delivered instantly in the prototype. Returns true if the AI accepted.
func propose_trade(from_town: String, to_town: String, give: String, give_amt: float, want: String, want_amt: float) -> bool:
	var _cmd_guard: RefCounted = _record_command("propose_trade", [from_town, to_town, give, give_amt, want, want_amt])
	var a: Town = town(from_town)
	var b: Town = town(to_town)
	if a == null or b == null or a.owner == b.owner or trade_block_reason(from_town, give_amt) != "":
		return false
	if want_amt <= 0.0 or give == want:
		return false
	if float(a.stock.get(give, 0.0)) < give_amt:
		return false
	if not Trade.ai_accepts(b, give, give_amt, want, want_amt, diplomacy.relation(a.owner, b.owner)):
		if a.owner == PLAYER_TOWN:
			log_event("%s declined your offer" % owner_name(b.owner))
		return false
	if not Trade.execute(a, give, give_amt, b, want, want_amt):
		if a.owner == PLAYER_TOWN:
			log_event("%s hasn't room for that trade" % owner_name(b.owner))
		return false
	diplomacy.on_fair_trade(a.owner, b.owner)
	diplomacy_changed.emit()
	if a.owner == PLAYER_TOWN:
		log_event("Trade with %s: %d %s for %d %s" % [owner_name(b.owner), int(give_amt), give, int(want_amt), want])
	resources_changed.emit(from_town)
	return true


func market_swap(town_id: String, give: String, want: String, amount: float) -> bool:
	var _cmd_guard: RefCounted = _record_command("market_swap", [town_id, give, want, amount])
	var t: Town = town(town_id)
	if t == null or not campaign.allows("market") or not Trade.swap(t, give, want, amount):
		return false
	resources_changed.emit(town_id)
	return true


## "" when this town can make the fixed Market swap, else a UI reason.
func market_swap_block_reason(town_id: String, give: String, want: String, amount: float) -> String:
	if not campaign.allows("market"):
		return "The Market unlocks in a later mission"
	return Trade.swap_block_reason(town(town_id), give, want, amount)


# --- Order book (docs section 16 A-C) ---------------------------------------

## Sets a town's standing ask: N units for 1 gold. `reserve` < 0 keeps the
## automatic max(50, 25% of the storage cap) / grain upkeep reserve.
func set_ask(town_id: String, resource: String, ratio: int, reserve: int = -1) -> Dictionary:
	var _cmd_guard: RefCounted = _record_command("set_ask", [town_id, resource, ratio, reserve])
	if not campaign.allows("market"):
		return {}
	var out: Dictionary = order_book.set_ask(town_id, resource, ratio, reserve)
	if not out.is_empty():
		ask_changed.emit(town_id, resource)
	return out


## Live ask for one town and resource: ratio, reserve, stock, available.
func ask_of(town_id: String, resource: String) -> Dictionary:
	return order_book.ask_of(town_id, resource)


## Every ask with stock, cheapest first (highest N).
func order_book_rows(resource: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = order_book.book(resource)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["ratio"]) != int(b["ratio"]):
			return int(a["ratio"]) > int(b["ratio"])
		if int(a["available"]) != int(b["available"]):
			return int(a["available"]) > int(b["available"])
		return String(a["town_id"]) < String(b["town_id"]))
	return rows


## Cheapest ask with stock: {ratio, seller_town_id, seller_name, available}.
## ratio 0 / empty seller when the book is dry.
func market_rate(resource: String) -> Dictionary:
	return order_book.market_rate(resource)


## Market gold value of `amount` units of `resource` (units / market ratio).
func market_value(resource: String, amount: float) -> float:
	return order_book.value(resource, amount)


## Buys from the cheapest seller(s), never above bid L (N >= L); any price
## (L <= 0) also allows the Bank's 1.5g/unit fallback. See OrderBook.buy.
func buy_resource(town_id: String, resource: String, amount: float, max_ratio_bid: int = 0) -> Dictionary:
	var _cmd_guard: RefCounted = _record_command("buy_resource", [town_id, resource, amount, max_ratio_bid])
	if not campaign.allows("market"):
		return {"bought": 0, "gold_spent": 0, "fills": []}
	return order_book.buy(town_id, resource, amount, max_ratio_bid)


# --- Market desk (issue #232): the one player-facing Market ---------------

## Sells `units` (default one lot of 10) of `resource` at the desk price.
## Instant gold. Returns the gold paid, 0 when it could not sell.
func market_sell(town_id: String, resource: String, units: float = -1.0) -> int:
	var _cmd_guard: RefCounted = _record_command("market_sell", [town_id, resource, units])
	var t: Town = town(town_id)
	if t == null or not campaign.allows("market"):
		return 0
	var amount: float = floorf(float(MarketDesk.lot()) if units <= 0.0 else units)
	if amount < 1.0 or not MarketDesk.RESOURCES.has(resource) or float(t.stock.get(resource, 0.0)) < amount:
		return 0
	var gold: int = MarketDesk.sell_gold(resource, amount)
	t.stock[resource] = float(t.stock.get(resource, 0.0)) - amount
	Treasury.add(t, gold)
	if t.owner == PLAYER_TOWN:
		if campaign.active() and t.level("market") > 0:
			campaign.bank_sold[resource] = float(campaign.bank_sold.get(resource, 0.0)) + amount
		log_event("Market: sold %d %s for %s" % [int(amount), resource, Currency.format(gold)])
	resources_changed.emit(town_id)
	market_traded.emit(town_id)
	return gold


## Buys `units` (default one lot of 10) of `resource` at any price: the
## lords' asks first (caravan delivery), then the Bank. See OrderBook.buy.
func market_buy(town_id: String, resource: String, units: float = -1.0) -> Dictionary:
	var amount: float = floorf(float(MarketDesk.lot()) if units <= 0.0 else units)
	var got: Dictionary = buy_resource(town_id, resource, amount, 0)
	if int(got.get("bought", 0)) > 0:
		market_traded.emit(town_id)
	return got


# --- Bank fallback (docs section 16 D) -------------------------------------

## Whole gold the Bank pays for `amount`: 1g per 8 units, floored.
func bank_gain(town_id: String, resource: String, amount: float) -> int:
	if town(town_id) == null:
		return 0
	return Bank.sell_gain(resource, amount)


## "" when the Bank will buy `amount` now, else a short reason.
func bank_block_reason(town_id: String, resource: String, amount: float) -> String:
	if not campaign.allows("market"):
		return "The Bank unlocks in a later mission"
	return Bank.block_reason(town(town_id), resource, amount)


## Sells `amount` to the Bank at 1g per 8 units. Always possible: no Market
## and no volume cap.
func bank_sell(town_id: String, resource: String, amount: float) -> bool:
	var _cmd_guard: RefCounted = _record_command("bank_sell", [town_id, resource, amount])
	var t: Town = town(town_id)
	if t == null or not campaign.allows("market") or not Bank.sell(t, resource, amount):
		return false
	if t.owner == PLAYER_TOWN:
		if campaign.active() and t.level("market") > 0:
			campaign.bank_sold[resource] = float(campaign.bank_sold.get(resource, 0.0)) + amount
		log_event("Bank bought %d %s for %s" % [int(amount), resource, Currency.format(Bank.sell_gain(resource, amount))])
	resources_changed.emit(town_id)
	return true


func bank_max_sell(town_id: String, resource: String) -> float:
	return Bank.max_sell(town(town_id), resource)


## Units above the surplus reserve: max(50, 25% of the storage cap); grain also
## keeps at least two minutes of upkeep.
func bank_surplus_amount(town_id: String, resource: String) -> float:
	return Bank.surplus_amount(town(town_id), resource)


## One-click sale of every resource above its reserve through the Bank.
func bank_sell_surplus(town_id: String) -> bool:
	return bank_sell_surplus_units(town_id) > 0


## One-click "Sell surplus grain": keeps the grain reserve and returns units.
func bank_sell_surplus_grain(town_id: String) -> bool:
	return bank_sell_surplus_grain_units(town_id) > 0


func bank_sell_surplus_grain_units(town_id: String) -> int:
	var _cmd_guard: RefCounted = _record_command("bank_sell_surplus_grain_units", [town_id])
	return bank_sell_surplus_resource_units(town_id, "grain")


## Sell only one resource's surplus (used by the quick grain button).
func bank_sell_surplus_resource_units(town_id: String, resource: String) -> int:
	var t: Town = town(town_id)
	if t == null or not Bank.RESOURCES.has(resource):
		return 0
	var amount: float = floorf(Bank.surplus_amount(t, resource))
	if amount < 1.0:
		return 0
	return int(amount) if bank_sell(town_id, resource, amount) else 0


## The same sale, returning the total units sold (the Bank panel's status).
func bank_sell_surplus_units(town_id: String) -> int:
	var _cmd_guard: RefCounted = _record_command("bank_sell_surplus_units", [town_id])
	var t: Town = town(town_id)
	if t == null:
		return 0
	var sold: int = 0
	for r: String in Bank.RESOURCES:
		sold += bank_sell_surplus_resource_units(town_id, r)
	return sold


## "List surplus" (docs section 16 D): set a standing ask for every resource
## at or above its reserve. Does not sell anything. Returns the rows listed.
func list_surplus(town_id: String, resource: String = "") -> int:
	if not campaign.allows("market"):
		return 0
	var t: Town = town(town_id)
	if t == null:
		return 0
	var rows: Array[String] = []
	if resource == "":
		rows = Bank.RESOURCES.duplicate()
	elif Bank.RESOURCES.has(resource):
		rows = [resource]
	var listed: int = 0
	# Issue #187: List surplus keeps the same small buffer as the AI's asks
	# (economy.json order_book.player_ask_reserve) on wood, stone and iron, so
	# the player can sell as much as a lord; grain keeps its upkeep reserve.
	for r: String in rows:
		var reserve: int = list_reserve(t, r)
		var keep: float = Bank.surplus_reserve(t, r) if reserve < 0 else float(reserve)
		if floorf(float(t.stock.get(r, 0.0)) - keep) < 1.0:
			continue
		order_book.set_ask(town_id, r, OrderBook.suggested_ratio(t, r, reserve), reserve)
		listed += 1
	if listed > 0 and t.owner == PLAYER_TOWN:
		log_event("Listed surplus on the order book: %d resource%s" % [listed, "" if listed == 1 else "s"])
	return listed


## Reserve List surplus keeps for `resource`: order_book.player_ask_reserve
## for wood, stone and iron, -1 (the automatic upkeep reserve) for grain.
static func list_reserve(_t: Town, resource: String) -> int:
	if resource == "grain":
		return -1
	return int(OrderBook.config().get("player_ask_reserve", -1))


## AI asks are refreshed every 30s; `force` skips the gate.
func ai_set_asks(town_id: String, force: bool = false) -> int:
	if not campaign.allows("market"):
		return 0
	var t: Town = town(town_id)
	# Issue #187: an AI-run player town (AI-vs-AI playtest) lists its surplus
	# with the player's List surplus reserve; a human player's asks stay theirs.
	var player: bool = t != null and t.owner == PLAYER_TOWN
	if t == null or (player and not _player_run_by_plain_ai()):
		return 0
	if not force:
		var next: float = float(_ai_ask_at.get(town_id, 0.0))
		if clock + 0.000001 < next:
			return 0
	_ai_ask_at[town_id] = clock + float(OrderBook.config().get("ai_ask_interval_s", 30.0))
	var count: int = 0
	var ask_reserve: int = int(OrderBook.config().get("ai_ask_reserve", -1))
	for r: String in Bank.RESOURCES:
		# Grain keeps its upkeep reserve so AI towns cannot sell themselves
		# into a famine; the other resources use the AI's smaller buffer,
		# which keeps the order book liquid while the player rules stay put.
		var reserve: int = ask_reserve if r != "grain" else -1
		if player:
			reserve = list_reserve(t, r)
		order_book.set_ask(town_id, r, OrderBook.suggested_ratio(t, r, reserve), reserve)
		count += 1
	return count


# --- Trade board (GDD section 7) --------------------------------------------

func trade_offer_limit(level: int) -> int:
	return TradeBoard.max_offers_per_owner(level) + int(map_data.get("extra_trade_offers", 0)) if level > 0 else 0


func trader_level(town_id: String) -> int:
	return TradeBoard.trader_level(town(town_id))


func trade_offer(offer_id: int) -> Dictionary:
	for offer: Dictionary in trade_offers:
		if int(offer["id"]) == offer_id:
			return offer
	return {}


## Offers currently posted by one owner ("player", "baron", ...).
func trade_offers_of(owner: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for offer: Dictionary in trade_offers:
		if String(offer["owner"]) == owner:
			out.append(offer)
	return out


## Every live offer for the same pair that the new lot beats for the taker.
func _offers_outbid_by(give: String, want: String, give_per_lot: int, want_per_lot: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for offer: Dictionary in trade_offers:
		if TradeBoard.is_guild(offer) or TradeBoard.is_bank(offer):
			continue
		if TradeBoard.is_worse_offer_for_pair(offer, give, want, give_per_lot, want_per_lot):
			out.append(offer)
	return out


## Multi-accept replacement: an offer with the same give resource and the same
## accepted resource set is outbid when the new offer asks strictly less for
## every accepted side (per unit given).
func _offers_outbid_by_multi(give: String, new_give_per_lot: int, accepts: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var new_res: Array[String] = []
	for row: Dictionary in accepts:
		new_res.append(String(row["res"]))
	for offer: Dictionary in trade_offers:
		if TradeBoard.is_guild(offer) or TradeBoard.is_bank(offer):
			continue
		if String(offer.get("give", "")) != give:
			continue
		var old_accepts: Array[Dictionary] = TradeBoard.accepts_of(offer)
		if old_accepts.size() != accepts.size():
			continue
		var old_give_per_lot: int = maxi(1, int(offer.get("give_per_lot", 1)))
		var better: bool = true
		for row: Dictionary in accepts:
			var old_row: Dictionary = TradeBoard.accept_for(offer, String(row["res"]))
			if old_row.is_empty():
				better = false
				break
			# Cross-multiply: new_per/new_give < old_per/old_give.
			if int(row["per_lot"]) * old_give_per_lot >= int(old_row["per_lot"]) * new_give_per_lot:
				better = false
				break
		if better:
			out.append(offer)
	return out


## "" when this player / AI town can post the offer, else a short UI reason.
func trade_board_block_reason(town_id: String, give: String, want: String,
		ratio: Vector2i, give_amount: float) -> String:
	if not campaign.allows("market"):
		return "The Market unlocks in a later mission"
	var t: Town = town(town_id)
	if t == null:
		return "No town"
	if t.level("market") < 1:
		return "Build a Market"
	if not TradeBoard.TRADE_RESOURCES.has(give) or not TradeBoard.TRADE_RESOURCES.has(want):
		return "Resource-for-resource only"
	if give == want:
		return "Pick two different resources"
	if ratio.x < 1 or ratio.y < 1:
		return "Pick a ratio"
	var level: int = TradeBoard.trader_level(t)
	var cap: int = TradeBoard.max_offer(level)
	if give_amount <= 0.0:
		return "Choose an amount"
	if give_amount > float(cap):
		return "Trader L%d allows %d per offer" % [level, cap]
	var terms: Dictionary = TradeBoard.terms_for_ratio(level, ratio, give_amount)
	if terms.is_empty() or not bool(terms.get("ok", false)):
		return "Need at least %d %s (one lot)" % [TradeBoard.lot_size(level) * ratio.x, give.capitalize()]
	var need: float = float(terms["give_amount"])
	var have: float = float(t.stock.get(give, 0.0))
	if have < need:
		return "Need %d %s (you have %d)" % [int(need), give.capitalize(), int(have)]
	var outbid: Array[Dictionary] = _offers_outbid_by(give, want, int(terms["give_per_lot"]), int(terms["want_per_lot"]))
	if trade_offers.size() >= TradeBoard.board_cap() and outbid.is_empty():
		return "Trade board full"
	var owner_offers: Array[Dictionary] = trade_offers_of(t.owner)
	var max_owner: int = trade_offer_limit(level)
	if owner_offers.size() >= max_owner:
		var replaces_own: bool = false
		for offer: Dictionary in outbid:
			if String(offer["owner"]) == t.owner:
				replaces_own = true
		if not replaces_own:
			return "You already have %d offers up" % max_owner
	return ""


## "" when a v3 multi-accept offer can be posted, else a short UI reason.
func trade_board_block_multi_reason(town_id: String, give: String, give_amount: float,
		accepts: Array) -> String:
	if not campaign.allows("market"):
		return "The Market unlocks in a later mission"
	var t: Town = town(town_id)
	if t == null:
		return "No town"
	if t.level("market") < 1:
		return "Build a Market"
	if not TradeBoard.TRADE_RESOURCES.has(give):
		return "Resource-for-resource only"
	var level: int = TradeBoard.trader_level(t)
	var cap: int = TradeBoard.max_offer(level)
	if give_amount <= 0.0:
		return "Choose an amount"
	if give_amount > float(cap):
		return "Trader L%d allows %d per offer" % [level, cap]
	var rows: Array[Dictionary] = []
	for raw: Variant in accepts:
		if raw is Dictionary:
			var res: String = String((raw as Dictionary).get("res", ""))
			var per: int = int((raw as Dictionary).get("per_lot", 0))
			if not TradeBoard.TRADE_RESOURCES.has(res):
				return "Resource-for-resource only"
			if res == give:
				return "Pick a different accepted resource"
			if per < 1:
				return "Choose the amount wanted per lot"
			rows.append({"res": res, "per_lot": per})
	if rows.is_empty():
		return "Pick at least one accepted resource"
	var have: float = float(t.stock.get(give, 0.0))
	if have < give_amount:
		return "Need %d %s (you have %d)" % [int(give_amount), give.capitalize(), int(have)]
	var worse: Array[Dictionary] = _offers_outbid_by_multi(give, 1, rows)
	if trade_offers.size() >= TradeBoard.board_cap() and worse.is_empty():
		return "Trade board full"
	var max_owner: int = trade_offer_limit(level)
	if trade_offers_of(t.owner).size() >= max_owner:
		var replaces_own: bool = false
		for old: Dictionary in worse:
			if String(old["owner"]) == t.owner:
				replaces_own = true
		if not replaces_own:
			return "You already have %d offers up" % max_owner
	return ""


## Posts a legacy single-accept offer and escrows the give side.
func place_trade_offer(town_id: String, give: String, want: String,
		ratio: Vector2i, give_amount: float) -> Dictionary:
	var t: Town = town(town_id)
	if t == null or trade_board_block_reason(town_id, give, want, ratio, give_amount) != "":
		return {}
	var level: int = TradeBoard.trader_level(t)
	var terms: Dictionary = TradeBoard.terms_for_ratio(level, ratio, give_amount)
	terms["want"] = want
	terms["accepts"] = [{"res": want, "per_lot": int(terms["want_per_lot"])}]
	return _post_trade_terms(t, give, terms)


## v3: post one give resource with one or more accepted sides, each asking
## `per_lot` units of that resource (or whole gold) per lot.
func place_trade_offer_multi(town_id: String, give: String, give_amount: float,
		accepts: Array) -> Dictionary:
	var _cmd_guard: RefCounted = _record_command("place_trade_offer_multi", [town_id, give, give_amount, accepts])
	var t: Town = town(town_id)
	if t == null or trade_board_block_multi_reason(town_id, give, give_amount, accepts) != "":
		return {}
	var terms: Dictionary = TradeBoard.terms_for_multi(TradeBoard.trader_level(t), give_amount, accepts)
	if terms.is_empty():
		return {}
	return _post_trade_terms(t, give, terms)


## Convenience for callers that only know both amounts (tests, scripts).
func place_trade_offer_amounts(town_id: String, give: String, want: String,
		give_amount: float, want_amount: float) -> Dictionary:
	var t: Town = town(town_id)
	if t == null:
		return {}
	var terms: Dictionary = TradeBoard.terms_for_amounts(TradeBoard.trader_level(t), give_amount, want_amount)
	if terms.is_empty() or not bool(terms.get("ok", false)):
		return {}
	var ratio: Vector2i = Vector2i(int(terms["ratio_g"]), int(terms["ratio_w"]))
	if trade_board_block_reason(town_id, give, want, ratio, give_amount) != "":
		return {}
	terms["want"] = want
	terms["accepts"] = [{"res": want, "per_lot": int(terms["want_per_lot"])}]
	return _post_trade_terms(t, give, terms)


func _post_trade_terms(t: Town, give: String, terms: Dictionary) -> Dictionary:
	var amount: float = float(terms["give_amount"])
	if not TradeBoard.TRADE_RESOURCES.has(give):
		return {}
	if float(t.stock.get(give, 0.0)) < amount:
		return {}
	var accept_rows: Array = (terms.get("accepts", []) as Array).duplicate(true)
	if accept_rows.is_empty():
		accept_rows = [{"res": String(terms.get("want", "")), "per_lot": int(terms.get("want_per_lot", 0))}]
	for row: Variant in accept_rows:
		if row is Dictionary and not TradeBoard.TRADE_RESOURCES.has(String((row as Dictionary).get("res", ""))):
			return {}
	# A better legacy single-accept offer replaces worse ones. Refund their
	# remaining escrow safely before the new offer takes the slot.
	var worse: Array[Dictionary] = []
	if accept_rows.size() == 1:
		var only: Dictionary = accept_rows[0]
		worse = _offers_outbid_by(give, String(only["res"]),
			int(terms["give_per_lot"]), int(only["per_lot"]))
	else:
		worse = _offers_outbid_by_multi(give, int(terms["give_per_lot"]), accept_rows)
	for old: Dictionary in worse:
		if not trade_offers.has(old):
			continue
		var old_seller: Town = town(String(old["town_id"]))
		var refund: float = TradeBoard.refund_remaining(old, old_seller)
		trade_offers.erase(old)
		_notify_outbid(old, refund)
	# Escrow: the give side leaves the seller's stock now.
	t.stock[give] = float(t.stock[give]) - amount
	var offer: Dictionary = {
		"id": _next_trade_offer_id,
		"owner": t.owner,
		"town_id": t.id,
		"from": t.id,
		"give": give,
		"accepts": accept_rows,
		"want": String(accept_rows[0]["res"]),
		"give_amount": amount,
		"want_amount": float(amount) * float(accept_rows[0]["per_lot"]),
		"give_per_lot": maxi(1, int(terms["give_per_lot"])),
		"want_per_lot": int(accept_rows[0]["per_lot"]),
		"lot_size": int(terms.get("lot_size", 1)),
		"ratio_g": int(terms.get("ratio_g", 1)),
		"ratio_w": int(terms.get("ratio_w", int(accept_rows[0]["per_lot"]))),
		"lots_total": int(terms["lots"]),
		"lots_left": int(terms["lots"]),
		"trader_level": TradeBoard.trader_level(t),
		"created_at": clock,
		"expiry_s": 0.0,
	}
	_next_trade_offer_id += 1
	trade_offers.append(offer)
	if t.owner == PLAYER_TOWN:
		log_event("Posted trade: %s for %s (%d lots)" % [
			Currency.amount_text(give, float(offer["give_amount"])),
			_accepts_text(offer), int(offer["lots_total"])])
	resources_changed.emit(t.id)
	trade_board_changed.emit()
	# The Bank is the matchmaker: a new compatible offer is matched at once.
	_match_trades()
	return offer


func _accepts_text(offer: Dictionary) -> String:
	var parts: PackedStringArray = []
	for a: Dictionary in TradeBoard.accepts_of(offer):
		parts.append("%s %s" % [Currency.amount_text(String(a["res"]), float(a["per_lot"])), "per lot"])
	return ", ".join(parts)


## Ticks board maintenance: offers never expire (section 16 F), so this only
## runs the Bank matchmaker every 5s.
func _step_trade_maintenance() -> void:
	if clock + 0.000001 >= _next_trade_match_at:
		_next_trade_match_at = clock + 5.0
		_match_trades()


# --- Bank matchmaking (section 15) -----------------------------------------

## True when two offers can trade: different owners, each accepts what the
## other gives, and neither is a neutral Bank/guild lot.
func _trade_compatible(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	if TradeBoard.is_bank(a) or TradeBoard.is_bank(b) or TradeBoard.is_guild(a) or TradeBoard.is_guild(b):
		return false
	if String(a.get("owner", "")) == String(b.get("owner", "")):
		return false
	if String(a.get("give", "")) == String(b.get("give", "")):
		return false
	if String(a.get("give", "")) == "gold" or String(b.get("give", "")) == "gold":
		return false
	if int(a.get("lots_left", 0)) <= 0 or int(b.get("lots_left", 0)) <= 0:
		return false
	return TradeBoard.offer_wants(a, String(b["give"])) and TradeBoard.offer_wants(b, String(a["give"]))


## How many whole older-offer lots fit between two compatible offers. The
## poster-older offer's ratio decides the exchange.
func _match_lots(older: Dictionary, younger: Dictionary) -> int:
	var a_give: int = maxi(1, int(older.get("give_per_lot", 1)))
	var accept: Dictionary = TradeBoard.accept_for(older, String(younger["give"]))
	if accept.is_empty():
		return 0
	var a_want: int = maxi(1, int(accept.get("per_lot", 0)))
	var older_town: Town = town(String(older["town_id"]))
	var younger_town: Town = town(String(younger["town_id"]))
	if older_town == null or younger_town == null:
		return 0
	var lots: int = mini(int(older.get("lots_left", 0)), int(floor(float(younger.get("give_amount", 0.0)) / float(a_want) + 0.000001)))
	lots = mini(lots, _match_room_lots(younger_town, String(older["give"]), a_give))
	lots = mini(lots, _match_room_lots(older_town, String(younger["give"]), a_want))
	return maxi(lots, 0)


## Whole lots that fit in a town's store for resource `res` (INF room = huge).
func _match_room_lots(t: Town, res: String, per_lot: int) -> int:
	var room: float = TradeBoard.room(t, res)
	if is_inf(room):
		return 1 << 30
	return int(floor(room / float(maxi(per_lot, 1)) + 0.000001))


func _match_trades() -> int:
	var matched: int = 0
	var guard: int = 0
	var changed: bool = true
	while changed and guard < 60:
		changed = false
		guard += 1
		for i: int in trade_offers.size():
			if changed:
				break
			for j: int in range(i + 1, trade_offers.size()):
				var a: Dictionary = trade_offers[i]
				var b: Dictionary = trade_offers[j]
				if not _trade_compatible(a, b):
					continue
				var older: Dictionary = a
				var younger: Dictionary = b
				if float(b.get("created_at", 0.0)) < float(a.get("created_at", 0.0)) \
						or (is_equal_approx(float(b.get("created_at", 0.0)), float(a.get("created_at", 0.0))) \
						and int(b.get("id", 0)) < int(a.get("id", 0))):
					older = b
					younger = a
				var lots: int = _match_lots(older, younger)
				if lots <= 0:
					continue
				_execute_match(older, younger, lots)
				matched += 1
				changed = true
				break
	if matched > 0:
		trade_board_changed.emit()
	return matched


func _credit_give(t: Town, resource: String, amount: float) -> void:
	if t == null or amount <= 0.0:
		return
	if resource == "gold":
		Treasury.add(t, Currency.round_half_up(amount))
	else:
		t.stock[resource] = float(t.stock.get(resource, 0.0)) + amount


func _execute_match(older: Dictionary, younger: Dictionary, lots: int) -> void:
	var older_town: Town = town(String(older["town_id"]))
	var younger_town: Town = town(String(younger["town_id"]))
	if older_town == null or younger_town == null:
		return
	var older_give: String = String(older["give"])
	var younger_give: String = String(younger["give"])
	var accept: Dictionary = TradeBoard.accept_for(older, younger_give)
	var older_give_amount: int = int(older["give_per_lot"]) * lots
	var younger_give_amount: int = int(accept["per_lot"]) * lots
	# The two escrows move to the other town.
	_credit_give(younger_town, older_give, float(older_give_amount))
	_credit_give(older_town, younger_give, float(younger_give_amount))
	older["give_amount"] = maxf(0.0, float(older.get("give_amount", 0.0)) - float(older_give_amount))
	younger["give_amount"] = maxf(0.0, float(younger.get("give_amount", 0.0)) - float(younger_give_amount))
	# The older offer is the seller and the younger one the taker. Both bonuses
	# use the traded value of the older offer's give side at the current market
	# rate, then each town's own rolling 60s cap applies.
	var trade_value: float = TradeBoard.side_value(older_give, float(older_give_amount))
	var seller_bonus: int = TradeBoard.seller_bonus_for_value(trade_value, older_town.level("market"))
	var taker_bonus: int = TradeBoard.taker_bonus_for_value(trade_value, younger_town.level("market"))
	var seller_paid: Dictionary = older_town.credit_trade_bonus(seller_bonus, clock)
	var taker_paid: Dictionary = younger_town.credit_trade_bonus(taker_bonus, clock)
	seller_bonus = int(seller_paid.get("gold", 0))
	taker_bonus = int(taker_paid.get("gold", 0))
	if older_town.owner == PLAYER_TOWN or younger_town.owner == PLAYER_TOWN:
		var other: String = younger_town.display_name if older_town.owner == PLAYER_TOWN else older_town.display_name
		log_event("Bank matched your trade with %s: %s for %s" % [
			other,
			Currency.amount_text(older_give, float(older_give_amount)),
			Currency.amount_text(younger_give, float(younger_give_amount))])
	trade_completed.emit(int(older.get("id", 0)), older_town.id, younger_town.id, seller_bonus, taker_bonus)
	resources_changed.emit(older_town.id)
	resources_changed.emit(younger_town.id)
	_refresh_offer_after_match(older)
	_refresh_offer_after_match(younger)


func _refresh_offer_after_match(offer: Dictionary) -> void:
	if bool(offer.get("infinite", false)):
		return
	var gpl: int = maxi(1, int(offer.get("give_per_lot", 1)))
	offer["lots_left"] = maxi(0, int(floor(float(offer.get("give_amount", 0.0)) / float(gpl) + 0.000001)))
	if int(offer["lots_left"]) > 0:
		return
	var seller: Town = town(String(offer.get("town_id", "")))
	var refund: float = TradeBoard.refund_remaining(offer, seller) if seller != null else 0.0
	trade_offers.erase(offer)
	if seller != null and refund > 0.000001:
		resources_changed.emit(seller.id)


func _notify_outbid(offer: Dictionary, refund: float) -> void:
	var owner: String = String(offer["owner"])
	if owner == PLAYER_TOWN:
		log_event("Your trade was outbid: %d %s returned" % [int(refund), offer["give"]])
	else:
		log_event("%s: Your trade was outbid (%d %s returned)" % [
			owner_name(owner), int(refund), offer["give"]])


## Applies one checked lot and returns what moved. Emits the UI lot signal but
## does not log; the public take methods write one summary line.
func _apply_checked_lot(offer: Dictionary, buyer: Town, seller: Town) -> Dictionary:
	var snapshot: Dictionary = offer.duplicate(true)
	var moved: Dictionary = TradeBoard.apply_lot(offer, buyer, seller)
	if moved.is_empty():
		return {}
	if not bool(offer.get("infinite", false)) and int(offer["lots_left"]) <= 0:
		var leftover: float = float(offer.get("give_amount", 0.0))
		if leftover > 0.000001:
			TradeBoard.refund_remaining(offer, seller)
		trade_offers.erase(offer)
	resources_changed.emit(buyer.id)
	if seller != null:
		resources_changed.emit(seller.id)
	trade_lot_taken.emit(snapshot, buyer.owner, String(moved["give"]),
		float(moved["give_amount"]), String(moved["want"]), float(moved["want_amount"]))
	if seller != null:
		trade_completed.emit(int(offer.get("id", 0)), seller.id, buyer.id,
			int(moved.get("bonus", 0)), int(moved.get("taker_bonus", 0)))
	return moved


func _trade_log_line(moved: Dictionary, buyer: Town, seller: Town) -> String:
	var bonus_text: String = Currency.format(int(moved.get("bonus", 0)))
	var taker_text: String = Currency.format(int(moved.get("taker_bonus", 0)))
	var capped: bool = bool(moved.get("seller_capped", false)) or bool(moved.get("taker_capped", false))
	var cap_note: String = " (bonus capped)" if capped else ""
	var goods_from: String = Currency.amount_text(String(moved["give"]), float(moved["give_amount"]))
	var goods_for: String = Currency.amount_text(String(moved["want"]), float(moved["want_amount"]))
	if buyer.owner == PLAYER_TOWN:
		var partner: String = owner_name(seller.owner) if seller != null else owner_name("bank")
		return "Trade done: +%s for you, +%s for %s | Bought %s for %s (+%s)%s" % [
			taker_text, bonus_text, partner, goods_from, goods_for, taker_text, cap_note]
	if seller != null and seller.owner == PLAYER_TOWN:
		return "Trade done: +%s for you, +%s for %s | Sold %s for %s (+%s)%s" % [
			bonus_text, taker_text, owner_name(buyer.owner), goods_from, goods_for, bonus_text, cap_note]
	return ""


## Buys exactly one lot. Rejects (and charges nothing) when either store is
## full or the buyer cannot pay. Returns true when the lot moved.
func take_trade_lot(offer_id: int, buyer_town_id: String = PLAYER_TOWN) -> bool:
	var _cmd_guard: RefCounted = _record_command("take_trade_lot", [offer_id, buyer_town_id])
	if not campaign.allows("market"):
		return false
	var offer: Dictionary = trade_offer(offer_id)
	if offer.is_empty():
		return false
	var buyer: Town = town(buyer_town_id)
	var seller: Town = null if TradeBoard.is_guild(offer) else town(String(offer["town_id"]))
	var reason: String = TradeBoard.buy_block_reason(offer, buyer, seller)
	if reason != "":
		if buyer != null and buyer.owner == PLAYER_TOWN:
			log_event("Can't take that lot: %s" % reason)
		return false
	var moved: Dictionary = _apply_checked_lot(offer, buyer, seller)
	if moved.is_empty():
		return false
	var line: String = _trade_log_line(moved, buyer, seller)
	if line != "":
		log_event(line)
	trade_board_changed.emit()
	return true


## Takes every remaining lot the taker can afford/fit in one action. Bonuses
## are credited per lot and obey each town's rolling cap. Returns lots taken.
func take_trade_all(offer_id: int, taker_town_id: String = PLAYER_TOWN) -> int:
	var _cmd_guard: RefCounted = _record_command("take_trade_all", [offer_id, taker_town_id])
	if not campaign.allows("market"):
		return 0
	var offer: Dictionary = trade_offer(offer_id)
	if offer.is_empty():
		return 0
	var buyer: Town = town(taker_town_id)
	var seller: Town = null if TradeBoard.is_guild(offer) else town(String(offer["town_id"]))
	if buyer == null:
		return 0
	var lots: int = 0
	var total_give: float = 0.0
	var total_want: float = 0.0
	var total_bonus: int = 0
	var total_taker: int = 0
	while trade_offers.has(offer):
		var reason: String = TradeBoard.buy_block_reason(offer, buyer, seller)
		if reason != "":
			break
		var moved: Dictionary = _apply_checked_lot(offer, buyer, seller)
		if moved.is_empty():
			break
		lots += 1
		total_give += float(moved["give_amount"])
		total_want += float(moved["want_amount"])
		total_bonus += int(moved.get("bonus", 0))
		total_taker += int(moved.get("taker_bonus", 0))
		if bool(offer.get("infinite", false)):
			break
	if lots <= 0:
		return 0
	var partner: String = owner_name(seller.owner) if seller != null else owner_name("bank")
	if buyer.owner == PLAYER_TOWN:
		log_event("Trade all: %d lots, +%s for you, +%s for %s | Bought %s for %s" % [
			lots, Currency.format(total_taker), Currency.format(total_bonus), partner,
			Currency.amount_text(String(offer.get("give", "")), total_give),
			Currency.amount_text(String(offer.get("want", "")), total_want)])
	elif seller != null and seller.owner == PLAYER_TOWN:
		log_event("Trade all: %d lots, +%s for you, +%s for %s | Sold %s for %s" % [
			lots, Currency.format(total_bonus), Currency.format(total_taker), owner_name(buyer.owner),
			Currency.amount_text(String(offer.get("give", "")), total_give),
			Currency.amount_text(String(offer.get("want", "")), total_want)])
	trade_board_changed.emit()
	return lots


## Withdraws an offer and refunds every unsold lot to the seller's store.
func cancel_trade_offer(offer_id: int, town_id: String = "") -> bool:
	var _cmd_guard: RefCounted = _record_command("cancel_trade_offer", [offer_id, town_id])
	var offer: Dictionary = trade_offer(offer_id)
	if offer.is_empty():
		return false
	if town_id != "" and String(offer["town_id"]) != town_id:
		return false
	if town_id == PLAYER_TOWN and String(offer["owner"]) != PLAYER_TOWN:
		return false
	var seller: Town = town(String(offer["town_id"]))
	if seller == null:
		return false
	var refund: float = TradeBoard.refund_remaining(offer, seller)
	trade_offers.erase(offer)
	if seller.owner == PLAYER_TOWN:
		log_event("Withdrew trade: %d %s returned" % [int(refund), offer["give"]])
	resources_changed.emit(seller.id)
	trade_board_changed.emit()
	return true


## AI loop hook: maybe post one board offer. `force` skips the random gate.
func ai_post_trade(town_id: String, force: bool = false) -> Dictionary:
	var t: Town = town(town_id)
	if t == null:
		return {}
	if t.level("market") < 1:
		return {}
	var cfg: Dictionary = TradeBoard.config()
	if not force and clock + 0.000001 < float(cfg.get("ai_first_offer_s", 90.0)):
		return {}
	if trade_offers_of(t.owner).size() >= trade_offer_limit(TradeBoard.trader_level(t)):
		return {}
	if trade_offers.size() >= TradeBoard.board_cap():
		return {}
	var chance: float = float(cfg.get("ai_offer_chance", 0.5))
	if clock < float(cfg.get("ai_early_until_s", 300.0)) and trade_offers_of(t.owner).is_empty():
		chance = float(cfg.get("ai_early_offer_chance", 1.0))
	if not force and rng.randf() > chance:
		return {}
	var terms: Dictionary = TradeBoard.ai_offer(t)
	if terms.is_empty():
		return {}
	var give: String = String(terms["give"])
	var want: String = String(terms["want"])
	if trade_board_block_reason(town_id, give, want,
			Vector2i(int(terms["ratio_g"]), int(terms["ratio_w"])), float(terms["give_amount"])) != "":
		return {}
	terms["accepts"] = [{"res": want, "per_lot": int(terms["want_per_lot"])}]
	return _post_trade_terms(t, give, terms)


## AI loop hook: buy what the town lacks from the order book at a sensible
## bid (accept asks of 3:1 or better by default). No Market is needed to buy.
func ai_buy_needs(town_id: String, force: bool = false) -> bool:
	var t: Town = town(town_id)
	if t == null:
		return false
	if not force and rng.randf() > float(OrderBook.config().get("ai_buy_chance", 0.6)):
		return false
	var res: String = Trade.deficit(t)
	if res == "" or not Bank.RESOURCES.has(res):
		return false
	var econ: Dictionary = Defs.ai.get("economy", {})
	var cfg: Dictionary = OrderBook.config()
	var reserve: float = maxf(float(econ.get("gold_reserve_min", 12.0)),
		float(cfg.get("ai_buy_gold_reserve", 15.0)))
	if float(Treasury.gold(t)) <= reserve:
		return false
	var target: float = floorf(OrderBook.default_reserve(t, res) - float(t.stock.get(res, 0.0))
		- float(trade_roads.incoming(town_id, res)))
	if target < 1.0:
		return false
	var amount: float = floorf(minf(target, float(cfg.get("ai_buy_max", 30.0))))
	amount = floorf(minf(amount, OrderBook.room(t, res)))
	if amount < 1.0:
		return false
	var bid: int = int(cfg.get("ai_buy_bid", 3))
	var result: Dictionary = buy_resource(town_id, res, amount, bid)
	return int(result.get("bought", 0)) > 0


## Old name kept for callers/tests: the AI no longer uses the old Bank buy.
func ai_bank_buy(town_id: String, force: bool = false) -> bool:
	return ai_buy_needs(town_id, force)


## AI loop hook: sell a surplus through the Bank fallback. Selling is always
## possible (no Market, no volume cap); `force` skips the random gate.
func ai_bank_sell(town_id: String, force: bool = false) -> bool:
	var t: Town = town(town_id)
	if t == null:
		return false
	if not force and rng.randf() > 0.6:
		return false
	var reserve: float = float(Defs.ai.get("economy", {}).get("ai_bank_reserve", 40.0))
	var best: String = ""
	var best_have: float = 0.0
	for r: String in Bank.RESOURCES:
		var have: float = float(t.stock.get(r, 0.0)) - reserve
		if have > best_have:
			best_have = have
			best = r
	if best == "":
		return false
	# Issue #232: lords sell through the same Market desk as the player.
	var lot: float = float(MarketDesk.lot())
	var amount: float = floorf(best_have / lot) * lot
	if amount < lot:
		return false
	return market_sell(town_id, best, amount) > 0


## AI loop hook: maybe buy one lot from a player offer.
func ai_take_trade(town_id: String, force: bool = false) -> bool:
	var t: Town = town(town_id)
	if t == null or t.level("market") < 1:
		return false
	if not force and rng.randf() > float(TradeBoard.config().get("ai_buy_chance", 0.6)):
		return false
	for offer: Dictionary in trade_offers:
		if String(offer["owner"]) == t.owner:
			continue
		var seller: Town = town(String(offer["town_id"]))
		if TradeBoard.buy_block_reason(offer, t, seller) != "":
			continue
		if not TradeBoard.ai_wants(offer, t):
			continue
		return take_trade_lot(int(offer["id"]), town_id)
	return false


## Gift resources to another owner's capital (+1 relation per 5). Sends only
## what fits in the receiver's store and charges the giver for that amount.
func gift(from_town: String, to_owner: String, resource: String, amount: float) -> bool:
	var _cmd_guard: RefCounted = _record_command("gift", [from_town, to_owner, resource, amount])
	if not campaign.allows("diplomacy"):
		return false
	var a: Town = town(from_town)
	var b: Town = _first_town_of(to_owner)
	if a == null or b == null or amount <= 0.0 or float(a.stock.get(resource, 0.0)) < amount:
		return false
	var cap: float = Economy.cap(b, resource) if resource != "gold" else INF
	var room: float = INF if is_inf(cap) else maxf(0.0, cap - float(b.stock.get(resource, 0.0)))
	var sent: float = minf(amount, room)
	if sent <= 0.0:
		return false
	if resource == "gold":
		if not Treasury.pay(a, int(sent)):
			return false
		Treasury.add(b, int(sent))
	else:
		a.stock[resource] = float(a.stock[resource]) - sent
		b.stock[resource] = float(b.stock[resource]) + sent
	diplomacy.on_gift(a.owner, to_owner, sent)
	if a.owner == PLAYER_TOWN:
		_lord_say(to_owner, "thanks")
	diplomacy_changed.emit()
	resources_changed.emit(from_town)
	return true


func _first_town_of(owner: String) -> Town:
	for id: String in town_order:
		if (towns[id] as Town).owner == owner:
			return towns[id]
	return null


func ally_slots(owner: String) -> int:
	var best: int = 0
	var slots: Array = Defs.building("embassy")["effects"]["ally_slots"]
	for id: String in town_order:
		var t: Town = towns[id]
		if t.owner == owner:
			best = maxi(best, int(slots[clampi(t.level("embassy"), 0, slots.size() - 1)]))
	return best


## "" when `from_owner` may propose an alliance to `to_owner` now.
func alliance_block_reason(from_owner: String, to_owner: String) -> String:
	if not campaign.allows("diplomacy"):
		return "Diplomacy unlocks in a later mission"
	if from_owner == to_owner or to_owner == "neutral" or _first_town_of(to_owner) == null:
		return "No such rival"
	if diplomacy.allied(from_owner, to_owner):
		return "Already allied"
	if diplomacy.allies_of(from_owner).size() >= ally_slots(from_owner):
		return "Needs an Embassy slot"
	if _first_town_of(from_owner) == null:
		return "No such town"
	return ""


## Asks for an alliance (no gold cost since Phase E2); the AI accepts at
## relation >= +30.
func propose_alliance(from_owner: String, to_owner: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("propose_alliance", [from_owner, to_owner])
	if alliance_block_reason(from_owner, to_owner) != "":
		return false
	# Issue #173: with the match arc, alliances are judged, timed treaties.
	if arc_enabled:
		if treaty_block_reason(from_owner, to_owner, "alliance") != "" or not diplomacy.would_accept(from_owner, to_owner):
			if from_owner == PLAYER_TOWN:
				log_event("%s declined your alliance" % owner_name(to_owner))
			return false
		return bool(propose_treaty(from_owner, to_owner, "alliance").get("accepted", false))
	var ok: bool = diplomacy.would_accept(from_owner, to_owner)
	if ok:
		diplomacy.make_alliance(from_owner, to_owner)
	if from_owner == PLAYER_TOWN:
		log_event("%s %s your alliance" % [owner_name(to_owner), "accepted" if ok else "declined"])
	diplomacy_changed.emit()
	return ok


func break_alliance(a: String, b: String) -> void:
	var _cmd_guard: RefCounted = _record_command("break_alliance", [a, b])
	for t: Dictionary in treaties.between(a, b, "alliance"):
		break_treaty(a, int(t["id"]))
		return
	if diplomacy.allied(a, b):
		diplomacy.break_alliance(a, b)
		diplomacy.change(a, b, -20)
		if a == PLAYER_TOWN or b == PLAYER_TOWN:
			log_event("Alliance between %s and %s broken" % [owner_name(a), owner_name(b)])
		diplomacy_changed.emit()


# --- Armies and orders (redesign Phase A, docs/REDESIGN_ARMIES_UI.md 1.1-1.2) --

const ORDINALS: Array[String] = ["1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th"]


## Research that unlocks more than one formed army per player town (issue #144).
const MILITARY_INTEL := "military_intelligence"
const NEEDS_MILITARY_INTEL := "Needs Military Intelligence"


## True once the town's owner may field more than one formed army. AI lords
## are not gated; the player needs Military Intelligence (any held town).
func multi_army_unlocked(town_id: String) -> bool:
	var t: Town = town(town_id)
	if t == null or t.owner != PLAYER_TOWN:
		return true
	return has_military_intel(PLAYER_TOWN)


func has_military_intel(owner: String) -> bool:
	for id: String in town_order:
		var tt: Town = towns[id]
		if tt.owner == owner and Intel.has_research(tt, MILITARY_INTEL):
			return true
	return false


## "Needs Military Intelligence" when the town already has its one army and
## the research is locked, else the cap text when full, else "".
func army_cap_reason(town_id: String) -> String:
	if armies_of_town(town_id).size() < army_cap(town_id):
		return ""
	if not multi_army_unlocked(town_id):
		return NEEDS_MILITARY_INTEL
	return "Army cap reached (%d)" % army_cap(town_id)


## Army cap of a town: 2, +1 per Military level from L3 upward, max 4.
## A player town without Military Intelligence fields exactly one army.
func army_cap(town_id: String) -> int:
	var t: Town = town(town_id)
	if t == null:
		return 0
	if not multi_army_unlocked(town_id):
		return 1
	var base: int = int(Defs.mil("army_cap_base"))
	var from: int = int(Defs.mil("army_cap_military_from"))
	var extra: int = maxi(0, t.level("military") - from + 1)
	return mini(base + extra, int(Defs.mil("army_cap_max"))) + _late_army_cap_bonus(t.owner)


## Formed (named) armies raised in `town_id` by its current owner. An old
## owner's armies must not block the capturer's cap or army names.
func armies_of_town(town_id: String) -> Array[Army]:
	var out: Array[Army] = []
	var t: Town = town(town_id)
	var owner: String = t.owner if t != null else ""
	for a: Army in armies:
		if a.origin == town_id and a.name != "" and a.owner == owner:
			out.append(a)
	return out


## Armies of `owner` (formed or not), oldest first.
func armies_of(owner: String) -> Array[Army]:
	var out: Array[Army] = []
	for a: Army in armies:
		if a.owner == owner:
			out.append(a)
	return out


## Default "Spawn to" destination for new training batches: the town's
## last-used garrison / army, else its oldest formed army, else "" (auto-create).
func default_spawn_to(town_id: String) -> String:
	var t: Town = town(town_id)
	if t == null:
		return ""
	if t.train_spawn_to == "garrison" and multi_army_unlocked(town_id):
		return "garrison"
	if t.train_spawn_to != "" and _spawn_army(t, t.train_spawn_to) != null:
		return t.train_spawn_to
	var formed: Array[Army] = armies_of_town(town_id)
	if not formed.is_empty():
		return str(formed[0].id)
	return ""


## The formed army `spawn_to` names for `t`, or null when it is stale.
func _spawn_army(t: Town, spawn_to: String) -> Army:
	if t == null or spawn_to == "" or spawn_to == "garrison" or not spawn_to.is_valid_int():
		return null
	var a: Army = army(int(spawn_to))
	if a == null or not armies.has(a) or a.name == "" or a.owner != t.owner or a.origin != t.id:
		return null
	return a


## Last-used formed army, else the town's oldest formed army.
func _auto_spawn_army(t: Town) -> Army:
	if t == null:
		return null
	var last: Army = _spawn_army(t, t.train_spawn_to)
	if last != null:
		return last
	var formed: Array[Army] = armies_of_town(t.id)
	return formed[0] if not formed.is_empty() else null


## A finished recruit joins an army instead of sitting loose in the garrison,
## unless the batch explicitly chose "garrison". Armies standing in town take
## it at once; moving / raiding / besieging armies get a walking reinforcement.
func _assign_trained(t: Town, unit: String, count: int, spawn_to: String) -> void:
	var available: int = mini(count, int(t.units.get(unit, 0)))
	if always_assigned(t.owner):
		# Issue #191: recruits always join the rally army, else the home army.
		var rally: Army = rally_army(t.id)
		spawn_to = str(rally.id) if rally != null else ""
		if rally == null:
			assign_loose_units(t)
			return
	if available <= 0 or spawn_to == "garrison":
		return
	var dest: Army = null
	if spawn_to == "":
		dest = _auto_spawn_army(t)
		if dest == null:
			create_army(t.id, {unit: available})
			return
	else:
		dest = _spawn_army(t, spawn_to)
		if dest == null:
			# Stale / destroyed destination: the remaining default army, else garrison.
			dest = _auto_spawn_army(t)
			if dest == null:
				return
	Town.add_units(t.units, {unit: available}, -1)
	if _can_join_army_now(dest, t.id):
		Town.add_units(t.away, {unit: available})
		dest.dilute_veterancy(dest.size(), available)
		Town.add_units(dest.units, {unit: available})
		dest.speed = Army.march_speed(dest.units)
		dest.peak_size = maxi(dest.peak_size, dest.size())
	else:
		_spawn_walker(t, dest, {unit: available})
	resources_changed.emit(t.id)


## True when a recruit can join `a` without walking: it stands in its home
## town (idle, defending walls / outskirts or halted there) and is not fighting.
func _can_join_army_now(a: Army, town_id: String) -> bool:
	if a == null or a.state == Army.State.MARCHING or a.off_road or a.engagement_id >= 0:
		return false
	return a.location() == town_id


## Road node a walking reinforcement should head for now.
func _reinforce_goal(a: Army) -> String:
	if a.off_road:
		if a.order_target != "" and (towns.has(a.order_target) or roads.nodes.has(a.order_target)):
			return a.order_target
		var here: String = a.location()
		if here != "":
			return here
	var loc: String = a.location()
	if loc != "":
		return loc
	if a.target != "" and roads.nodes.has(a.target):
		return a.target
	return a.origin


## Spawns an unnamed small army at the town that walks to `dest` and merges.
func _spawn_walker(t: Town, dest: Army, units: Dictionary) -> void:
	var goal: String = _reinforce_goal(dest)
	if goal == "" or roads.shortest_path(t.id, goal).is_empty():
		Town.add_units(t.units, units)
		return
	Town.add_units(t.away, units)
	var a := Army.create(_next_army_id, t.owner, t.id, goal, Army.Mode.REINFORCE, units, roads)
	_next_army_id += 1
	a.name = ""
	a.disband_on_return = true
	a.reinforce_target = dest.id
	a.reinforce_goal = goal
	a.order = Army.Order.NONE
	armies.append(a)
	army_sent.emit(a)
	resources_changed.emit(t.id)


func _reinforce_close(a: Army, b: Army) -> bool:
	if a == null or b == null:
		return false
	var pa: Vector3 = a.world_pos if a.off_road else a.position(roads)
	var pb: Vector3 = b.world_pos if b.off_road else b.position(roads)
	return pa.distance_to(pb) <= float(Defs.mil("reinforce_merge_distance"))


func _merge_walker(a: Army, dest: Army) -> void:
	if dest == null or not armies.has(dest) or dest == a:
		_reinforcement_fallback(a)
		return
	dest.veterancy = Commander.vet_merge(dest.veterancy, dest.size(), a.veterancy, a.size())
	Town.add_units(dest.units, a.units)
	Town.add_units(dest.loot, a.loot)
	dest.speed = Army.march_speed(dest.units)
	dest.peak_size = maxi(dest.peak_size, dest.size())
	_remove_army(a)
	resources_changed.emit(dest.origin)


## The target died / no longer exists: the recruit is never lost.
func _reinforcement_fallback(a: Army) -> void:
	var t: Town = town(a.origin)
	var dest: Army = _auto_spawn_army(t) if t != null else null
	if dest != null and dest != a and armies.has(dest):
		_merge_walker(a, dest)
		return
	if t != null and t.owner == a.owner:
		_remove_away(t, a.owner, a.units)
		Town.add_units(t.units, a.units)
		for r: String in a.loot:
			if r == "gold":
				Treasury.add(t, int(a.loot[r]))
			else:
				t.stock[r] = minf(float(t.stock.get(r, 0.0)) + float(a.loot[r]), Economy.cap(t, r))
		resources_changed.emit(t.id)
	_remove_army(a)


## Walks a reinforcement toward its (possibly moving) target and merges on
## arrival. Retargets only when the target changes node, not every frame.
func _step_walker(a: Army, dt: float) -> void:
	if not armies.has(a):
		return
	if a.engagement_id >= 0:
		return
	if a.mode == Army.Mode.RETURN:
		# It fled a road fight: hand it back to the normal homeward march.
		a.reinforce_target = -1
		a.reinforce_goal = ""
		return
	var dest: Army = army(a.reinforce_target)
	if dest == null or not armies.has(dest) or dest.owner != a.owner or dest.size() <= 0:
		_reinforcement_fallback(a)
		return
	if dest.engagement_id < 0 and _reinforce_close(a, dest):
		_merge_walker(a, dest)
		return
	if dest.off_road:
		if not a.off_road:
			var goal: String = _reinforce_goal(dest)
			_route_walker(a, goal)
			if _advance_on_roads(a, dt):
				var here: Vector3 = a.position(roads)
				a.off_road = true
				a.world_pos = here
				_walk_off_road(a, dest, 0.0)
			return
		_walk_off_road(a, dest, dt)
		return
	_route_walker(a, _reinforce_goal(dest))
	_advance_on_roads(a, dt)


func _route_walker(a: Army, goal: String) -> void:
	if goal == "" or (a.reinforce_goal == goal and a.state == Army.State.MARCHING and not a.off_road):
		return
	var r: Dictionary = a.route_to(goal, roads)
	if not (r["path"] as Array).is_empty():
		a.off_road = false
		a.follow(r)
		a.reinforce_goal = goal


func _walk_off_road(a: Army, dest: Army, dt: float) -> void:
	var goal: Vector3 = dest.world_pos if dest.off_road else dest.position(roads)
	var to: Vector3 = goal - a.world_pos
	var dist: float = to.length()
	if dist <= float(Defs.mil("reinforce_merge_distance")):
		a.world_pos = goal
		_merge_walker(a, dest)
		return
	a.world_pos += to.normalized() * minf(a.speed * dt, dist)
	if a.world_pos.distance_to(goal) <= float(Defs.mil("reinforce_merge_distance")):
		a.world_pos = goal
		_merge_walker(a, dest)


func _next_army_name(town_id: String) -> String:
	var used: Dictionary = {}
	for a: Army in armies_of_town(town_id):
		used[a.name] = true
	for o: String in ORDINALS:
		var n: String = "%s Army" % o
		if not used.has(n):
			return n
	return "Army %d" % _next_army_id


static func _clean_units(p_units: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for u: String in p_units:
		if int(p_units[u]) > 0:
			out[u] = int(p_units[u])
	return out


## "" when a new army can form from `town_id`'s garrison with `p_units`.
func create_block_reason(town_id: String, p_units: Dictionary) -> String:
	if not campaign.allows("military"):
		return "Armies unlock in a later mission"
	var t: Town = town(town_id)
	if t == null:
		return "Unknown town"
	var n: int = 0
	var pool: Dictionary = _formable_units(t)
	for u: String in p_units:
		var c: int = int(p_units[u])
		if c < 0 or c > int(pool.get(u, 0)):
			return "Not enough units in the garrison"
		n += c
	if n <= 0:
		return "Pick some units"
	return army_cap_reason(town_id)


## New Army: takes units from the garrison and forms up in the town square.
func create_army(town_id: String, p_units: Dictionary) -> Army:
	var _cmd_guard: RefCounted = _record_command("create_army", [town_id, p_units])
	if create_block_reason(town_id, p_units) != "":
		return null
	var t: Town = town(town_id)
	var picked: Dictionary = _clean_units(p_units)
	_pull_home_units(t, picked)
	Town.add_units(t.units, picked, -1)
	Town.add_units(t.away, picked)
	var a := Army.create(_next_army_id, t.owner, town_id, town_id, Army.Mode.REINFORCE, picked, roads)
	_next_army_id += 1
	a.name = _next_army_name(town_id)
	a.disband_on_return = false
	a.station(town_id)
	armies.append(a)
	_commander_for_new_army(a)
	army_sent.emit(a)
	resources_changed.emit(town_id)
	if t.owner == PLAYER_TOWN:
		log_event("%s formed: %d units" % [a.name, a.size()])
	return a


## True when both armies stand still at the same spot.
func co_located(a: Army, b: Army) -> bool:
	if a.state == Army.State.MARCHING or b.state == Army.State.MARCHING:
		return false
	return a.position(roads).distance_to(b.position(roads)) < 1.0


## Split: moves `p_units` out of army `army_id` into a new army at the same spot.
func split_army(army_id: int, p_units: Dictionary) -> Army:
	var _cmd_guard: RefCounted = _record_command("split_army", [army_id, p_units])
	var src: Army = army(army_id)
	if src == null or src.state == Army.State.MARCHING or src.state == Army.State.RAIDING or src.name == "":
		return null
	var picked: Dictionary = _clean_units(p_units)
	if picked.is_empty() or Town.count_units(picked) >= src.size():
		return null
	for u: String in picked:
		if int(picked[u]) > int(src.units.get(u, 0)):
			return null
	if armies_of_town(src.origin).size() >= army_cap(src.origin):
		return null
	Town.add_units(src.units, picked, -1)
	src.units = _clean_units(src.units)
	src.speed = Army.march_speed(src.units)
	var a := Army.create(_next_army_id, src.owner, src.origin, src.target, src.mode, picked, roads)
	_next_army_id += 1
	a.name = _next_army_name(src.origin)
	a.disband_on_return = src.disband_on_return
	a.path = src.path.duplicate()
	a.path_length = src.path_length
	a.travelled = src.travelled
	a.state = src.state
	a.order = src.order
	a.order_target = src.order_target
	a.veterancy = src.veterancy
	a.stance = src.stance
	armies.append(a)
	army_sent.emit(a)
	return a


## Merge: drops army `src_id` onto the co-located army `dst_id`.
func merge_armies(src_id: int, dst_id: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("merge_armies", [src_id, dst_id])
	var src: Army = army(src_id)
	var dst: Army = army(dst_id)
	if src == null or dst == null or src == dst or src.owner != dst.owner or src.origin != dst.origin:
		return false
	if not co_located(src, dst):
		return false
	dst.veterancy = Commander.vet_merge(dst.veterancy, dst.size(), src.veterancy, src.size())
	if dst.commander == null and src.commander != null:
		dst.commander = src.commander
		dst.commander.army_id = dst.id
		src.commander = null
	Town.add_units(dst.units, src.units)
	Town.add_units(dst.loot, src.loot)
	dst.speed = Army.march_speed(dst.units)
	dst.peak_size = maxi(dst.peak_size, dst.size())
	_remove_army(src)
	return true


## Disband an army standing in its home town: units rejoin the garrison.
func disband_army(army_id: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("disband_army", [army_id])
	var a: Army = army(army_id)
	if a == null or a.state == Army.State.MARCHING or a.location() != a.origin:
		return false
	var home: Town = town(a.origin)
	if home == null or home.owner != a.owner:
		return false
	Town.add_units(home.away, a.units, -1)
	Town.add_units(home.units, a.units)
	_deposit_loot(a, home)
	_remove_army(a)
	resources_changed.emit(home.id)
	return true


func _deposit_loot(a: Army, home: Town) -> void:
	for r: String in a.loot:
		if r == "gold":
			Treasury.add(home, int(a.loot[r]))
		else:
			home.stock[r] = minf(float(home.stock.get(r, 0.0)) + float(a.loot[r]), Economy.cap(home, r))
	a.loot = {}


func _friendly_site(owner: String, site_id: String) -> bool:
	var s: Town = site(site_id)
	return s != null and (s.owner == owner or diplomacy.allied(s.owner, owner))


## Default target for an order: RETURN / RETREAT go home; defend orders use
## the town the army stands in, else the nearest friendly town, else home.
func default_target(a: Army, order: Army.Order) -> String:
	match order:
		Army.Order.RETURN, Army.Order.RETREAT:
			return a.origin
		Army.Order.DEFEND_OUTSKIRTS, Army.Order.DEFEND_WALLS:
			var here: String = a.location()
			if here != "" and site(here) != null and _friendly_site(a.owner, here):
				return here
			var best: String = a.origin
			var best_d: float = INF
			for id: String in town_order:
				if _friendly_site(a.owner, id):
					var r: Dictionary = a.route_to(id, roads)
					if not (r["path"] as Array).is_empty():
						var d: float = float(r["length"]) - float(r["travelled"])
						if d < best_d:
							best_d = d
							best = id
			return best
	return ""


## "" when army `army_id` may take `order` towards `target` now.
func order_block_reason(army_id: int, order: Army.Order, target: String = "", via: String = "") -> String:
	if not campaign.allows("military"):
		return "Armies unlock in a later mission"
	var a: Army = army(army_id)
	if a == null:
		return "No such army"
	# Retreat out of a fight is always allowed; the 75% recall lock only stops
	# changing an offensive march that has not reached the walls yet.
	if a.engagement_id >= 0:
		if order != Army.Order.RETREAT:
			return "In battle (Retreat X to pull out)"
	elif a.order_locked():
		return "Too close to recall (%d%%)" % roundi(float(Defs.mil("recall_max_progress")) * 100.0)
	if target == "":
		target = default_target(a, order)
	match order:
		Army.Order.NONE:
			return "Bad order"
		Army.Order.ATTACK, Army.Order.RAID:
			var dest: Town = site(target)
			if dest == null:
				return "Pick a target"
			if dest.owner == a.owner:
				return "That site is yours"
			if diplomacy.allied(dest.owner, a.owner):
				return "Allies can't attack each other"
			if peace_block_reason(a.owner, dest.owner) != "":
				return peace_block_reason(a.owner, dest.owner)
		Army.Order.DEFEND_OUTSKIRTS, Army.Order.DEFEND_WALLS:
			if site(target) == null or not _friendly_site(a.owner, target):
				return "Can only defend your own or allied towns"
		Army.Order.HALT:
			if target != "" and not roads.nodes.has(target):
				return "Unknown road point"
	if via != "" and (order not in [Army.Order.ATTACK, Army.Order.RAID] or _order_route(a, target, via).is_empty()):
		return "No road through that junction"
	if target != "" and a.location() != target and (a.route_to(target, roads)["path"] as Array).is_empty():
		return "No road"
	if (order == Army.Order.ATTACK or order == Army.Order.RAID) \
			and not (a.order == order and a.order_target == target):
		var cost_reason: String = send_cost_block_reason(a.origin, a.units,
			Army.Mode.RAID if order == Army.Order.RAID else Army.Mode.CAPTURE)
		if cost_reason != "":
			return cost_reason
	return ""


## Path preview {"path", "length", "eta", "target"} for an order (no state change).
func preview_order(army_id: int, order: Army.Order, target: String = "", via: String = "") -> Dictionary:
	var a: Army = army(army_id)
	if a == null:
		return {}
	if target == "":
		target = default_target(a, order)
	if target == "" or a.location() == target:
		return {"path": [] as Array[String], "length": 0.0, "eta": 0.0, "target": target}
	var r: Dictionary = _order_route(a, target, via)
	if r.is_empty():
		return {}
	var left: float = float(r["length"]) - float(r["travelled"])
	var mult: float = float(Defs.mil("retreat_speed_mult")) if order == Army.Order.RETREAT else 1.0
	var march: float = roads.march_length(r["path"], float(r["travelled"]))
	var eta: float = a.reform_left + Army.eta_for(march, a.units, mult * a.stance_march_mult())
	var out: Dictionary = {"path": r["path"], "length": left, "eta": eta, "target": target, "route": r}
	_preview_terrain(out, target)
	return out


func _order_route(a: Army, target: String, via: String) -> Dictionary:
	if via == "":
		return a.route_to(target, roads)
	if via == target or a.location() == target or roads.nodes.get(via, {}).get("kind", "") != "waypoint":
		return {}
	return roads.route_via(a.current_edge(), roads.position_along(a.path, a.travelled), via, target)


## Issues an order. The single order API used by the player UI and the AI.
func issue_order(army_id: int, order: Army.Order, target: String = "", via: String = "") -> bool:
	var _cmd_guard: RefCounted = _record_command("issue_order", [army_id, order, target, via])
	if order_block_reason(army_id, order, target, via) != "":
		return false
	var a: Army = army(army_id)
	if target == "":
		target = default_target(a, order)
	var was_attacking: bool = a.order == Army.Order.ATTACK or a.order == Army.Order.RAID
	if a.engagement_id >= 0:
		# Ordered retreat out of a fight: the morale-break rules apply.
		var e: Engagement = engagement(a.engagement_id)
		if e != null:
			e.start_retreat(a)
			if a.owner == PLAYER_TOWN:
				log_event("%s retreats from battle" % (a.name if a.name != "" else "Army"))
			return true
	warnings.erase(a.id)
	a.off_road = false
	a.raid = {}
	var launching: bool = (order == Army.Order.ATTACK or order == Army.Order.RAID) \
		and not (a.order == order and a.order_target == target)
	if launching and not _pay_send_cost(a.origin, a.units,
			Army.Mode.RAID if order == Army.Order.RAID else Army.Mode.CAPTURE):
		return false
	if order != Army.Order.RAID:
		a.raid_targets.clear()
	# A RAID with an empty list raids every available unburned outer tile of
	# the town (section 12 F); an explicit list is visited first, then the rest.
	a.order = order
	a.order_target = target
	a.speed_mult = float(Defs.mil("retreat_speed_mult")) if order == Army.Order.RETREAT else 1.0
	a.intercept_army = -1
	match order:
		Army.Order.ATTACK:
			a.mode = Army.Mode.CAPTURE
		Army.Order.RAID:
			a.mode = Army.Mode.RAID
		Army.Order.DEFEND_OUTSKIRTS, Army.Order.DEFEND_WALLS:
			a.mode = Army.Mode.REINFORCE
		Army.Order.RETURN, Army.Order.RETREAT:
			a.mode = Army.Mode.RETURN
		Army.Order.HALT:
			a.mode = Army.Mode.INTERCEPT
	if order == Army.Order.HALT and (target == "" or a.location() == target):
		a.state = Army.State.HALTED
	elif a.location() == target:
		_on_order_reached(a)
	else:
		a.follow(_order_route(a, target, via))
		march_ordered.emit(a, launching)
	if order == Army.Order.ATTACK or order == Army.Order.RAID:
		_met.clear()
		if towns.has(target):
			_warn(a, target)
		if launching:
			if order == Army.Order.RAID:
				raid_launched.emit(a.id, a.raid_targets.duplicate(true))
				raid_incoming.emit(target, a.id)
			else:
				capture_launched.emit(a.id, target)
				capture_incoming.emit(target, a.id)
	elif was_attacking:
		army_recalled.emit(a)
	if a.owner == PLAYER_TOWN:
		var where: String = site(target).display_name if site(target) != null else String(roads.nodes.get(target, {}).get("name", target))
		log_event("%s: %s %s%s" % [a.name if a.name != "" else "Army", a.order_name(), where,
			", ETA %s" % format_clock(army_eta(a)) if a.state == Army.State.MARCHING else ""])
	return true


## Called when an order-driven army reaches (or already stands on) its target.
func _on_order_reached(a: Army) -> void:
	match a.order:
		Army.Order.DEFEND_OUTSKIRTS, Army.Order.DEFEND_WALLS:
			if _friendly_site(a.owner, a.order_target):
				a.station(a.order_target, Army.State.DEPLOYED)
			else:
				a.turn_home()
		Army.Order.HALT:
			a.station(a.order_target, Army.State.HALTED)
			if campaign.active() and a.owner == PLAYER_TOWN and roads.nodes[a.order_target]["kind"] == "waypoint":
				campaign.road_posts[a.order_target] = true
		Army.Order.RETURN, Army.Order.RETREAT:
			_arrive_home(a)


## A returning formed army stands in its home square again (loot banked).
func _arrive_home(a: Army) -> void:
	var home: Town = town(a.origin)
	if home == null or home.owner != a.owner:
		# The town changed hands: its old away books were already cleared.
		_remove_army(a)
		return
	if a.disband_on_return:
		_remove_away(home, a.owner, a.units)
		Town.add_units(home.units, a.units)
		_deposit_loot(a, home)
		_remove_army(a)
	else:
		var had_loot: String = _loot_text(a.loot, ", banked ")
		_deposit_loot(a, home)
		a.order = Army.Order.NONE
		a.order_target = ""
		a.speed_mult = 1.0
		a.mode = Army.Mode.REINFORCE
		a.station(a.origin)
		if a.owner == PLAYER_TOWN:
			log_event("%s home in %s: %d units%s" % [a.name, home.display_name, a.size(), had_loot])
	resources_changed.emit(home.id)


## Armies standing still at `site_id` that help defend it against `attacker`.
## `outskirts` true: DEFEND_OUTSKIRTS armies; false: wall defenders (DEFEND_WALLS
## or idle armies in the square).
func stationed_defenders(site_id: String, attacker: String, outskirts: bool) -> Array[Army]:
	var out: Array[Army] = []
	for a: Army in armies:
		if a.owner == attacker or diplomacy.allied(a.owner, attacker) or a.location() != site_id:
			continue
		if not _friendly_site(a.owner, site_id):
			continue
		if outskirts and a.state == Army.State.DEPLOYED and a.order == Army.Order.DEFEND_OUTSKIRTS:
			out.append(a)
		elif not outskirts and (a.state == Army.State.IDLE or (a.state == Army.State.DEPLOYED and a.order == Army.Order.DEFEND_WALLS)):
			out.append(a)
	return out


## Order-driven attack on a site. Outskirts defenders are fought first as a
## live Engagement in the outskirts ring (no walls); the army re-arrives when
## it wins and only then assaults the walls: a live SIEGE Engagement at the
## gate with the garrison and wall defenders (docs 1.6). Nothing is resolved
## instantly.
func _order_battle(a: Army, home: Town, dest: Town) -> void:
	if not armies.has(a) or a.mode == Army.Mode.RETURN or a.size() <= 0:
		return
	# A town that became ours / allied while the army marched is not a target.
	if dest.owner == a.owner or diplomacy.allied(dest.owner, a.owner):
		a.turn_home()
		return
	if _engage_outskirts(a, dest):
		return
	var running: Engagement = siege_at(dest.id)
	if running != null:
		var side: int = join_side(running, a)
		if side == BattleSim.ATTACKER:
			var at: Vector3 = running.center - running.fwd * float(Defs.mil("siege_deploy_distance"))
			a.off_road = true
			a.world_pos = at
			running.add_army(a, side, at, home)
			a.engagement_id = running.id
		else:
			a.turn_home()
		return
	# Issue #212: friends of a siege camp join it; a new attacker may invest.
	var camp: Dictionary = siege_camp(dest.id)
	if not camp.is_empty() and (String(camp["owner"]) == a.owner or diplomacy.allied(String(camp["owner"]), a.owner)):
		_camp_add_army(camp, a, dest)
		return
	if camp.is_empty() and _siege_wants_camp(a, dest):
		_siege_open_camp(a, dest)
		return
	var e: Engagement = _start_siege(a, home, dest)
	if a.mode == Army.Mode.CAPTURE:
		sieges.assault_start[e.id] = clock
		sieges.bump("assaults")


## The live siege at `site_id`, or null.
func siege_at(site_id: String) -> Engagement:
	for e: Engagement in engagements:
		if e.siege and e.site_id == site_id:
			return e
	return null


## Wall / garrison assault: the garrison mans the walls (ranged in the wall
## slots, melee 6 m inside the gate), DEFEND_WALLS and idle armies in the
## square join it, and the attacker deploys outside the gate.
func _start_siege(a: Army, home: Town, dest: Town) -> Engagement:
	# The army has arrived: its incoming-attack warning is done (GDD 15).
	warnings.erase(a.id)
	var walls: Array[Army] = stationed_defenders(dest.id, a.owner, false)
	var garrison: Dictionary = _clean_units(dest.units)
	# The garrison steps out onto the walls (still counted in upkeep / pop).
	dest.units = {}
	Town.add_units(dest.away, garrison)
	var e := Engagement.create_siege(_next_engagement_id, dest, roads.position_of(dest.id), a, home, garrison, rng.randi())
	_next_engagement_id += 1
	a.engagement_id = e.id
	a.off_road = true
	a.world_pos = e.center - e.fwd * float(Defs.mil("siege_deploy_distance"))
	for w: Army in walls:
		if w.engagement_id >= 0:
			continue
		e.add_army(w, BattleSim.DEFENDER, e.center + e.fwd * 6.0, town(w.origin))
		w.engagement_id = e.id
	engagements.append(e)
	_wire_combat(e)
	_remember_visible_battle(e)
	engagement_started.emit(e)
	resources_changed.emit(dest.id)
	if a.owner == PLAYER_TOWN or dest.owner == PLAYER_TOWN:
		var note: String = ""
		if dest.level("wall") >= int(Defs.mil("capture_needs_siege_engine_wall_level")) and int(a.units.get("siege_engine", 0)) <= 0:
			note = " - Wall L%d: no Siege Engine, the gate will hold" % dest.level("wall")
		log_event("Siege of %s: %s at the walls (Space to watch)%s" % [dest.display_name, a.name if a.owner == PLAYER_TOWN and a.name != "" else owner_name(a.owner), note])
	return e


## Starts (or joins) a live outskirts fight between attacker `a`, standing at
## `dest`, and the hostile DEFEND_OUTSKIRTS armies there. True when `a` is now
## fighting (or must wait for its turn) instead of assaulting the walls.
func _engage_outskirts(a: Army, dest: Town) -> bool:
	var outs: Array[Army] = stationed_defenders(dest.id, a.owner, true)
	if outs.is_empty():
		return false
	for o: Army in outs:
		if o.engagement_id < 0:
			continue
		var busy: Engagement = engagement(o.engagement_id)
		if busy == null:
			continue
		var side: int = join_side(busy, a)
		if side >= 0:
			var at: Vector3 = a.position(roads)
			a.off_road = true
			a.world_pos = at
			busy.add_army(a, side, at, town(a.origin))
			a.engagement_id = busy.id
			return true
	var d: Army = null
	for o: Army in outs:
		if o.engagement_id < 0:
			d = o
			break
	if d == null:
		return false
	# Face the road the attacker came in on: attacker at the ring's inner
	# edge, defender a few metres towards the walls.
	var tp: Vector3 = roads.position_of(dest.id)
	var from: Vector3 = roads.position_of(a.path[a.path.size() - 2]) if a.path.size() >= 2 else tp + Vector3(0, 0, 1)
	var dir: Vector3 = Vector3(from.x - tp.x, 0, from.z - tp.z)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, 1)
	var pa: Vector3 = tp + dir * (Outskirts.inner_radius() + 10.0)
	var pd: Vector3 = tp + dir * (Outskirts.inner_radius() + 3.0)
	a.off_road = true
	a.world_pos = pa
	d.off_road = true
	d.world_pos = pd
	_start_engagement(a, pa, d, pd, dest.id)
	return true


# --- Real-time map combat (redesign Phase B1, docs/REDESIGN_ARMIES_UI.md 1.3-1.5, 1.9)

func engagement(engagement_id: int) -> Engagement:
	for e: Engagement in engagements:
		if e.id == engagement_id:
			return e
	return null


## Keep Army's physical distance for positioning and pay each edge's march cost.
func _advance_on_roads(a: Army, dt: float) -> bool:
	if roads.march_speeds.is_empty() or a.off_road or a.state != Army.State.MARCHING \
			or a.engagement_id >= 0 or dt <= a.reform_left:
		return a.advance(dt)
	var budget: float = (dt - a.reform_left) * a.speed * a.speed_mult * a.stance_march_mult()
	var before: float = a.travelled
	a.reform_left = 0.0
	a.travelled += roads.march_distance(a.path, a.travelled, budget)
	if is_equal_approx(a.travelled, a.path_length):
		a.travelled = a.path_length
	if a.owner == PLAYER_TOWN and a.travelled > before:
		_scout_tracks(a.path, before, a.travelled)
	return a.arrived()


func _scout_tracks(path: Array[String], from: float, to: float) -> void:
	var offset: float = 0.0
	for i: int in range(1, path.size()):
		if offset >= to:
			break
		offset += roads.edge_length(path[i - 1], path[i])
		if offset > from:
			var key: String = RoadGraph.edge_key(path[i - 1], path[i])
			if roads.routes.get(key, "") == "track" and not scouted_tracks.has(key):
				scouted_tracks[key] = true
				roads.invalidate_routes("scouted_track")


func army_eta(a: Army) -> float:
	if a.state != Army.State.MARCHING or a.engagement_id >= 0:
		return 0.0
	var march: float = roads.march_length(a.path, a.travelled)
	return a.reform_left + march / maxf(a.speed * a.speed_mult * a.stance_march_mult(), 0.001)


## Moves armies, starts / joins / steps battles and raids. Long steps are cut
## into slices (map_sim_step) so armies can't walk through each other.
func _step_armies(dt: float) -> void:
	var slice: float = float(Defs.mil("map_sim_step"))
	var left: float = dt
	while left > 0.0:
		var h: float = minf(left, slice)
		left -= h
		for a: Army in armies.duplicate():
			if not armies.has(a):
				continue
			if a.reinforce_target >= 0:
				_step_walker(a, h)
				continue
			if _advance_on_roads(a, h):
				_on_arrival(a)
			elif armies.has(a) and a.state == Army.State.MARCHING and a.engagement_id < 0:
				_check_raid_entry(a)
		_check_meetings()
		_outskirts_defence()
		_join_engagements()
		for a: Army in armies.duplicate():
			if armies.has(a) and a.state == Army.State.RAIDING:
				_step_raid(a, h)
		_step_engagements(h)


## Both armies stop; after the 2 s deploy they fight in place.
func _start_engagement(a: Army, pa: Vector3, b: Army, pb: Vector3, site_id: String = "") -> Engagement:
	var e := Engagement.create(_next_engagement_id, a, pa, town(a.origin), b, pb, town(b.origin), rng.randi())
	_next_engagement_id += 1
	e.site_id = site_id
	e.set_terrain(Terrain.of_node(site_id, roads) if site_id != "" else Terrain.of_army(b, roads))
	a.engagement_id = e.id
	b.engagement_id = e.id
	engagements.append(e)
	_wire_combat(e)
	_remember_visible_battle(e)
	engagement_started.emit(e)
	if a.owner == PLAYER_TOWN or b.owner == PLAYER_TOWN:
		var where: String = "outskirts of %s" % site(site_id).display_name if site(site_id) != null else "road"
		log_event("Battle on the %s: %s vs %s (Space to watch)" % [where, owner_name(a.owner), owner_name(b.owner)])
	return e


func _remember_visible_battle(e: Engagement) -> void:
	if engagement_visible(e, PLAYER_TOWN):
		latest_battle_pos = e.center
		has_latest_battle = true


## Friends of `a` on one side and a foe on the other: that side, else -1.
func join_side(e: Engagement, a: Army) -> int:
	var friend: Array[bool] = [false, false]
	var foe: Array[bool] = [false, false]
	for s: int in 2:
		for o: Army in e.sides[s]:
			if e.left.has(o.id):
				continue
			if o.owner == a.owner or diplomacy.allied(o.owner, a.owner):
				friend[s] = true
			elif hostile(a, o):
				foe[s] = true
	# Issue #170: a siege's garrison is the defending side even with no army
	# there, so a second attacker (Commit reserves) can join the assault.
	if e.siege:
		var st: Town = site(e.site_id)
		if st != null:
			if st.owner == a.owner or diplomacy.allied(st.owner, a.owner):
				friend[BattleSim.DEFENDER] = true
			else:
				foe[BattleSim.DEFENDER] = true
	for s: int in 2:
		if foe[1 - s] and not foe[s] and (friend[s] or not friend[1 - s]):
			return s
	return -1


## Armies entering an engagement ring join it (allies on their ally's side).
func _join_engagements() -> void:
	var radius: float = float(Defs.mil("engagement_radius"))
	for e: Engagement in engagements:
		for a: Army in armies:
			if a.engagement_id >= 0 or a.size() <= 0 or e.has_army(a):
				continue
			if a.state == Army.State.IDLE or (a.state == Army.State.DEPLOYED and a.order != Army.Order.DEFEND_OUTSKIRTS):
				continue
			if a.order == Army.Order.RETREAT:
				continue
			var p: Vector3 = a.position(roads)
			if Vector2(p.x, p.z).distance_to(Vector2(e.center.x, e.center.z)) > radius:
				continue
			var side: int = join_side(e, a)
			if side < 0:
				continue
			e.add_army(a, side, p, town(a.origin))
			a.engagement_id = e.id


## Issue #217: true when a player army fights in `e` or it is a siege of a player site.
func _player_in_engagement(e: Engagement) -> bool:
	for a: Army in e.active_armies():
		if a.owner == PLAYER_TOWN:
			return true
	if e.siege:
		var s: Town = site(e.site_id)
		if s != null and s.owner == PLAYER_TOWN:
			return true
	return false


## Presentation only: the camera is far from `e` (skip close-up FX).
func view_far(e: Engagement) -> bool:
	return has_view and Vector2(e.center.x - view_point.x, e.center.z - view_point.z).length() > float(Defs.mil("far_view_distance"))


func _step_engagements(dt: float) -> void:
	var morale: float = float(Defs.mil("morale_retreat_strength"))
	for e: Engagement in engagements.duplicate():
		# Issue #217: the tick rate is a sim input, so it must not follow the
		# camera. Fights the player takes part in run near (10 Hz), the rest far.
		e.set_far(not _player_in_engagement(e))
		var was_open: bool = e.breach_age >= 0.0
		_sync_focus(e)
		e.step(dt)
		if e.siege and not was_open and e.breach_age >= 0.0:
			_on_breach(e)
		if not e.sim.finished and not e.deploying():
			for a: Army in e.active_armies():
				if e.retreating.has(a.id) or a.fight_to_last:
					continue
				if e.siege and e.side_of(a) == BattleSim.DEFENDER:
					# Wall defenders hold to the last: they are home.
					continue
				if e.alive_of(a) > 0 and e.strength_of(a) <= e.retreat_threshold(a, morale):
					e.start_retreat(a)
					if a.owner == PLAYER_TOWN:
						log_event("%s breaks and retreats at %d%% strength" % [a.name if a.name != "" else "Army", roundi(e.strength_of(a) * 100.0)])
		for aid: int in e.retreating.keys():
			if float(e.retreating[aid]) <= 0.0:
				var ra: Army = army(aid)
				if ra == null:
					e.retreating.erase(aid)
					continue
				e.withdraw(ra)
				_leave_engagement(e, ra, true)
		if e.sim.finished:
			_end_engagement(e)


## Books the army's losses and frees it from the fight. `fled`: it runs home
## (RETREAT, +20% speed) and drops its loot for the victors.
func _leave_engagement(e: Engagement, a: Army, fled: bool) -> void:
	if e.left.has(a.id):
		return
	e.left[a.id] = true
	var lost: Dictionary = e.losses(a)
	var home: Town = town(a.origin)
	_remove_away(home, a.owner, lost)
	a.units = e.survivors(a)
	a.speed = Army.march_speed(a.units)
	a.engagement_id = -1
	_after_battle_v3(e, a)
	if a.owner == PLAYER_TOWN:
		stats["units_lost"] = int(stats["units_lost"]) + Town.count_units(lost)
	if not fled:
		return
	for r: String in a.loot:
		e.loot_pool[r] = float(e.loot_pool.get(r, 0.0)) + float(a.loot[r])
	a.loot = {}
	if a.size() <= 0:
		_remove_army(a)
		return
	if a.order != Army.Order.NONE:
		a.order = Army.Order.RETREAT
	a.speed_mult = float(Defs.mil("retreat_speed_mult"))
	a.turn_home()


func _end_engagement(e: Engagement) -> void:
	if e.siege:
		_end_siege(e)
		return
	var win: int = e.winner_side()
	var result := BattleResult.new()
	result.attacker_won = win == BattleSim.ATTACKER
	result.context = BattleSim.Context.ROAD
	result.duration = e.sim.time
	var first: Array[Army] = [null, null]
	for s: int in 2:
		for a: Army in e.sides[s]:
			if first[s] == null:
				first[s] = a
				var surv: Dictionary = e.survivors(a)
				var lost: Dictionary = e.losses(a)
				if s == 0:
					result.attacker_survivors = surv
					result.attacker_losses = lost
				else:
					result.defender_survivors = surv
					result.defender_losses = lost
			if e.left.has(a.id):
				continue
			if s == win:
				_leave_engagement(e, a, false)
				if a.size() <= 0:
					_remove_army(a)
					continue
				a.reform_left = float(Defs.mil("reform_time"))
				a.peak_size = maxi(a.peak_size, a.size())
				if a.mode == Army.Mode.INTERCEPT and a.order == Army.Order.NONE:
					a.turn_home()
			else:
				_leave_engagement(e, a, true)
	var pool: Dictionary = e.loot_pool.duplicate()
	_recover_loot(e, win)
	result.kills = e.sim.kills.duplicate()
	engagements.erase(e)
	battle_feed.erase(e.id)
	var winner_owner: String = first[win].owner if win >= 0 and first[win] != null else ""
	var loser_owner: String = first[1 - win].owner if win >= 0 and first[1 - win] != null else ""
	_arc_battle(winner_owner, loser_owner)
	var player_lost: Dictionary = {}
	if first[0] != null and first[0].owner == PLAYER_TOWN:
		player_lost = result.attacker_losses
	elif first[1] != null and first[1].owner == PLAYER_TOWN:
		player_lost = result.defender_losses
	# Units lost are already counted in _leave_engagement; only tally the win.
	if winner_owner == PLAYER_TOWN:
		stats["battles_won"] = int(stats["battles_won"]) + 1
	elif loser_owner == PLAYER_TOWN:
		stats["battles_lost"] = int(stats["battles_lost"]) + 1
	var involves_player: bool = false
	for s: int in 2:
		for a: Army in e.sides[s]:
			if a.owner == PLAYER_TOWN:
				involves_player = true
	if involves_player and win >= 0:
		log_event("Battle won by %s (you lost %d)" % [owner_name(winner_owner), Town.count_units(player_lost)])
	if first[0] != null and first[1] != null:
		road_battle_resolved.emit(first[0], first[1], result)
	_file_report(e, win, {"loot": pool if win >= 0 else {}})
	if sieges.field_battles.has(e.id):
		_siege_field_done(e, win)
	engagement_ended.emit(e)


## The gate (or a wall segment) broke: the town shows the broken gate / gap.
func _on_breach(e: Engagement) -> void:
	var t: Town = site(e.site_id)
	if t == null:
		return
	t.breach = "wall" if e.sim.wall_breached else "gate"
	walls_changed.emit(t.id)
	for side: Array in e.sides:
		for a: Army in side:
			if a.owner == PLAYER_TOWN or t.owner == PLAYER_TOWN:
				log_event("BREACH at %s: the %s is down, fighting in the gap" % [t.display_name, t.breach])
				return


## Ends a siege: books every army, hands the garrison survivors back, and on
## a completed capture ring flips the town (level loss, halved stock, GDD 5).
func _end_siege(e: Engagement) -> void:
	var win: int = e.winner_side()
	var dest: Town = site(e.site_id)
	engagements.erase(e)
	battle_feed.erase(e.id)
	var garrison_in: Dictionary = e.joined_units.get(Engagement.GARRISON_KEY, {})
	var garrison_left: Dictionary = e.survivors_of(Engagement.GARRISON_KEY)
	var def_owner: String = dest.owner
	Town.add_units(dest.away, garrison_in, -1)
	var lead: Army = null
	for a: Army in e.sides[0]:
		if not e.left.has(a.id) and (lead == null or e.alive_of(a) > e.alive_of(lead)):
			lead = a
	var att_owner: String = lead.owner if lead != null else (e.sides[0][0] as Army).owner
	var involves_player: bool = att_owner == PLAYER_TOWN or def_owner == PLAYER_TOWN
	var result := BattleResult.new()
	result.attacker_won = win == BattleSim.ATTACKER
	result.context = e.sim.context
	result.duration = e.sim.time
	result.gate_damage = e.sim.gate_damage
	result.wall_damage = e.sim.wall_damage
	result.gate_breached = e.sim.has_wall() and e.sim.gate_open()
	result.kills = e.sim.kills.duplicate()
	result.defender_survivors = garrison_left
	result.defender_losses = e.losses_of(Engagement.GARRISON_KEY)
	if e.sides[0].size() > 0:
		var first: Army = e.sides[0][0]
		result.attacker_survivors = e.survivors(first)
		result.attacker_losses = e.losses(first)
	if win == BattleSim.DEFENDER and e.sim.note == "" and e.sim.has_wall() and not e.sim.gate_open() \
			and dest.level("wall") >= int(Defs.mil("capture_needs_siege_engine_wall_level")):
		e.sim.note = "Wall L%d needs a Siege Engine" % dest.level("wall")
	result.note = e.sim.note
	for s: int in 2:
		for a: Army in e.sides[s]:
			if e.left.has(a.id):
				continue
			if s == win:
				_leave_engagement(e, a, false)
				if a.size() <= 0:
					_remove_army(a)
					continue
				a.reform_left = float(Defs.mil("reform_time"))
				a.peak_size = maxi(a.peak_size, a.size())
			elif s == BattleSim.DEFENDER and a.origin == dest.id:
				# The town's own wall armies fall with it.
				_leave_engagement(e, a, false)
				var home: Town = town(a.origin)
				_remove_away(home, a.owner, a.units)
				a.units = {}
				_remove_army(a)
			else:
				_leave_engagement(e, a, true)
	# The garrison is not an Army, so its losses are not counted by
	# _leave_engagement; add them when the player is the defender.
	var garrison_losses: Dictionary = e.losses_of(Engagement.GARRISON_KEY) if def_owner == PLAYER_TOWN else {}
	_count_battle(att_owner if win == 0 else def_owner, def_owner if win == 0 else att_owner, garrison_losses)
	var captured: bool = false
	var spared: bool = win == BattleSim.ATTACKER and e.sim.captured and lead != null and armies.has(lead) \
		and War.can_capture(_capture_holders(e, lead)) and _accords_spare(dest, def_owner, att_owner)
	if spared:
		Town.add_units(dest.units, garrison_left)
		for a: Army in e.sides[0]:
			if armies.has(a) and a.engagement_id < 0 and a.mode != Army.Mode.RETURN:
				a.turn_home()
	elif win == BattleSim.ATTACKER and e.sim.captured and lead != null and armies.has(lead) and War.can_capture(_capture_holders(e, lead)):
		var home: Town = town(lead.origin)
		# Issue #150: the player's capturing army is kept as a selectable army
		# garrisoning the town (Defend Walls) instead of dissolving into the
		# garrison, so the one-army rule, Space and the picker stay valid.
		var keep_army: bool = _keeps_army_on_capture(lead)
		if not keep_army:
			_remove_away(home, lead.owner, lead.units)
		if roads != null:
			roads.invalidate_routes("capture")
		War.apply_capture(dest, lead.owner, home.color if home != null else dest.color,
			{} if keep_army else lead.units, production_mult_for(lead.owner))
		# Every capture can change who earns the fort production bonus.
		update_production_bonuses()
		captured = true
		_rehome_orphans(dest.id, def_owner)
		_arc_captured(dest.id, def_owner, att_owner)
		_chron_siege(e, dest, att_owner, def_owner, true)
		if keep_army:
			_garrison_with_army(lead, dest.id)
		else:
			_remove_army(lead)
		for a: Army in e.sides[0]:
			if a != lead and armies.has(a) and a.engagement_id < 0 and a.mode != Army.Mode.RETURN:
				a.turn_home()
		site_captured.emit(dest.id, att_owner)
		# The player's managed town may have just fallen: switch to one still held.
		player_town_id()
		if involves_player:
			log_event("%s captured by %s after holding the Town Hall for %ds" % [dest.display_name, owner_name(att_owner), roundi(e.sim.capture_time)])
		check_match_end()
	else:
		_chron_siege(e, dest, att_owner, def_owner, false)
		Town.add_units(dest.units, garrison_left)
		for a: Army in e.sides[0]:
			if not armies.has(a) or a.engagement_id >= 0:
				continue
			if win == BattleSim.ATTACKER and a.mode == Army.Mode.RAID:
				a.add_loot(War.take_loot(dest, a.carry_left()))
			if a.mode != Army.Mode.RETURN:
				a.turn_home()
		if involves_player:
			if win == BattleSim.ATTACKER and e.sim.captured:
				log_event("Siege of %s won, but too few units are left to hold it" % dest.display_name)
			elif win == BattleSim.ATTACKER:
				log_event("Siege of %s won" % dest.display_name)
			else:
				var why: String = " (%s)" % result.note if result.note != "" else ""
				log_event("Siege of %s failed%s: attackers lost %d units" % [dest.display_name, why, Town.count_units(result.attacker_losses)])
	# Issue #212: a wall brought down stays breached until repaired; a broken
	# gate is rebuilt after the fight.
	if e.sim.wall_breached and not SiegeWarfare.breached(dest):
		SiegeWarfare.break_section(dest)
		sieges.bump("breaches")
	var breach_now: String = "wall" if SiegeWarfare.breached(dest) else ""
	if dest.breach != breach_now:
		dest.breach = breach_now
		walls_changed.emit(dest.id)
	if sieges.assault_start.has(e.id):
		sieges.note_length(clock - float(sieges.assault_start[e.id]))
		sieges.assault_start.erase(e.id)
		sieges.bump("assault_captures" if captured else ("assault_wins" if win == BattleSim.ATTACKER else "assault_fails"))
	if lead != null:
		battle_resolved.emit(lead, dest.id, result)
	var carried: Dictionary = {}
	if win == BattleSim.ATTACKER and not captured:
		for a: Army in e.sides[0]:
			for r: String in a.loot:
				carried[r] = float(carried.get(r, 0.0)) + float(a.loot[r])
	_ops_note_siege(e, win == BattleSim.ATTACKER, captured)
	_file_report(e, win, {"captured": captured, "loot": carried, "defender_owner": def_owner})
	resources_changed.emit(dest.id)
	engagement_ended.emit(e)


## Issue #150: a player's formed army survives the capture it won. AI lords
## keep the GDD rule (survivors become the garrison) since their controller
## forms new strike forces from the garrison.
func _keeps_army_on_capture(a: Army) -> bool:
	return a != null and a.owner == PLAYER_TOWN and a.name != ""


## Stations `a` in the captured `site_id` as its wall defence. Its units stay
## on its home town's away books (upkeep, the one-army rule) as before.
func _garrison_with_army(a: Army, site_id: String) -> void:
	warnings.erase(a.id)
	a.off_road = false
	a.raid = {}
	a.reform_left = 0.0
	a.speed_mult = 1.0
	a.intercept_army = -1
	a.order = Army.Order.DEFEND_WALLS
	a.order_target = site_id
	a.mode = Army.Mode.REINFORCE
	a.station(site_id, Army.State.DEPLOYED)
	if a.owner == PLAYER_TOWN:
		log_event("%s holds %s" % [a.name if a.name != "" else "Army", site(site_id).display_name])


## Issue #150: the old owner's armies raised in a captured town (out raiding,
## walking home) are re-homed to the owner's nearest remaining town so their
## units, upkeep and return march stay valid. With no town left they keep the
## old rule (disbanded when they reach the lost town).
func _rehome_orphans(site_id: String, old_owner: String) -> void:
	for a: Army in armies.duplicate():
		if a.origin != site_id or a.owner != old_owner:
			continue
		var best: Town = null
		var best_len: float = INF
		for id: String in town_order:
			var t: Town = towns[id]
			if t.owner != old_owner or t.id == site_id:
				continue
			var p: Array[String] = roads.shortest_path(site_id, t.id)
			var l: float = roads.path_length(p) if not p.is_empty() else INF
			if best == null or l < best_len:
				best = t
				best_len = l
		if best == null:
			continue
		var clash: bool = false
		for other: Army in armies_of_town(best.id):
			clash = clash or other.name == a.name
		a.origin = best.id
		Town.add_units(best.away, a.units)
		if a.name != "" and clash:
			a.name = _next_army_name(best.id)
		if a.reinforce_target < 0 and a.engagement_id < 0 and (a.mode == Army.Mode.RETURN or a.location() == site_id):
			if a.order == Army.Order.NONE:
				a.order = Army.Order.RETURN
			a.turn_home()


## Loot dropped by the beaten side goes to the strongest victor: banked
## straight into its town when it fights at home, else carried.
func _recover_loot(e: Engagement, win: int) -> void:
	if e.loot_pool.is_empty() or win < 0:
		return
	var best: Army = null
	for a: Army in e.sides[win]:
		if armies.has(a) and a.size() > 0 and (best == null or a.size() > best.size()):
			best = a
	if best == null:
		return
	var at: Town = site(e.site_id) if e.site_id != "" else site(best.location())
	if at != null and at.owner == best.owner and towns.has(at.id):
		for r: String in e.loot_pool:
			if r == "gold":
				Treasury.add(at, int(e.loot_pool[r]))
			else:
				at.stock[r] = minf(float(at.stock.get(r, 0.0)) + float(e.loot_pool[r]), Economy.cap(at, r))
		resources_changed.emit(at.id)
	else:
		best.add_loot(e.loot_pool)
	if best.owner == PLAYER_TOWN:
		log_event("Recovered loot: %s" % _loot_text(e.loot_pool, "").trim_prefix(""))
	e.loot_pool = {}


# --- Raid reward & preview (docs section 12 D) ---

func _note_raid_suffered(p_owner: String) -> void:
	if p_owner == "" or p_owner == "neutral" or p_owner == "guild":
		return
	var rows: Array = _raid_events.get(p_owner, [])
	rows.append(clock)
	_raid_events[p_owner] = rows


func raids_suffered_recent(p_owner: String) -> int:
	var cfg: Dictionary = Defs.econ("raid_reward")
	var window: float = float(cfg.get("window_s", 300.0))
	var rows: Array = _raid_events.get(p_owner, [])
	var kept: Array = []
	for at: Variant in rows:
		if clock - float(at) < window:
			kept.append(float(at))
	_raid_events[p_owner] = kept
	return kept.size()


## Current raid reward % for an owner: 100 - 20 x raids in the last 300s,
## clamped to [20, 100]. Old raids age out automatically.
func raid_reward_pct(p_owner: String) -> int:
	var cfg: Dictionary = Defs.econ("raid_reward")
	var base: int = int(cfg.get("base_pct", 100))
	var penalty: int = int(cfg.get("penalty_pct", 20))
	var floor_pct: int = int(cfg.get("floor_pct", 20))
	return maxi(floor_pct, base - penalty * raids_suffered_recent(p_owner))


## {reward_pct, expected_loot (resources + gold), send_cost_gold} for a raid
## on `target_town`'s `tiles` (plot indices; empty = its richest fields).
func raid_preview(from_town: String, target_town: String, p_units: Dictionary, tiles: Array = []) -> Dictionary:
	var dest: Town = site(target_town)
	if dest == null:
		return {}
	var reward: int = raid_reward_pct(dest.owner)
	var mult: float = float(reward) / 100.0
	var plots: Array[int] = []
	if tiles.is_empty():
		plots = Outskirts.richest_fields(dest, int(Defs.mil("raid_max_fields")))
	else:
		for raw: Variant in tiles:
			if raw is Dictionary:
				plots.append(int((raw as Dictionary).get("plot", -1)))
			else:
				plots.append(int(raw))
	var expected: Dictionary = {}
	var treasury: int = Treasury.gold(dest)
	var gold: int = 0
	for plot: int in plots:
		if plot < 0 or plot >= dest.plots.size():
			continue
		var share: Dictionary = Outskirts.field_share(dest, plot, mult)
		for r: String in share:
			expected[r] = float(expected.get(r, 0.0)) + float(share[r])
		var payout: Dictionary = _raid_payout_at(treasury, mult)
		gold += int(payout["payout"])
		treasury -= int(payout["take"])
	if gold > 0:
		expected["gold"] = gold
	return {
		"reward_pct": reward,
		"expected_loot": expected,
		"send_cost_gold": send_cost_gold(p_units, Army.Mode.RAID),
	}


## One tile's payout: base 4g created + 8% of the defender's current gold
## taken from them, all scaled by the defender's raid reward %. Returns
## {"payout": whole gold the army carries, "take": part of that which comes
## out of the defender (the rest is the created base)}.
func _raid_payout_at(treasury: int, reward_mult: float) -> Dictionary:
	var cfg: Dictionary = Defs.econ("raid_tile_payout")
	var base: float = float(cfg.get("base_gold", 4))
	var share: float = float(cfg.get("defender_share", 0.08))
	var defender_full: int = int(floorf(float(maxi(treasury, 0)) * share))
	var payout: int = int(floorf((base + float(defender_full)) * clampf(reward_mult, 0.0, 10.0)))
	var take: int = mini(defender_full, int(floorf(float(defender_full) * clampf(reward_mult, 0.0, 10.0))))
	return {"payout": maxi(0, payout), "take": maxi(0, mini(take, maxi(treasury, 0)))}


## Pays this tile's gold loot out of the defender, then creates the base part.
## Never touches carry (gold ignores carry).
func _steal_raid_gold(a: Army, t: Town) -> int:
	var reward: float = float(a.raid.get("reward", 100)) / 100.0
	if a.commander != null and a.commander.is_ready():
		reward *= a.commander.effect("raid_loot")
	var payout: Dictionary = _raid_payout_at(Treasury.gold(t), reward)
	var got: int = 0
	if int(payout["take"]) > 0:
		got = Treasury.take(t, int(payout["take"]))
	var total: int = int(payout["payout"])
	if got < int(payout["take"]):
		total -= int(payout["take"]) - got
	a.raid["gold_taken"] = int(a.raid.get("gold_taken", 0)) + total
	return maxi(0, total)


# --- Outskirts raids (docs 1.5) ---

## A RAID army reaching a town's outskirts ring leaves the road to loot.
func _check_raid_entry(a: Army) -> void:
	if a.order != Army.Order.RAID or a.mode != Army.Mode.RAID or not towns.has(a.order_target):
		return
	if Outskirts.in_ring(roads.position_of(a.order_target), a.position(roads)):
		_begin_raid(a)


func _begin_raid(a: Army) -> void:
	var t: Town = town(a.order_target)
	if t == null or t.owner == a.owner or diplomacy.allied(t.owner, a.owner):
		a.turn_home()
		return
	# Explicit list first, then EVERY remaining unburned outer tile of this
	# town, one after another. No per-visit tile cap (section 12 F).
	var plots: Array[int] = []
	var seen: Dictionary = {}
	for raw: Variant in a.raid_targets:
		var tgt: Dictionary = raw
		if String(tgt.get("town_id", "")) != t.id:
			continue
		var plot: int = int(tgt.get("plot", -1))
		if plot < 0 or plot >= t.plots.size() or bool(t.plots[plot]["inside"]) \
				or t.plots[plot]["building"] == "" or int(t.plots[plot]["level"]) <= 0 \
				or bool(t.plots[plot].get("burned", false)) or seen.has(plot):
			continue
		seen[plot] = true
		plots.append(plot)
	for plot: int in Outskirts.richest_fields(t, 100000):
		if not seen.has(plot):
			seen[plot] = true
			plots.append(plot)
	if plots.is_empty():
		# No unburned outer building left here: move on / go home.
		a.raid = {"town": t.id, "targets": [] as Array, "i": 0, "t": 0.0,
			"entry": a.position(roads), "leaving": true, "reward": raid_reward_pct(t.owner)}
		_finish_raid_log(a, t)
		_leave_raid_town(a, t)
		return
	var here: Vector3 = a.position(roads)
	a.world_pos = here
	a.off_road = true
	a.state = Army.State.RAIDING
	# The army has arrived: its incoming-attack warning is done (GDD 15).
	warnings.erase(a.id)
	# The reward is evaluated as the army arrives; the arrival is then recorded
	# as a raid suffered, so this visit earns the current reward and later
	# visits (within 300s) earn the reduced one. This keeps the preview honest.
	var reward: int = raid_reward_pct(t.owner)
	_note_raid_suffered(t.owner)
	_arc_raided(t.owner, a.owner, t.display_name)
	_late_raided(t, a.owner)
	a.raid = {
		"town": t.id, "targets": plots, "i": 0, "t": 0.0, "entry": here,
		"leaving": false, "reward": reward, "gold_taken": 0,
	}
	if a.owner == PLAYER_TOWN:
		log_event("%s raids the outskirts of %s (reward %d%%)" % [a.name if a.name != "" else "Army", t.display_name, reward])
	elif t.owner == PLAYER_TOWN:
		log_event("Raiders in the outskirts of %s! (your raid reward is %d%%)" % [t.display_name, reward])


## Leaves the current town: walk to the next target town, else go home.
func _leave_raid_town(a: Army, t: Town) -> void:
	var here_town: String = String(a.raid.get("town", ""))
	var remaining: Array[Dictionary] = []
	for raw: Variant in a.raid_targets:
		var tgt: Dictionary = raw
		if String(tgt.get("town_id", "")) != here_town:
			remaining.append(tgt)
	a.raid_targets = remaining
	a.raid = {}
	a.off_road = false
	var next_town: String = ""
	for tgt: Dictionary in a.raid_targets:
		if roads.shortest_path(here_town, String(tgt["town_id"])).size() > 0:
			next_town = String(tgt["town_id"])
			break
	if next_town == "":
		a.turn_home()
		return
	a.order = Army.Order.RAID
	a.mode = Army.Mode.RAID
	a.order_target = next_town
	var next_path: Array[String] = roads.shortest_path(t.id, next_town)
	a.path = next_path
	a.path_length = roads.path_length(next_path)
	a.travelled = 0.0
	a.target = next_town
	a.state = Army.State.MARCHING
	march_ordered.emit(a, true)
	if a.owner == PLAYER_TOWN:
		log_event("%s marches on to %s" % [a.name if a.name != "" else "Army", town(next_town).display_name])


## Living hostile DEFEND_OUTSKIRTS armies in the ring stop all looting.
func outskirts_defended(town_id: String, attacker_owner: String) -> bool:
	for d: Army in armies:
		if d.order == Army.Order.DEFEND_OUTSKIRTS and d.order_target == town_id and d.size() > 0 \
				and d.state == Army.State.DEPLOYED and d.owner != attacker_owner and not diplomacy.allied(d.owner, attacker_owner):
			return true
	return false


## Seconds of looting done on the current field / needed (progress ring).
func raid_progress(a: Army) -> float:
	if a.raid.is_empty():
		return 0.0
	return clampf(float(a.raid["t"]) / float(Defs.econ("raid_burn_time_s")), 0.0, 1.0)


func _step_raid(a: Army, dt: float) -> void:
	if a.engagement_id >= 0 or a.raid.is_empty():
		return
	if a.reform_left > 0.0:
		a.reform_left = maxf(a.reform_left - dt, 0.0)
		return
	var t: Town = town(a.raid["town"])
	var step_len: float = a.speed * dt
	if t == null or t.owner == a.owner or diplomacy.allied(t.owner, a.owner):
		a.raid["leaving"] = true
	var town_pos: Vector3 = roads.position_of(String(a.raid["town"]))
	# Archers fire continuously at raiders anywhere in the ring (no wall needed).
	if t != null and Outskirts.in_ring(town_pos, a.world_pos):
		_wall_archers_fire(a, t, dt)
		if not armies.has(a):
			return
	if bool(a.raid["leaving"]):
		var entry: Vector3 = a.raid["entry"]
		a.world_pos = a.world_pos.move_toward(entry, step_len)
		if a.world_pos.distance_to(entry) < 0.05:
			_finish_raid_log(a, t)
			_leave_raid_town(a, t)
		return
	var targets: Array = a.raid["targets"]
	if int(a.raid["i"]) >= targets.size():
		a.raid["leaving"] = true
		return
	var f: int = int(targets[int(a.raid["i"])])
	if f < 0 or f >= t.plots.size() or bool(t.plots[f].get("burned", false)) \
			or t.plots[f]["building"] == "" or int(t.plots[f]["level"]) <= 0:
		a.raid["i"] = int(a.raid["i"]) + 1
		a.raid["t"] = 0.0
		return
	var goal: Vector3 = Outskirts.field_position(town_pos, t, f)
	a.world_pos = a.world_pos.move_toward(goal, step_len)
	if a.world_pos.distance_to(goal) > 0.5 or outskirts_defended(t.id, a.owner):
		return
	a.raid["t"] = float(a.raid["t"]) + dt
	if float(a.raid["t"]) < float(Defs.econ("raid_burn_time_s")):
		return
	# Successful raid: loot what fits (resources only; gold ignores carry),
	# then burn the tile no matter how much it held.
	var reward: float = float(a.raid.get("reward", 100)) / 100.0
	var got: Dictionary = Outskirts.loot_field(t, f, a.carry_left(), reward)
	var gold: int = _steal_raid_gold(a, t)
	if gold > 0:
		got["gold"] = int(gold)
	a.add_loot(got)
	t.burn_plot(f, clock)
	_ops_note_raid(a, t)
	fields_changed.emit(t.id)
	resources_changed.emit(t.id)
	tile_raided.emit(t.id, f, gold)
	# Player-facing loot shout (AlertBus banner): only for the player's raiders.
	var bus: Node = get_node_or_null("/root/AlertBus")
	if bus != null and a.owner == PLAYER_TOWN and gold > 0:
		bus.tile_raided.emit(gold)
	a.raid["i"] = int(a.raid["i"]) + 1
	a.raid["t"] = 0.0
	if a.owner == PLAYER_TOWN:
		var what: String = _loot_text(got, "").trim_prefix(", ")
		log_event("Raided %s (%s%s): %s" % [t.display_name, Defs.building(t.plots[f]["building"]).get("name", "plot"),
			" #%d" % (f + 1), what if what != "" else "nothing to loot, burned"])


func _finish_raid_log(a: Army, t: Town) -> void:
	if t == null or a.raid.is_empty():
		return
	if a.owner != PLAYER_TOWN and t.owner != PLAYER_TOWN:
		return
	var burned: int = 0
	for f: Variant in a.raid.get("targets", []):
		if int(f) >= 0 and int(f) < t.plots.size() and bool(t.plots[int(f)]["burned"]):
			burned += 1
	var text: String = "Raid on %s: %s" % [t.display_name, _loot_text(a.loot, "looted ") if not a.loot.is_empty() else "nothing to loot"]
	if burned > 0:
		text += ", burned %d field%s" % [burned, "" if burned == 1 else "s"]
	log_event(text)


## Garrison, DEFEND_WALLS and DEFEND_OUTSKIRTS archers shoot raiders anywhere
## in the outskirts ring. Wall levels give +15% damage per level; no Wall is
## needed. Archers in outskirts armies fire on top of their melee engagement.
func _wall_archers_fire(a: Army, t: Town, dt: float) -> void:
	var victim: String = ""
	for u: String in Defs.unit_order:
		if int(a.units.get(u, 0)) > 0:
			victim = u
			break
	if victim == "":
		return
	var wall_units: Dictionary = {}
	for d: Army in stationed_defenders(t.id, a.owner, false):
		if d.owner == t.owner:
			_add_ranged(wall_units, d.units)
	for d: Army in stationed_defenders(t.id, a.owner, true):
		if d.owner == t.owner:
			_add_ranged(wall_units, d.units)
	var home: Town = town(a.origin)
	a.wounds += Outskirts.wall_archer_dps(t, victim, wall_units, home) * dt
	while victim != "" and a.wounds > 0.0:
		var hp: float = float(Military.combatant_stats(victim, home)["hp"])
		if a.wounds < hp:
			break
		a.wounds -= hp
		a.units[victim] = int(a.units[victim]) - 1
		_remove_away(home, a.owner, {victim: 1})
		if int(a.units[victim]) <= 0:
			a.units.erase(victim)
			victim = ""
			for u: String in Defs.unit_order:
				if int(a.units.get(u, 0)) > 0:
					victim = u
					break
	if a.size() <= 0:
		if t.owner == PLAYER_TOWN or a.owner == PLAYER_TOWN:
			log_event("Archers of %s shot down the raiders" % t.display_name)
		_remove_army(a)
	else:
		a.speed = Army.march_speed(a.units)


static func _add_ranged(pool: Dictionary, units: Dictionary) -> void:
	for u: String in units:
		if int(units[u]) > 0 and String(Defs.unit(u).get("class", "")) == "ranged":
			pool[u] = int(pool.get(u, 0)) + int(units[u])


## DEFEND_OUTSKIRTS armies deploy where the threat enters the ring and
## engage hostile armies anywhere in it (no wall bonus).
func _outskirts_defence() -> void:
	for d: Army in armies.duplicate():
		if d.order != Army.Order.DEFEND_OUTSKIRTS or d.state != Army.State.DEPLOYED or d.engagement_id >= 0 or d.reform_left > 0.0:
			continue
		var tp: Vector3 = roads.position_of(d.order_target)
		var best: Army = null
		var best_d: float = INF
		for x: Army in armies:
			if x == d or x.engagement_id >= 0 or x.size() <= 0 or not hostile(d, x):
				continue
			if x.state != Army.State.MARCHING and x.state != Army.State.RAIDING and x.state != Army.State.HALTED:
				continue
			var p: Vector3 = x.position(roads)
			if not Outskirts.in_ring(tp, p):
				continue
			var dd: float = tp.distance_to(p)
			if dd < best_d:
				best_d = dd
				best = x
		if best == null:
			continue
		var xp: Vector3 = best.position(roads)
		var dir: Vector3 = Vector3(xp.x - tp.x, 0, xp.z - tp.z)
		dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, 1)
		var stand: Vector3 = tp + dir * minf(Outskirts.inner_radius() + 4.0, maxf(best_d - 6.0, 1.0))
		d.off_road = true
		d.world_pos = stand
		_start_engagement(best, xp, d, stand, d.order_target)


# --- Incoming-attack banner responses (docs 1.9) ---

## Formed army of `owner` best placed to answer a threat on `town_id`: free
## (not attacking, not fighting) and closest by road. Null when none.
func nearest_home_army(owner: String, town_id: String) -> Army:
	var best: Army = null
	var best_d: float = INF
	for a: Army in armies:
		if a.owner != owner or a.name == "" or a.engagement_id >= 0 or a.order_locked():
			continue
		if not ops.op_of_army(a.id).is_empty():
			continue
		if a.order == Army.Order.ATTACK or a.order == Army.Order.RAID or a.order == Army.Order.RETREAT:
			continue
		var d: float = 0.0
		if a.location() != town_id:
			var r: Dictionary = a.route_to(town_id, roads)
			if (r["path"] as Array).is_empty():
				continue
			d = float(r["length"]) - float(r["travelled"])
		if d < best_d:
			best_d = d
			best = a
	return best


## The garrison of `town_id` (formed into a new army) or the nearest home army.
func _responder(owner: String, town_id: String) -> Army:
	var t: Town = town(town_id)
	if t != null and t.owner == owner and t.unit_count() > 0 and create_block_reason(town_id, t.units) == "":
		var here: Army = nearest_home_army(owner, town_id)
		if here == null or here.location() != town_id:
			return create_army(town_id, t.units.duplicate())
	var a: Army = nearest_home_army(owner, town_id)
	if a == null and t != null and t.owner == owner and t.unit_count() > 0:
		a = create_army(town_id, t.units.duplicate())
	return a


## Road node where `defender` can stand before `attacker` gets there,
## as far out along the attacker's path as possible; else the town itself.
func best_intercept_node(attacker: Army, defender: Army) -> String:
	var town_id: String = String(warnings.get(attacker.id, {}).get("town", attacker.order_target))
	var first: String = ""
	for n: String in attacker.nodes_ahead():
		var prefix: Array[String] = attacker.path.slice(0, attacker.path.find(n) + 1)
		var attack_distance: float = roads.march_length(prefix, attacker.travelled)
		var att_t: float = attack_distance / maxf(attacker.speed * attacker.speed_mult, 0.001)
		var r: Dictionary = defender.route_to(n, roads)
		if defender.location() != n and (r["path"] as Array).is_empty():
			continue
		var dist: float = roads.march_length(r["path"], float(r["travelled"]))
		var def_t: float = Army.eta_for(dist, defender.units)
		if def_t + float(Defs.mil("deploy_time")) < att_t:
			# Combat v3 (issue #161): hold the best ground in reach (hill,
			# ford or bridge favour the defender), else the first spot.
			if Terrain.value(Terrain.of_node(n, roads), "defender_dealt", 1.0) > 1.0 or Terrain.value(Terrain.of_node(n, roads), "front_half_width", 0.0) > 0.0:
				return n
			if first == "":
				first = n
	return first if first != "" else town_id


## One-click answers to an incoming attack: "outskirts", "walls" or "road".
## Sends the garrison or the nearest home army; returns it (null if none).
func respond_to_warning(attacker_id: int, kind: String, owner: String = PLAYER_TOWN) -> Army:
	var _cmd_guard: RefCounted = _record_command("respond_to_warning", [attacker_id, kind, owner])
	var att: Army = army(attacker_id)
	if att == null or not warnings.has(attacker_id):
		return null
	var town_id: String = warnings[attacker_id]["town"]
	if not _friendly_site(owner, town_id):
		return null
	var a: Army = _responder(owner, town_id)
	if a == null:
		return null
	var ok: bool = false
	match kind:
		"outskirts":
			ok = issue_order(a.id, Army.Order.DEFEND_OUTSKIRTS, town_id)
		"walls":
			ok = issue_order(a.id, Army.Order.DEFEND_WALLS, town_id)
		"road":
			ok = issue_order(a.id, Army.Order.HALT, best_intercept_node(att, a))
	return a if ok else null


func set_fight_to_last(army_id: int, on: bool) -> void:
	var _cmd_guard: RefCounted = _record_command("set_fight_to_last", [army_id, on])
	var a: Army = army(army_id)
	if a != null:
		a.fight_to_last = on


func set_burn_fields(army_id: int, on: bool) -> void:
	var a: Army = army(army_id)
	if a != null:
		a.burn_fields = on


# --- Combat v2: hit feed and battle reports (issue #153) ---

func _wire_combat(e: Engagement) -> void:
	e.combat_hit.connect(_note_battle_hit)
	e.combat_hit.connect(combat_hit.emit)
	e.combat_casualty.connect(combat_casualty.emit)
	e.combat_rout.connect(_on_combat_rout)
	e.commander_down.connect(_on_commander_down)


## Files a battle report when the player fought in or could see `e`.
func _file_report(e: Engagement, win: int, extra: Dictionary) -> void:
	var involved: bool = String(extra.get("defender_owner", "")) == PLAYER_TOWN
	for side: Array in e.sides:
		for a: Army in side:
			involved = involved or a.owner == PLAYER_TOWN
	if not involved and not engagement_visible(e, PLAYER_TOWN):
		return
	var names: Dictionary = {}
	for o: String in all_owners():
		names[o] = owner_name(o)
	var where: Town = site(e.site_id)
	extra["time"] = clock
	var input: Dictionary = BattleReport.gather(e, win, PLAYER_TOWN, names, where.display_name if where != null else "the road", extra)
	var report: Dictionary = BattleReport.build(input)
	battle_reports.append(report)
	var keep: int = int(Combat.report_cfg().get("keep", 20))
	while battle_reports.size() > keep:
		battle_reports.pop_front()
	battle_report_filed.emit(report)


## Sets an army's stance (launch or on the march; live fights take it at once).
func set_army_stance(army_id: int, stance_id: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("set_army_stance", [army_id, stance_id])
	var a: Army = army(army_id)
	if a == null or not campaign.allows("stances") or not a.set_stance(stance_id):
		return false
	if campaign.active() and a.owner == PLAYER_TOWN:
		campaign.stances_used[stance_id] = true
	var e: Engagement = engagement(a.engagement_id) if a.engagement_id >= 0 else null
	if e != null:
		e.apply_stance(a)
	army_stance_changed.emit(army_id, stance_id)
	return true


# --- Combat v3 (issue #161): commanders, veterancy, terrain, morale --------

func commander(commander_id: int) -> Commander:
	for c: Commander in commanders:
		if c.id == commander_id:
			return c
	return null


## Commanders of `owner` (fallen ones only with `include_fallen`).
func commanders_of(owner: String, include_fallen: bool = false) -> Array[Commander]:
	var out: Array[Commander] = []
	for c: Commander in commanders:
		if c.owner == owner and (include_fallen or c.is_alive()):
			out.append(c)
	return out


func _new_commander(owner: String, town_id: String) -> Commander:
	var taken: Dictionary = {}
	for c: Commander in commanders:
		taken[c.name] = true
	var c: Commander = Commander.generate(_next_commander_id, owner, town_id, rng, taken)
	_next_commander_id += 1
	commanders.append(c)
	_commanders_hired[town_id] = int(_commanders_hired.get(town_id, 0)) + 1
	return c


## A newly formed army takes a reserve commander; a town's first army gets a
## free one, and AI lords always field one (up to the roster cap).
func _commander_for_new_army(a: Army) -> void:
	if a == null or a.commander != null or a.name == "":
		return
	var pick: Commander = null
	for c: Commander in commanders_of(a.owner):
		if c.army_id < 0 and (pick == null or (c.is_ready() and not pick.is_ready())):
			pick = c
	if pick == null:
		var free: bool = int(_commanders_hired.get(a.origin, 0)) == 0
		var cap: int = int(Commander.cfg().get("roster_cap", 6))
		if (free or a.owner != PLAYER_TOWN) and commanders_of(a.owner).size() < cap:
			pick = _new_commander(a.owner, a.origin)
	if pick == null:
		return
	pick.army_id = a.id
	a.commander = pick
	if a.owner == PLAYER_TOWN:
		log_event("%s takes command of %s (%s)" % [pick.name, a.name, pick.traits_text()])
	commanders_changed.emit()


## Gold to hire the next commander at `town_id` (the first one is free).
func commander_hire_cost(town_id: String) -> int:
	var n: int = int(_commanders_hired.get(town_id, 0))
	if n <= 0:
		return 0
	return int(Commander.cfg().get("hire_gold", 40)) + int(Commander.cfg().get("hire_gold_step", 20)) * (n - 1)


func commander_hire_block_reason(town_id: String) -> String:
	var t: Town = town(town_id)
	if t == null:
		return "Unknown town"
	if t.level("military") <= 0:
		return "Needs a Military"
	if commanders_of(t.owner).size() >= int(Commander.cfg().get("roster_cap", 6)):
		return "Roster full"
	if not Treasury.can_pay(t, commander_hire_cost(town_id)):
		return "Not enough gold"
	return ""


## Hires a commander at the Military, who takes an army without one if any.
func hire_commander(town_id: String) -> Commander:
	var _cmd_guard: RefCounted = _record_command("hire_commander", [town_id])
	if commander_hire_block_reason(town_id) != "":
		return null
	var t: Town = town(town_id)
	var cost: int = commander_hire_cost(town_id)
	if cost > 0 and not Treasury.pay(t, cost):
		return null
	var c: Commander = _new_commander(t.owner, town_id)
	for a: Army in armies_of_town(town_id):
		if a.commander == null and a.engagement_id < 0:
			c.army_id = a.id
			a.commander = c
			break
	if t.owner == PLAYER_TOWN:
		log_event("Hired %s (%s)%s" % [c.name, c.traits_text(), " for %s" % Currency.format(cost) if cost > 0 else ""])
	resources_changed.emit(town_id)
	commanders_changed.emit()
	return c


## "" when commander `commander_id` can take army `army_id`.
func assign_block_reason(commander_id: int, army_id: int) -> String:
	var c: Commander = commander(commander_id)
	var a: Army = army(army_id)
	if c == null or not c.is_alive():
		return "No such commander"
	if a == null or a.name == "" or a.owner != c.owner:
		return "No such army"
	if a.engagement_id >= 0 or (c.army_id >= 0 and army(c.army_id) != null and army(c.army_id).engagement_id >= 0):
		return "In battle"
	if a.commander == c:
		return "Already in command"
	return ""


## Puts a commander at the head of an army (the old one goes to the reserve).
func assign_commander(commander_id: int, army_id: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("assign_commander", [commander_id, army_id])
	if assign_block_reason(commander_id, army_id) != "":
		return false
	var c: Commander = commander(commander_id)
	var a: Army = army(army_id)
	var old: Army = army(c.army_id) if c.army_id >= 0 else null
	if old != null:
		old.commander = null
	if a.commander != null:
		a.commander.army_id = -1
	a.commander = c
	c.army_id = a.id
	commanders_changed.emit()
	return true


## Sends a commander back to the reserve.
func unassign_commander(commander_id: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("unassign_commander", [commander_id])
	var c: Commander = commander(commander_id)
	if c == null or c.army_id < 0:
		return false
	var a: Army = army(c.army_id)
	if a != null:
		if a.engagement_id >= 0:
			return false
		a.commander = null
	c.army_id = -1
	commanders_changed.emit()
	return true


## The level-3 trait pick.
func pick_commander_trait(commander_id: int, trait_id: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("pick_commander_trait", [commander_id, trait_id])
	var c: Commander = commander(commander_id)
	if c == null or not c.pick_trait(trait_id):
		return false
	if c.owner == PLAYER_TOWN:
		log_event("%s learned %s" % [c.name, Commander.trait_name(trait_id)])
	commanders_changed.emit()
	return true


func _heal_commanders(dt: float) -> void:
	for c: Commander in commanders:
		if c.heal(dt):
			if c.owner == PLAYER_TOWN:
				log_event("%s has recovered from wounds" % c.name)
			commanders_changed.emit()


## Display name of where a fight happened: the site, else the nearest named
## road node ("near Westmarch Fort"), else "the road".
func battle_place(e: Engagement) -> String:
	var s: Town = site(e.site_id)
	if s != null:
		return s.display_name
	var best: float = INF
	var near: String = ""
	for id: String in roads.nodes:
		var n: Dictionary = roads.nodes[id]
		if String(n.get("name", "")) == "":
			continue
		var d: float = roads.position_of(id).distance_to(e.center)
		if d < best:
			best = d
			near = String(n["name"])
	return ("the road near %s" % near) if near != "" else "the road"


## After a fight (or a retreat out of one): veterancy, commander XP, wounds
## and deaths. Lines for the report go to `e.commander_notes`.
func _after_battle_v3(e: Engagement, a: Army) -> void:
	var side: int = e.side_of(a)
	var won: bool = e.sim.finished and e.winner_side() == side
	var killed: int = roundi(float(e.sim.army_kills.get(a.id, 0.0)))
	var c: Commander = a.commander if e.commanders_in.has(a.id) else null
	a.veterancy = Commander.vet_after_battle(a.veterancy, won, killed, c.effect("xp_mult") if c != null else 1.0)
	if c == null or not c.is_alive():
		_chron_battle(e, a, null, won, killed, "", battle_place(e))
		return
	var place: String = battle_place(e)
	c.battles += 1
	c.kills += killed
	if won:
		c.victories += 1
	var fate: String = String(e.sim.commander_fates.get(BattleSim.army_key(side, a.id), ""))
	var cfg: Dictionary = Commander.cfg()
	if fate == "" and a.size() <= 0:
		fate = "killed" if rng.randf() < float(cfg.get("wipe_kill_chance", 0.75)) else "wounded"
	elif fate == "" and not won and rng.randf() < float(cfg.get("lose_wound_chance", 0.25)):
		fate = "wounded"
	var notes: Array[String] = []
	if fate == "killed":
		c.kill(place)
		a.commander = null
		c.army_id = -1
		notes.append(c.fate)
	else:
		var gained: int = c.add_xp(c.battle_xp(won, killed))
		if fate == "wounded":
			c.wound()
			notes.append("%s was wounded at %s; %s fights without a commander for %s" % [c.hero_name(), place,
				a.name if a.name != "" else "the army", format_clock(c.wounded_left)])
		if gained > 0:
			notes.append("%s rose to level %d" % [c.hero_name(), c.level])
		if c.trait_pick_pending and c.owner != PLAYER_TOWN:
			var t: String = c.auto_pick(rng)
			if t != "":
				notes.append("%s learned %s" % [c.name, Commander.trait_name(t)])
		elif c.trait_pick_pending:
			notes.append("%s can learn a new trait (Military > Commanders)" % c.name)
	if fate != "":
		e.commander_fate[a.id] = fate
	_chron_battle(e, a, c, won, killed, fate, place)
	for n: String in notes:
		e.commander_notes.append(n)
		if a.owner == PLAYER_TOWN:
			log_event(n)
	commanders_changed.emit()


func _on_combat_rout(engagement_id: int, army_id: int, unit_type: String, world_pos: Vector3) -> void:
	combat_rout.emit(engagement_id, army_id, unit_type, world_pos)
	var a: Army = army(army_id)
	if a != null and a.owner == PLAYER_TOWN:
		log_event("Your %s break and run!" % BattleReport.plural(unit_type))


func _on_commander_down(engagement_id: int, army_id: int, killed: bool, world_pos: Vector3) -> void:
	commander_down.emit(engagement_id, army_id, killed, world_pos)
	var a: Army = army(army_id)
	if a == null or a.commander == null:
		return
	var e: Engagement = engagement(engagement_id)
	var mine: bool = a.owner == PLAYER_TOWN
	if mine or (e != null and engagement_visible(e, PLAYER_TOWN)):
		log_event("%s%s is %s!" % ["" if mine else "Enemy commander ", a.commander.hero_name(), "struck down" if killed else "wounded"])


## Combat v3 pre-attack preview: terrain at the target and along the route.
func _preview_terrain(out: Dictionary, target: String) -> void:
	var t: String = Terrain.of_node(target, roads)
	out["terrain"] = t
	out["terrain_name"] = Terrain.display_name(t)
	var along: Array[Dictionary] = Terrain.along(out.get("path", []), roads)
	out["route_terrain"] = along
	var parts: PackedStringArray = []
	for seg: Dictionary in along:
		var nm: String = Terrain.display_name(String(seg["terrain"]))
		if not parts.has(nm):
			parts.append(nm)
	var txt: String = "%s at the target" % Terrain.display_name(t)
	if t != Terrain.OPEN:
		txt += " (%s)" % Terrain.short(t)
	if not parts.is_empty():
		txt += " · on the way: " + ", ".join(parts)
	out["terrain_text"] = txt


# --- Match arc (issue #164): crowns, world events, AI rivalry --------------
# Tuning lives in data/victory.json and data/events.json. The arc runs only
# when `arc_enabled` (the match scene and the playtest harness turn it on),
# so the older balance tests keep their exact behaviour.

signal crowns_changed(owner: String, from: int, to: int)
signal crown_milestone(owner: String, milestone_name: String)
signal crown_danger(owner: String, crowns: int)
signal world_event_started(event: Dictionary)
signal world_event_ended(event: Dictionary)
## Issue #187: a quiet-spell happening for the player ({"t", "kind", "text"}).
signal quiet_event(event: Dictionary)
signal rivalry_message(text: String)
## Fires when the match arc picks a winner (also before match_ended).
signal match_finished(winner: String, reason: String)

var arc_enabled: bool = false
## Time limit in minutes chosen in New Game (0 = unlimited). Kept across matches.
var time_limit_min: int = int(Crowns.cfg().get("default_time_limit_min", 45))
var crowns := Crowns.new()
var world_events := WorldEvents.new()
## Issue #187: quiet-spell happenings for the player (QuietSpell).
var quiet := QuietSpell.new()
var rivalry := Rivalry.new()
var match_winner: String = ""
var match_reason: String = ""
## True after "Continue watching": the world runs on with no new verdict.
var arc_watching: bool = false
## {"gold_earned", "events": {kind: n}, "coalitions", "oaths", "mercenaries", "bandit_raids"}
var arc_stats: Dictionary = {}
var _arc_check_at: float = 0.0
var _arc_gold_prev: int = 0
var _arc_danger_warned: Dictionary = {}


func _arc_reset() -> void:
	crowns = Crowns.new()
	world_events = WorldEvents.new()
	world_events.reset(match_seed)
	quiet = QuietSpell.new()
	quiet.reset(match_seed)
	rivalry = Rivalry.new()
	match_winner = ""
	match_reason = ""
	arc_watching = false
	arc_stats = {"gold_earned": 0, "coalitions": 0, "oaths": 0, "mercenaries": 0, "bandit_raids": 0,
		"crown_changes": 0}
	_arc_check_at = 0.0
	_arc_gold_prev = gold_of(PLAYER_TOWN)
	_arc_danger_warned.clear()
	_diplo_reset()
	_late_reset()
	_life_reset()
	_siege_reset()
	_chron_reset()
	crowns.rescore(lords(), _arc_sites())
	crowns.sample(0.0, true)
	if not trade_completed.is_connected(_arc_on_trade):
		trade_completed.connect(_arc_on_trade)


## Lords in the match, including dormant Classic rivals.
func lords() -> Array[String]:
	var out: Array[String] = []
	for o: String in all_owners():
		if not is_npc_faction(o):
			out.append(o)
	return out


func _arc_sites() -> Array[Town]:
	var out: Array[Town] = []
	for id: String in town_order:
		out.append(towns[id])
	for id: String in forts:
		out.append(forts[id])
	return out


func crowns_of(owner: String) -> int:
	return int(crowns.current.get(owner, 0))


func crown_target_for(owner: String) -> int:
	if owner == PLAYER_TOWN and campaign.active():
		for goal: Dictionary in campaign.definition().get("goals", []):
			if goal["type"] == "crowns":
				return int(goal["target"])
	return Crowns.target()


func crown_leader() -> String:
	return crowns.leader(lords())


## Seconds left on the match clock, or -1 when unlimited.
func time_left() -> float:
	if campaign.active():
		return campaign.time_left(clock)
	return -1.0 if time_limit_min <= 0 else maxf(float(time_limit_min) * 60.0 - clock, 0.0)


func _arc_step(dt: float) -> void:
	if not arc_enabled or match_over:
		return
	var g: int = gold_of(PLAYER_TOWN)
	if g > _arc_gold_prev:
		arc_stats["gold_earned"] = int(arc_stats["gold_earned"]) + g - _arc_gold_prev
	_arc_gold_prev = g
	var random_events: bool = campaign.allows("crowns")
	_arc_events_step(dt, random_events)
	if random_events:
		_quiet_step()
	if campaign.allows("diplomacy"):
		rivalry.decay(dt)
		_diplo_step(dt)
	if campaign.allows("crowns"):
		_late_step(dt)
	if campaign.allows("crowns"):
		if clock >= _arc_check_at or (campaign.active() and time_left() == 0.0):
			_arc_check_at = clock + float(Crowns.cfg().get("check_every_s", 1))
			_arc_check_crowns()
		crowns.sample(clock)


func _arc_units_by_owner() -> Dictionary:
	var out: Dictionary = {}
	for s: Town in _arc_sites():
		out[s.owner] = int(out.get(s.owner, 0)) + Town.count_units(s.units)
	for a: Army in armies:
		out[a.owner] = int(out.get(a.owner, 0)) + a.size()
	return out


func _arc_check_crowns() -> void:
	var order: Array[String] = lords()
	var sites: Array[Town] = _arc_sites()
	for o: String in order:
		crowns.penalties[o] = treaties.oath_penalty(o, clock) - ops.honour(o, clock) - town_life.crowns_of(o) \
			- accords_crowns(o)
	_late_crowns()
	for m: Dictionary in crowns.claim_milestones(order, sites, _arc_units_by_owner()):
		log_event("%s claims the %s milestone (+crown)" % [owner_name(String(m["owner"])), String(m["name"])])
		crown_milestone.emit(String(m["owner"]), String(m["name"]))
	var changes: Array[Dictionary] = crowns.rescore(order, sites)
	var crowns_changes_empty: bool = changes.is_empty()
	for c: Dictionary in changes:
		arc_stats["crown_changes"] = int(arc_stats["crown_changes"]) + 1
		var o: String = String(c["owner"])
		var up: bool = int(c["to"]) > int(c["from"])
		log_event("%s %s a crown (%d of %d)" % ["You" if o == PLAYER_TOWN else owner_name(o),
			("gain" if o == PLAYER_TOWN else "gains") if up else ("lose" if o == PLAYER_TOWN else "loses"), int(c["to"]), crown_target_for(o)])
		crowns_changed.emit(String(c["owner"]), int(c["from"]), int(c["to"]))
	var lead: String = crowns.leader(order)
	var lead_n: int = crowns_of(lead)
	# "Crown in danger": warn once per approach when a rival nears the target.
	for o: String in order:
		var n: int = crowns_of(o)
		if o != PLAYER_TOWN and n >= Crowns.danger_at() and not _arc_danger_warned.has(o):
			_arc_danger_warned[o] = true
			log_event("CROWN IN DANGER: %s holds %d of %d crowns!" % [owner_name(o), n, Crowns.target()])
			crown_danger.emit(o, n)
		elif n < Crowns.danger_at() - 1:
			_arc_danger_warned.erase(o)
	_arc_rivalry_step(lead, lead_n)
	if not crowns_changes_empty:
		_diplo_crowns(lead)
	if arc_watching or campaign.active():
		return
	var winner: String = crowns.target_winner(order)
	if winner != "":
		_arc_finish(winner, "crowns")
		return
	var standing: Array[String] = []
	for o: String in order:
		# Issue #219: a vassal stands under its liege, not on its own.
		if towns_held(o) > 0 and not accords.is_vassal(o):
			standing.append(o)
	if standing.size() == 1:
		_arc_finish(standing[0], "last_lord")
		return
	if towns_held(PLAYER_TOWN) == 0:
		_arc_finish(lead, "defeat")
		return
	if time_limit_min > 0 and clock >= float(time_limit_min) * 60.0:
		_arc_finish(lead, "time")


## Ends the match with `winner` (the player wins only when it is them).
func _arc_finish(winner: String, reason: String) -> void:
	if match_over:
		return
	match_winner = winner
	match_reason = reason
	crowns.sample(clock, true)
	match_over = true
	var why: Dictionary = {"crowns": "with %d crowns" % crowns_of(winner), "last_lord": "as the last lord standing",
		"time": "with the most crowns when time ran out", "defeat": "after your last town fell"}
	log_event("%s %s %s." % ["Victory!" if winner == PLAYER_TOWN else "Defeat.",
		"You win" if winner == PLAYER_TOWN else "%s wins" % owner_name(winner), String(why.get(reason, ""))])
	match_finished.emit(winner, reason)
	match_ended.emit(winner == PLAYER_TOWN)


## "Continue watching" after the end screen: the world runs on, no new verdict.
func continue_watching() -> void:
	arc_watching = true
	match_over = false
	paused = false


## Records the verdict of the classic win rule (hold 3 of 4 towns).
func _arc_classic_end(won: bool) -> void:
	if match_winner == "":
		match_winner = PLAYER_TOWN if won else crown_leader()
		match_reason = "towns" if won else "defeat"
		crowns.sample(clock, true)
		match_finished.emit(match_winner, match_reason)


# --- Hooks from the battle / raid / trade code -----------------------------

func _arc_battle(winner: String, loser: String, place: String = "") -> void:
	crowns.note_battle(winner)
	late_game.note_battle(winner, loser)
	town_life.note_defeat(loser, clock)
	if _chron_real(winner) and _chron_real(loser) and not chronicle.firsts.has("first_blood"):
		chron("first_blood", winner, loser, {"place": place if place != "" else "the field"})
	_arc_hurt(loser, winner, "battle", place)
	_diplo_battle(winner, loser, place)


func _arc_captured(site_id: String, old_owner: String, new_owner: String) -> void:
	var s: Town = site(site_id)
	_arc_hurt(old_owner, new_owner, "capture", s.display_name if s != null else site_id)
	_accords_captured(site_id, old_owner, new_owner)
	if arc_enabled:
		_late_captured(site_id, old_owner, new_owner)
	_life_captured(site_id, old_owner, new_owner)


func _arc_raided(victim: String, raider: String, place: String) -> void:
	if victim != raider and not diplomacy.allied(victim, raider):
		crowns.note_raid(raider)
	if is_npc_faction(raider) and raider != "neutral":
		arc_stats["bandit_raids"] = int(arc_stats.get("bandit_raids", 0)) + 1
	_arc_hurt(victim, raider, "raid", place)


func _arc_hurt(victim: String, culprit: String, kind: String, place: String) -> void:
	if not arc_enabled or not campaign.allows("diplomacy"):
		return
	if rivalry.hurt(victim, culprit, kind, place) == "swear" and victim != PLAYER_TOWN:
		arc_stats["oaths"] = int(arc_stats.get("oaths", 0)) + 1
		var where: String = place if place != "" else "their lands"
		_arc_say("%s swears vengeance on %s for %s" % [owner_name(victim), _them(culprit), where])


func _arc_on_trade(_offer_id: int, seller_town_id: String, taker_town_id: String, _sb: int, _tb: int) -> void:
	var a: Town = town(seller_town_id)
	var b: Town = town(taker_town_id)
	if a != null and b != null and campaign.allows("diplomacy"):
		rivalry.traded(a.owner, b.owner)


func _them(owner: String) -> String:
	return "you" if owner == PLAYER_TOWN else owner_name(owner)


func _arc_say(text: String) -> void:
	log_event(text)
	rivalry_message.emit(text)


## AI attack score multiplier for `target_owner` (declared target, coalition).
func ai_target_bias(owner: String, target_owner: String) -> float:
	return rivalry.target_bias(owner, target_owner) * treaties.joint_bias(owner, target_owner) \
		* _late_target_bias(owner, target_owner) * _accords_target_bias(owner, target_owner) if arc_enabled else 1.0


func _arc_ai_owners() -> Array[String]:
	var out: Array[String] = []
	for id: String in ai:
		var o: String = (ai[id] as AiController).owner
		if o != PLAYER_TOWN and not out.has(o) and towns_held(o) > 0:
			out.append(o)
	return out


func _arc_rivalry_step(lead: String, lead_n: int) -> void:
	var ais: Array[String] = _arc_ai_owners()
	match rivalry.update_coalition(clock, lead, lead_n, Crowns.danger_at(), ais):
		"formed":
			arc_stats["coalitions"] = int(arc_stats.get("coalitions", 0)) + 1
			var names: PackedStringArray = []
			for m: String in (rivalry.coalition["members"] as Array):
				names.append(owner_name(m))
			_arc_say("%s form a coalition against %s, the crown leader" % [" and ".join(names), _them(lead)])
		"ended":
			_arc_say("The coalition breaks up")
	for d: Dictionary in rivalry.declare(clock, ais, lords()):
		if towns_held(String(d["target"])) > 0:
			_arc_say("%s declares %s the target of their wrath" % [owner_name(String(d["owner"])), _them(String(d["target"]))])
			if String(d["target"]) == PLAYER_TOWN:
				_lord_say(String(d["owner"]), "threat")


# --- Quiet spells (issue #187) ---------------------------------------------

const QUIET_KEY_BUILDS: Array[String] = ["town_hall", "military", "wall", "siege_workshop", "market"]


## Game listens to its own signals to notice when something meaningful
## happens to the player (it resets the quiet-spell timer).
func _connect_quiet() -> void:
	engagement_started.connect(func(e: Engagement) -> void:
		if _engagement_has_player(e):
			quiet.note(clock))
	raid_incoming.connect(_quiet_incoming)
	capture_incoming.connect(_quiet_incoming)
	crowns_changed.connect(func(o: String, _a: int, _b: int) -> void:
		if o == PLAYER_TOWN:
			quiet.note(clock))
	site_captured.connect(func(_site: String, _o: String) -> void: quiet.note(clock))
	world_event_started.connect(func(e: Dictionary) -> void:
		var t: Town = town(String(e.get("town", "")))
		if t == null or t.owner == PLAYER_TOWN or String(e["kind"]) in ["harvest", "winter", "mercenaries"]:
			quiet.note(clock))
	proposal_received.connect(func(_p: Dictionary) -> void: quiet.note(clock))
	build_finished.connect(_quiet_build_finished)
	training_finished.connect(_quiet_training_finished)


func _engagement_has_player(e: Engagement) -> bool:
	for side: Array in e.sides:
		for a: Army in side:
			if a.owner == PLAYER_TOWN:
				return true
	var site: Town = town(e.site_id)
	return site != null and site.owner == PLAYER_TOWN


func _quiet_incoming(target_town_id: String, army_id: int) -> void:
	var t: Town = town(target_town_id)
	var a: Army = army(army_id)
	if (t != null and t.owner == PLAYER_TOWN) or (a != null and a.owner == PLAYER_TOWN):
		quiet.note(clock)


func _quiet_build_finished(town_id: String, target: String, _level: int) -> void:
	var t: Town = town(town_id)
	if t == null or t.owner != PLAYER_TOWN:
		return
	var building: String = t.building_of(target) if Town.is_plot_target(target) else target
	if building in QUIET_KEY_BUILDS:
		quiet.note(clock)
	_quiet_reward(t, quiet.progress("build", 1))


func _quiet_training_finished(town_id: String, _unit: String, count: int) -> void:
	var t: Town = town(town_id)
	if t != null and t.owner == PLAYER_TOWN:
		_quiet_reward(t, quiet.progress("train", count))


func _quiet_reward(t: Town, gold: int) -> void:
	if gold <= 0:
		return
	Treasury.add(t, gold)
	var e: Dictionary = quiet.fire("goal_met", clock, "Advisor goal met: +%d gold" % gold)
	quiet.last_kind = "goal"
	log_event(String(e["text"]))
	quiet_event.emit(e)
	resources_changed.emit(t.id)


## Fires a quiet-spell happening when the player has been idle long enough.
func _quiet_step() -> void:
	if towns_held(PLAYER_TOWN) == 0 or _player_run_by_plain_ai():
		return
	if quiet.expire_goal(clock):
		log_event("Advisor goal missed: time ran out")
	if not quiet.due(clock):
		return
	var kind: String = quiet.pick(_quiet_can)
	var text: String = _quiet_fire(kind) if kind != "" else ""
	if text == "":
		quiet.next_allowed = clock + QuietSpell.num("retry_s", 30.0)
		return
	var e: Dictionary = quiet.fire(kind, clock, text)
	log_event(text)
	quiet_event.emit(e)


## True when an AiController that is not a human stand-in runs the player's
## town (the AI-vs-AI playtest): quiet spells are for a human player.
func _player_run_by_plain_ai() -> bool:
	for id: String in ai:
		var c: AiController = ai[id]
		if c.owner == PLAYER_TOWN and not c.human_stand_in:
			return true
	return false


func _quiet_can(kind: String) -> bool:
	match kind:
		"goal":
			return quiet.goal.is_empty()
		"envoy":
			return arc_enabled and not _quiet_envoy_lords().is_empty()
	return true


func _quiet_envoy_lords() -> Array[String]:
	var out: Array[String] = []
	for o: String in lords():
		if o != PLAYER_TOWN and towns_held(o) > 0:
			out.append(o)
	return out


## Applies one happening. Returns its log text, or "" when it could not fire.
func _quiet_fire(kind: String) -> String:
	var t: Town = player_town()
	if t == null:
		return ""
	match kind:
		"goal":
			var g: Dictionary = QuietSpell.sub("goal")
			if t.level("military") > 0:
				var span: Array = g.get("train_units", [3, 5])
				var need: int = quiet.rng.randi_range(int(span[0]), int(span[1]))
				var goal: Dictionary = quiet.open_goal("train", need, clock)
				return "Advisor goal: train %d soldiers within %d s for %d gold" % [need, int(g.get("time_s", 180)), int(goal["reward"])]
			var bgoal: Dictionary = quiet.open_goal("build", 1, clock)
			return "Advisor goal: finish a build or upgrade within %d s for %d gold" % [int(g.get("time_s", 180)), int(bgoal["reward"])]
		"caravan":
			var best: String = ""
			var best_fill: float = INF
			for r: String in ["wood", "stone", "iron"]:
				var fill: float = float(t.stock.get(r, 0.0)) / maxf(Economy.cap(t, r), 1.0)
				if fill < best_fill:
					best_fill = fill
					best = r
			var amount: int = int(QuietSpell.sub("caravan").get("amount", 50))
			_event_add(t, best, float(amount))
			resources_changed.emit(t.id)
			return "A merchant caravan stops at %s and leaves %d %s" % [t.display_name, amount, best]
		"envoy":
			var lords_alive: Array[String] = _quiet_envoy_lords()
			var lord: String = lords_alive[quiet.rng.randi() % lords_alive.size()]
			_lord_say(lord, "envoy", {}, true)
			# The envoy carries an offer when the lord wants one with the player.
			treaties.next_player_proposal = minf(treaties.next_player_proposal, clock)
			_ai_propose(lord, PLAYER_TOWN)
			return "%s sends an envoy to %s" % [owner_name(lord), t.display_name]
	return ""


# --- World events ------------------------------------------------------------

func _arc_events_step(dt: float, random_events: bool = true) -> void:
	for e: Dictionary in world_events.expire(clock):
		log_event("%s ends" % String(e["name"]))
		world_event_ended.emit(e)
	if random_events and world_events.due(clock):
		world_events.schedule_next(clock)
		var kind: String = world_events.pick_kind()
		if kind != "":
			start_world_event(kind)
	for e: Dictionary in world_events.active:
		_apply_world_event(e, dt)


## Starts a world event now (also used by tests). Returns the active entry or {}.
func start_world_event(kind: String, town_id: String = "", overrides: Dictionary = {}) -> Dictionary:
	var d: Dictionary = WorldEvents.def(kind).duplicate()
	d.merge(overrides, true)
	if d.is_empty():
		return {}
	if town_id == "":
		town_id = _event_town(kind)
	var e: Dictionary = world_events.start(kind, clock, town_id)
	var place: String = town(town_id).display_name if town(town_id) != null else ""
	var text: String = String(d.get("text", e["name"]))
	match kind:
		"plague", "iron_vein":
			text = text % place
		"mercenaries":
			e["cost"] = int(d.get("cost_gold", 400))
			text = text % int(e["cost"])
	e["text"] = text
	log_event("EVENT: %s" % text)
	world_event_started.emit(e)
	return e


## Town an event hits (plague, iron vein): a random held town.
func _event_town(_kind: String) -> String:
	var ids: Array[String] = []
	for id: String in town_order:
		ids.append(id)
	if ids.is_empty():
		return ""
	return ids[world_events.rng.randi() % ids.size()]


## `far` (issue #195 invasions): land at the farthest waypoint instead.
## Peasant revolts use owner "rebels"; foreign hosts use "invaders".
func _spawn_raiding_host(town_id: String, d: Dictionary, p_owner: String = "rebels", far: bool = false, display_name: String = "") -> Army:
	if not towns.has(town_id):
		return null
	var at: Vector3 = roads.position_of(town_id)
	var spawn: String = ""
	var best: float = INF
	for id: String in roads.ids_of_kind("waypoint"):
		var dist: float = roads.position_of(id).distance_to(at) * (-1.0 if far else 1.0)
		if dist < best and not roads.shortest_path(id, town_id).is_empty():
			best = dist
			spawn = id
	if spawn == "":
		return null
	var grow: float = 1.0 + float(d.get("per_minute_growth", 0.0)) * clock / 60.0
	# Issue #167: difficulty event harshness scales a wave aimed at the player.
	if towns[town_id].owner == PLAYER_TOWN:
		grow *= Difficulty.mult("event_harshness", difficulty)
	var units: Dictionary = {}
	for u: String in (d.get("units", {}) as Dictionary):
		units[u] = maxi(1, roundi(float(d["units"][u]) * grow))
	var a := Army.create(_next_army_id, p_owner, spawn, town_id, Army.Mode.RAID, units, roads)
	_next_army_id += 1
	if display_name != "":
		a.name = display_name
	elif is_npc_faction(p_owner):
		a.name = "Hostile host"
	else:
		a.name = "%s's raid" % owner_name(p_owner)
	a.disband_on_return = true
	a.order = Army.Order.RAID
	a.order_target = town_id
	a.state = Army.State.MARCHING
	a.stance = "aggressive" if Combat.stance("aggressive").size() > 0 else a.stance
	armies.append(a)
	warnings[a.id] = {"town": town_id, "skew": 1.0}
	march_ordered.emit(a, true)
	army_sent.emit(a)
	attack_warned.emit(a, town_id)
	return a


func _apply_world_event(e: Dictionary, dt: float) -> void:
	var d: Dictionary = WorldEvents.def(String(e["kind"]))
	match String(e["kind"]):
		"harvest":
			for id: String in town_order:
				_event_add(towns[id], "grain", float(d.get("grain_per_min", 0)) * dt / 60.0)
		"iron_vein":
			var t: Town = town(String(e["town"]))
			if t != null:
				_event_add(t, "iron", float(d.get("iron_per_min", 0)) * dt / 60.0)
		"plague":
			var t: Town = town(String(e["town"]))
			e["acc"] = float(e["acc"]) + dt
			var every: float = float(d.get("kill_every_s", 45))
			if t != null and t.owner == PLAYER_TOWN:
				every /= maxf(Difficulty.mult("event_harshness", difficulty), 0.1)
			if t != null and float(e["acc"]) >= every:
				e["acc"] = 0.0
				# Issue #195: the Great Cathedral spares its lord's towns.
				if t.population > int(d.get("min_population", 3)) and not has_wonder(t.owner, "cathedral"):
					t.population -= 1
					if t.owner == PLAYER_TOWN:
						log_event("%s: plague takes a citizen (population %d)" % [t.display_name, t.population])
		"winter":
			var mult: float = world_events.march_mult()
			for a: Army in armies:
				if a.state == Army.State.MARCHING and a.engagement_id < 0 and not a.off_road and a.reform_left <= 0.0:
					var rewind: float = a.speed * a.speed_mult * a.stance_march_mult() * dt * (1.0 - mult)
					if not roads.march_speeds.is_empty():
						var reversed: Array[String] = a.path.duplicate()
						reversed.reverse()
						rewind = roads.march_distance(reversed, a.path_length - a.travelled, rewind)
					a.travelled = maxf(a.travelled - rewind, 0.0)
			var per: float = float(d.get("grain_per_unit_per_min", 0.0)) * dt / 60.0
			for id: String in town_order:
				var t: Town = towns[id]
				var n: int = Town.count_units(t.units) + Town.count_units(t.away)
				var harsh: float = Difficulty.mult("event_harshness", difficulty) if t.owner == PLAYER_TOWN else 1.0
				t.stock["grain"] = maxf(float(t.stock.get("grain", 0.0)) - per * n * harsh, 0.0)
		"mercenaries":
			if ai_enabled and clock - float(e["started"]) >= float(d.get("ai_take_after_s", 40)):
				_ai_hire_mercenaries(e, d)


static func _event_add(t: Town, res: String, amount: float) -> void:
	t.stock[res] = minf(float(t.stock.get(res, 0.0)) + amount, Economy.cap(t, res))


## Open mercenary offer, or {}.
func mercenary_offer() -> Dictionary:
	return world_events.of_kind("mercenaries")


func mercenary_block_reason(town_id: String) -> String:
	var e: Dictionary = mercenary_offer()
	var t: Town = town(town_id)
	if e.is_empty():
		return "No mercenaries for hire"
	if t == null or t.is_fort:
		return "No town"
	if not Treasury.can_pay(t, int(e.get("cost", 0))):
		return "Needs %d gold" % int(e.get("cost", 0))
	if armies_of_town(town_id).size() >= army_cap(town_id):
		return "Army cap reached"
	return ""


## Hires the mercenary company into `town_id`: a ready army with a commander.
func hire_mercenaries(town_id: String) -> Army:
	var _cmd_guard: RefCounted = _record_command("hire_mercenaries", [town_id])
	if mercenary_block_reason(town_id) != "":
		return null
	var e: Dictionary = mercenary_offer()
	var t: Town = town(town_id)
	var units: Dictionary = (WorldEvents.def("mercenaries").get("units", {}) as Dictionary).duplicate()
	Treasury.pay(t, int(e.get("cost", 0)))
	Town.add_units(t.units, units)
	var a: Army = create_army(town_id, units)
	if a == null:
		Town.add_units(t.units, units, -1)
		Treasury.add(t, int(e.get("cost", 0)))
		return null
	a.name = "Mercenary Company"
	if a.commander == null:
		var c: Commander = _new_commander(t.owner, town_id)
		if c != null:
			assign_commander(c.id, a.id)
	world_events.active.erase(e)
	arc_stats["mercenaries"] = int(arc_stats.get("mercenaries", 0)) + 1
	if t.owner == PLAYER_TOWN:
		log_event("The Mercenary Company joins you at %s" % t.display_name)
	else:
		_arc_say("%s hires the mercenary company" % owner_name(t.owner))
	world_event_ended.emit(e)
	resources_changed.emit(town_id)
	return a


func _ai_hire_mercenaries(e: Dictionary, d: Dictionary) -> void:
	var cost: int = int(e.get("cost", 0))
	var best: String = ""
	var best_g: int = cost + int(d.get("ai_gold_reserve", 200))
	for id: String in ai:
		var c: AiController = ai[id]
		var t: Town = town(c.town_id)
		if c.owner == PLAYER_TOWN or t == null or t.owner != c.owner:
			continue
		if Treasury.gold(t) >= best_g and mercenary_block_reason(t.id) == "":
			best = t.id
			best_g = Treasury.gold(t)
	if best != "":
		hire_mercenaries(best)


# --- Issue #170: save / load ---

## Writes the match to a save slot ("slot1".."slot3", "auto1".."auto2").
## Returns "" or an error text.
func save_match(slot: String) -> String:
	if not slot.begins_with("auto"):
		log_event("Game saved (%s)" % slot.replace("slot", "slot "))
	return SaveGame.save_to(self, slot)


## Loads a save slot over the current match. Returns "" or an error text.
func load_match(slot: String) -> String:
	var err: String = SaveGame.load_from(self, slot)
	if err == "":
		loaded_from_save = true
		paused = false
	return err


## Called by SaveGame.restore after every object is back.
func _after_load() -> void:
	# Old saves may still hold fort sites, "fort" road nodes, or a bandit
	# warband. Honour the current flags: drop forts when they are disabled,
	# and ignore leftover bandit raids (late-game rebels / invasions stay).
	if not map_data.is_empty():
		map_data = MapGen.apply_fort_flag(map_data.duplicate(true))
	if not MapGen.forts_enabled():
		for id: String in roads.nodes:
			var n: Dictionary = roads.nodes[id]
			if String(n.get("kind", "")) == "fort":
				n["kind"] = "waypoint"
		forts.clear()
	if world_events != null:
		for ev: Dictionary in world_events.active.duplicate():
			if String(ev.get("kind", "")) == "bandits":
				world_events.active.erase(ev)
	for a: Army in armies.duplicate():
		if a.owner != "bandits":
			continue
		var n: String = String(a.name)
		if n.begins_with("Bandit") or n == "Hostile host" or n == "":
			armies.erase(a)
			warnings.erase(a.id)
			continue
		a.owner = "invaders" if n == "Foreign host" else "rebels"
	for e: Engagement in engagements:
		_wire_combat(e)
	update_production_bonuses()
	if ops == null or ops.stats.is_empty():
		ops = AllianceOps.new()
		ops.reset()
	# Issue #191 migration: older saves may hold loose player units.
	for id: String in town_order:
		assign_loose_units(towns[id])
	for id: String in _life_real_towns():
		_life_apply(towns[id])


# --- Issue #170: live battle panel and mid-battle commands ---

## Remembers COUNTER! / volley / shield-wall hits per engagement (merged
## when the same line repeats inside the merge window).
func _note_battle_hit(engagement_id: int, attacker_army: int, defender_army: int, unit_type: String,
		_damage: float, was_counter: bool, tag: String, _world_pos: Vector3) -> void:
	if not was_counter and tag == "":
		return
	var label: String = "COUNTER!" if was_counter else tag.to_upper().replace("_", " ")
	var text: String = "%s %s of %s hit %s" % [label, Defs.unit(unit_type).get("name", unit_type),
		_army_label(attacker_army), _army_label(defender_army)]
	var feed: Array = battle_feed.get(engagement_id, [])
	var window: float = float(Tactics.value("panel", "merge_window_s", 3.0))
	if not feed.is_empty() and String((feed[-1] as Dictionary)["text"]) == text \
			and clock - float((feed[-1] as Dictionary)["t"]) <= window:
		feed[-1]["n"] = int(feed[-1]["n"]) + 1
		feed[-1]["t"] = clock
	else:
		feed.append({"t": clock, "text": text, "n": 1})
		while feed.size() > int(Tactics.value("panel", "recent_events", 6)):
			feed.pop_front()
	battle_feed[engagement_id] = feed


func _army_label(army_id: int) -> String:
	if army_id == Engagement.GARRISON_KEY:
		return "the garrison"
	var a: Army = army(army_id)
	return a.name if a != null and a.name != "" else "an army"


## Copies every army's Focus target flag into its engagement's sim.
func _sync_focus(e: Engagement) -> void:
	for side: Array in e.sides:
		for a: Army in side:
			if a.focus_target:
				e.sim.focus_armies[a.id] = true
			elif e.sim.focus_armies.has(a.id):
				e.sim.focus_armies.erase(a.id)


## Reason the Focus target toggle is unavailable, or "".
func focus_block_reason(army_id: int) -> String:
	var a: Army = army(army_id)
	if a == null:
		return "No such army"
	for u: String in a.units:
		if int(a.units[u]) > 0 and not (Combat.role_of(u) in ["siege", "ram"]) \
				and float(Defs.unit(u).get("range", 0.0)) <= 2.5:
			return ""
	return "Needs melee units (this army has only ranged / siege)"


func set_focus_target(army_id: int, on: bool) -> bool:
	var _cmd_guard: RefCounted = _record_command("set_focus_target", [army_id, on])
	if on and focus_block_reason(army_id) != "":
		return false
	var a: Army = army(army_id)
	if a == null:
		return false
	a.focus_target = on
	var e: Engagement = engagement(a.engagement_id) if a.engagement_id >= 0 else null
	if e != null:
		_sync_focus(e)
	return true


## Your armies that could join engagement `engagement_id` as reserves: not
## in a fight, not retreating or walking, within Tactics reserves.max_distance
## (nearest first).
func reserve_candidates(engagement_id: int, p_owner: String = PLAYER_TOWN) -> Array[Army]:
	var e: Engagement = engagement(engagement_id)
	var out: Array[Army] = []
	if e == null:
		return out
	var reach: float = float(Tactics.value("reserves", "max_distance", 140.0))
	for a: Army in armies:
		if a.owner != p_owner or a.engagement_id >= 0 or a.size() <= 0 or e.has_army(a):
			continue
		if a.order == Army.Order.RETREAT or a.reinforce_target >= 0 or a.mode == Army.Mode.RETURN and a.state != Army.State.IDLE:
			continue
		if not _reserve_side_ok(e, a):
			continue
		var p: Vector3 = a.world_pos if a.off_road else a.position(roads)
		if Vector2(p.x - e.center.x, p.z - e.center.z).length() > reach:
			continue
		out.append(a)
	out.sort_custom(func(x: Army, y: Army) -> bool:
		return _dist_to(x, e.center) < _dist_to(y, e.center))
	return out


func _dist_to(a: Army, at: Vector3) -> float:
	var p: Vector3 = a.world_pos if a.off_road else a.position(roads)
	return Vector2(p.x - at.x, p.z - at.z).length()


## True when `a` has a side to join in `e` (friends fight there).
func _reserve_side_ok(e: Engagement, a: Army) -> bool:
	for side: Array in e.sides:
		for o: Army in side:
			if not e.left.has(o.id) and (o.owner == a.owner or diplomacy.allied(o.owner, a.owner)):
				return true
	return e.siege and _friendly_site(a.owner, e.site_id)


func commit_reserves_block_reason(engagement_id: int, p_owner: String = PLAYER_TOWN) -> String:
	var e: Engagement = engagement(engagement_id)
	if e == null or e.sim.finished:
		return "The battle is over"
	if reserve_candidates(engagement_id, p_owner).is_empty():
		return "No idle army of yours within %d of the battle" % int(Tactics.value("reserves", "max_distance", 140.0))
	return ""


## Commit reserves: orders your nearest idle army (or `army_id`) to the
## fight. A siege of an enemy site -> Attack it; a siege of your own site ->
## Defend Walls; a road battle -> Halt at the nearest road point (it joins as
## it enters the engagement ring). Returns the army sent, or null.
func commit_reserves(engagement_id: int, p_owner: String = PLAYER_TOWN, army_id: int = -1) -> Army:
	var _cmd_guard: RefCounted = _record_command("commit_reserves", [engagement_id, p_owner, army_id])
	var cands: Array[Army] = reserve_candidates(engagement_id, p_owner)
	if cands.is_empty():
		return null
	var a: Army = cands[0]
	if army_id >= 0:
		a = null
		for c: Army in cands:
			if c.id == army_id:
				a = c
		if a == null:
			return null
	var e: Engagement = engagement(engagement_id)
	var order: Army.Order = Army.Order.HALT
	var target: String = ""
	if e.siege and e.site_id != "":
		order = Army.Order.DEFEND_WALLS if _friendly_site(a.owner, e.site_id) else Army.Order.ATTACK
		target = e.site_id
	else:
		target = _nearest_node(e.center)
	if order_block_reason(a.id, order, target) != "" or not issue_order(a.id, order, target):
		return null
	if a.owner == PLAYER_TOWN:
		log_event("%s committed to the battle at %s" % [a.name if a.name != "" else "Reserves", battle_place(e)])
	return a


func _nearest_node(at: Vector3) -> String:
	var best: float = INF
	var out: String = ""
	for id: String in roads.nodes:
		var d: float = roads.position_of(id).distance_to(at)
		if d < best:
			best = d
			out = id
	return out


## Live battle panel rows for `engagement_id` (BattleIntel.panel_data).
func battle_panel_data(engagement_id: int, viewer: String = PLAYER_TOWN) -> Dictionary:
	var e: Engagement = engagement(engagement_id)
	if e == null:
		return {}
	return BattleIntel.panel_data(self, e, viewer)


# --- Issue #173: living diplomacy (treaties, AI judgement, betrayal, lord messages) ---
# Treaties / DiploJudge / LordVoice hold the rules; tuning in
# data/diplomacy_ai.json. AI proposals, betrayals, tribute and trade-deal
# flows run with the match arc (`arc_enabled`); treaty effects (no attacks
# between peace partners) apply whenever a treaty exists.

signal treaties_changed
## A proposal an AI lord sent the player (Treaties.add_proposal entry).
signal proposal_received(proposal: Dictionary)
## A lord line for the message feed (LordVoice.say entry).
signal lord_message(message: Dictionary)

var treaties := Treaties.new()
var voice := LordVoice.new()
## Issue #219: vassals, marriages, hostages, inheritance claims.
var accords := Accords.new()


func _diplo_reset() -> void:
	treaties = Treaties.new()
	treaties.reset(match_seed)
	voice = LordVoice.new()
	voice.reset(match_seed)
	crowns.penalties = {}
	accords = Accords.new()
	accords.reset(match_seed)
	_ops_reset()
	if not attack_warned.is_connected(_diplo_on_warned):
		attack_warned.connect(_diplo_on_warned)


## True when `a` and `b` may not attack each other (alliance or a peace treaty).
func at_peace(a: String, b: String) -> bool:
	return a != b and (diplomacy.allied(a, b) or treaties.at_peace(a, b) or _vassal_shield(a, b))


## Why `a` may not attack `b` because of a treaty, or "".
func peace_block_reason(a: String, b: String) -> String:
	if a != b and _vassal_shield(a, b):
		return _vassal_shield_reason(a, b)
	if a == b or not treaties.at_peace(a, b):
		return ""
	for t: Dictionary in treaties.between(a, b):
		if Treaties.PEACE.has(String(t["kind"])):
			return "%s with %s (break it in Diplomacy first)" % [Treaties.kind_name(String(t["kind"])), owner_name(b)]
	return ""


func _power_of(owner: String) -> float:
	var units: Dictionary = {}
	for id: String in town_order:
		var t: Town = towns[id]
		if t.owner == owner:
			Town.add_units(units, t.units)
	for id: String in forts:
		var f: Town = forts[id]
		if f.owner == owner:
			Town.add_units(units, f.units)
	for a: Army in armies:
		if a.owner == owner:
			Town.add_units(units, a.units)
	return maxf(AiController.power(units), 1.0)


func near_victory(owner: String) -> bool:
	return owner != "" and crown_leader() == owner \
		and crowns_of(owner) >= Crowns.target() - int(Treaties.num("near_victory_margin", 3))


func at_war(a: String, b: String) -> bool:
	return rivalry.grudge(a, b) + rivalry.grudge(b, a) >= Treaties.num("ceasefire_min_grudge", 1.0)


## Personality id of an owner for judging (the player's playtest AI judges as a Baron).
static func _personality_of(owner: String) -> String:
	return owner if owner in ["baron", "warlord", "merchant"] else "baron"


## Terms with "payer" resolved: "from" -> proposer, "to" -> receiver.
static func _resolve_terms(terms: Dictionary, from: String, to: String) -> Dictionary:
	var t: Dictionary = terms.duplicate(true)
	for k: String in ["payer", "payee", "cede_from", "lift_by", "hostage_from"]:
		if t.has(k):
			t[k] = from if String(t[k]) == "from" else (to if String(t[k]) == "to" else String(t[k]))
	if t.has("payer") and not t.has("payee"):
		t["payee"] = to if String(t["payer"]) == from else from
	return t


## Default terms for a proposal from `from` to `to` (tribute: `from` pays).
func default_terms(kind: String, from: String, to: String, target: String = "") -> Dictionary:
	match kind:
		"tribute":
			return {"payer": from, "payee": to, "gold_per_min": int(Treaties.num("tribute_gold_per_min", 3))}
		"trade_deal":
			return {"a_gives": _plenty_resource(from), "b_gives": _short_resource(from), "per_min": int(Treaties.num("trade_deal_per_min", 10))}
		"joint_attack":
			return {"target": target if target != "" else _joint_target(from, to)}
	return {}


func _plenty_resource(owner: String) -> String:
	var t: Town = _first_town_of(owner)
	var best: String = "wood"
	if t == null:
		return best
	# Grain feeds the army: deals never give it away.
	for r: String in ["wood", "stone", "iron"]:
		if float(t.stock.get(r, 0.0)) > float(t.stock.get(best, 0.0)):
			best = r
	return best


func _short_resource(owner: String) -> String:
	var t: Town = _first_town_of(owner)
	var best: String = "iron"
	if t == null:
		return best
	var plenty: String = _plenty_resource(owner)
	var lo: float = INF
	for r: String in ["wood", "stone", "iron", "grain"]:
		if r != plenty and float(t.stock.get(r, 0.0)) < lo:
			lo = float(t.stock.get(r, 0.0))
			best = r
	return best


## The lord `a` and `b` would best attack together: the crown leader, else
## `a`'s worst grudge.
func _joint_target(a: String, b: String) -> String:
	var lead: String = crown_leader()
	if lead != "" and lead != a and lead != b and towns_held(lead) > 0:
		return lead
	var best: String = ""
	var best_g: float = -1.0
	for o: String in lords():
		if o == a or o == b or towns_held(o) == 0:
			continue
		var g: float = rivalry.grudge(a, o) + rivalry.grudge(b, o)
		if g > best_g:
			best = o
			best_g = g
	return best


## "" when `from` may propose `kind` to `to` now.
func treaty_block_reason(from: String, to: String, kind: String, terms: Dictionary = {}) -> String:
	if not campaign.allows("diplomacy"):
		return "Diplomacy unlocks in a later mission"
	if match_over:
		return "The match is over"
	if from == to or to == "neutral" or _first_town_of(to) == null or _first_town_of(from) == null:
		return "No such lord"
	if not Treaties.KINDS.has(kind):
		return "Unknown treaty"
	if treaties.has(from, to, kind):
		return "Already have a %s" % Treaties.kind_name(kind).to_lower()
	if kind == "trade_pact" and trade_roads.embargoed(from, to):
		return "An embargo is in force"
	var cap: int = int(Treaties.num("max_peace_partners", 1))
	if Treaties.CAPPED.has(kind) and not diplomacy.allied(from, to) and not treaties.peace_partners(from).has(to):
		if treaties.peace_partners(from).size() >= cap:
			return "Peace treaties full (%d/%d)" % [treaties.peace_partners(from).size(), cap]
		if treaties.peace_partners(to).size() >= cap:
			return "%s has no room for more treaties" % owner_name(to)
	match kind:
		"alliance":
			var r: String = alliance_block_reason(from, to)
			if r != "":
				return r
			if diplomacy.allies_of(to).size() >= ally_slots(to):
				return "%s has no Embassy slot" % owner_name(to)
		"ceasefire":
			if not at_war(from, to):
				return "Not at war with %s" % owner_name(to)
		"peace", "marriage":
			var r3: String = _accords_block_reason(from, to, kind, terms)
			if r3 != "":
				return r3
		"tribute":
			var t: Dictionary = _resolve_terms(terms, from, to) if not terms.is_empty() else default_terms(kind, from, to)
			if int(t.get("gold_per_min", 0)) <= 0:
				return "Pick an amount"
			var payer: Town = _first_town_of(String(t.get("payer", from)))
			if payer == null or Treasury.gold(payer) < int(t.get("gold_per_min", 0)):
				return "Needs %d gold" % int(t.get("gold_per_min", 0))
		"trade_deal":
			var t: Dictionary = terms if not terms.is_empty() else default_terms(kind, from, to)
			if String(t.get("a_gives", "")) == String(t.get("b_gives", "")):
				return "Pick two different resources"
		"joint_attack":
			var t: Dictionary = terms if not terms.is_empty() else default_terms(kind, from, to)
			var target: String = String(t.get("target", ""))
			if target == "" or target == from or target == to or towns_held(target) == 0:
				return "Pick a target lord"
			if at_peace(from, target) or at_peace(to, target):
				return "At peace with %s" % owner_name(target)
	return ""


## Judgement context for `me` weighing a `kind` proposal from `from`.
func diplo_context(me: String, from: String, kind: String, terms: Dictionary) -> Dictionary:
	var ctx: Dictionary = {
		"personality": _personality_of(me),
		"ratio": _power_of(from) / _power_of(me),
		"relation": diplomacy.relation(me, from),
		"goodwill": rivalry.goodwill_of(me, from),
		"grudge": rivalry.grudge(me, from),
		"betrayed_me": treaties.betrayals_by(from, me),
		"betrayals": treaties.betrayals_by(from),
		"from_near_victory": near_victory(from),
		"crowns_lead": crowns_of(from) - crowns_of(me),
		"at_war": at_war(me, from),
		"reputation": town_life.rep(from),
	}
	match kind:
		"tribute":
			var g: float = float(terms.get("gold_per_min", 0))
			ctx["gold_in"] = g if String(terms.get("payee", "")) == me else -g
		"trade_deal":
			# `from` gives a_gives, I give b_gives (same amount).
			var v_in: float = market_value(String(terms.get("a_gives", "wood")), 10.0)
			var v_out: float = market_value(String(terms.get("b_gives", "wood")), 10.0)
			var t: Town = _first_town_of(me)
			if t != null:
				# Getting what I lack is worth more; giving what I lack hurts.
				if String(terms.get("a_gives", "")) == _short_resource(me):
					v_in *= 1.3
				if String(terms.get("b_gives", "")) == _short_resource(me):
					v_out *= 1.5
			ctx["trade_gain"] = (v_in - v_out) / maxf(v_out, 0.01)
		"joint_attack":
			var target: String = String(terms.get("target", ""))
			ctx["target_grudge"] = rivalry.grudge(me, target)
			ctx["target_is_leader"] = target == crown_leader()
			ctx["target_near_victory"] = near_victory(target)
			ctx["target_is_me"] = target == me
			ctx["target_is_from"] = target == from
	return ctx


## `to` judges a `kind` proposal from `from` (DiploJudge.evaluate).
func judge_proposal(from: String, to: String, kind: String, terms: Dictionary) -> Dictionary:
	if kind == "peace":
		return Accords.evaluate_peace(terms, peace_context(to, from, terms))
	if kind == "marriage":
		return Accords.evaluate_marriage(diplo_context(to, from, kind, terms))
	return DiploJudge.evaluate(kind, terms, diplo_context(to, from, kind, terms))


func _player_is_ai() -> bool:
	for id: String in ai:
		if (ai[id] as AiController).owner == PLAYER_TOWN:
			return true
	return false


## Proposes a treaty. To an AI (or the playtest player AI) it is judged now:
## {"accepted", "reason", "counter", "treaty"}; to a human player it becomes
## a pending proposal card: {"pending": proposal}.
func propose_treaty(from: String, to: String, kind: String, terms: Dictionary = {}) -> Dictionary:
	var _cmd_guard: RefCounted = _record_command("propose_treaty", [from, to, kind, terms])
	var t: Dictionary = _resolve_terms(terms, from, to) if not terms.is_empty() else default_terms(kind, from, to)
	var block: String = treaty_block_reason(from, to, kind, t)
	if block != "":
		return {"accepted": false, "reason": block, "counter": {}}
	treaties.bump("proposals")
	if to == PLAYER_TOWN and not _player_is_ai():
		var deal: String = Treaties.describe(kind, t, from, to, _them_name)
		var p: Dictionary = treaties.add_proposal(kind, from, to, t, clock, deal)
		_lord_say(from, "propose", {"deal": deal}, true)
		log_event("%s proposes %s" % [owner_name(from), deal])
		proposal_received.emit(p)
		treaties_changed.emit()
		return {"accepted": false, "pending": p, "reason": "Waiting for your answer", "counter": {}}
	var v: Dictionary = judge_proposal(from, to, kind, t)
	if not bool(v["accept"]) and from == PLAYER_TOWN:
		v["reason"] = _chron_reason(String(v["reason"]), to, from)
	var out: Dictionary = {"accepted": bool(v["accept"]), "reason": String(v["reason"]), "score": float(v["score"]),
		"counter": _resolve_counter(v["counter"], from, to)}
	if bool(v["accept"]):
		out["treaty"] = _begin_treaty(kind, from, to, t)
		if from == PLAYER_TOWN:
			_lord_say(to, "thanks", {}, true)
	elif from == PLAYER_TOWN:
		_lord_say(to, "refuse", {}, true)
	if from == PLAYER_TOWN:
		var c: Dictionary = out["counter"]
		log_event("%s %s your %s (%s)%s" % [owner_name(to), "accepts" if bool(v["accept"]) else "declines",
			Treaties.kind_name(kind).to_lower(), String(v["reason"]),
			"" if c.is_empty() else "; counter: %s" % Treaties.describe(String(c["kind"]), c["terms"], from, to, _them_name)])
	treaties_changed.emit()
	diplomacy_changed.emit()
	return out


func _them_name(o: String) -> String:
	return "you" if o == PLAYER_TOWN else owner_name(o)


func _resolve_counter(c: Dictionary, from: String, to: String) -> Dictionary:
	if c.is_empty():
		return {}
	return {"kind": String(c["kind"]), "terms": _resolve_terms(c["terms"], from, to)}


func _begin_treaty(kind: String, a: String, b: String, terms: Dictionary) -> Dictionary:
	var t: Dictionary = treaties.make(kind, a, b, terms, clock)
	if kind == "alliance":
		diplomacy.make_alliance(a, b)
	if kind == "peace" or kind == "marriage":
		_accords_begin(t)
	if Treaties.PEACE.has(kind):
		# Marching attacks on the new partner turn home.
		for ar: Army in armies:
			if (ar.owner == a or ar.owner == b) and (ar.mode == Army.Mode.RAID or ar.mode == Army.Mode.CAPTURE):
				var dest: Town = site(ar.order_target if ar.order_target != "" else ar.target)
				if dest != null and dest.owner == Treaties.partner(t, ar.owner) and ar.engagement_id < 0 \
						and order_block_reason(ar.id, Army.Order.RETURN) == "":
					issue_order(ar.id, Army.Order.RETURN)
	diplomacy.change(a, b, 5)
	log_event("%s and %s agree: %s" % [_them_name(a).capitalize(), _them_name(b),
		Treaties.describe(kind, terms, a, b, _them_name)])
	return t


## Answers a pending proposal: "accept", "decline" or "counter". Returns
## {"ok", "text"} (a counter is judged by the proposing lord at once).
func answer_proposal(proposal_id: int, answer: String) -> Dictionary:
	var _cmd_guard: RefCounted = _record_command("answer_proposal", [proposal_id, answer])
	var p: Dictionary = treaties.proposal(proposal_id)
	if p.is_empty():
		return {"ok": false, "text": "That offer has expired"}
	treaties.pending.erase(p)
	if String(p["kind"]) == "fealty":
		var rf: Dictionary = _answer_fealty_card(p, answer)
		log_event(String(rf["text"]))
		treaties_changed.emit()
		diplomacy_changed.emit()
		return rf
	if String(p["kind"]) in ["joint_op", "aid"]:
		var r: Dictionary = _answer_ops_card(p, answer)
		log_event(String(r["text"]))
		treaties_changed.emit()
		diplomacy_changed.emit()
		return r
	var from: String = String(p["from"])
	var kind: String = String(p["kind"])
	var out: Dictionary = {"ok": true, "text": ""}
	match answer:
		"accept":
			var block: String = treaty_block_reason(from, PLAYER_TOWN, kind, p["terms"])
			if block != "":
				out = {"ok": false, "text": block}
			else:
				_begin_treaty(kind, from, PLAYER_TOWN, p["terms"])
				treaties.bump("player_accepted")
				_lord_say(from, "thanks", {}, true)
				out["text"] = "Agreed: %s" % String(p["text"])
		"counter":
			var c: Dictionary = counter_terms(p)
			var v: Dictionary = judge_proposal(PLAYER_TOWN, from, String(c["kind"]), c["terms"])
			if bool(v["accept"]) and treaty_block_reason(PLAYER_TOWN, from, String(c["kind"]), c["terms"]) == "":
				_begin_treaty(String(c["kind"]), PLAYER_TOWN, from, c["terms"])
				_lord_say(from, "thanks", {}, true)
				out["text"] = "%s accepts your counter" % owner_name(from)
			else:
				_lord_say(from, "refuse", {}, true)
				out = {"ok": false, "text": "%s rejects your counter (%s)" % [owner_name(from), String(v["reason"])]}
		_:
			treaties.bump("player_declined")
			diplomacy.change(from, PLAYER_TOWN, -3)
			out["text"] = "Declined"
	log_event(String(out["text"]))
	treaties_changed.emit()
	diplomacy_changed.emit()
	return out


## The player's counter to a proposal: half the tribute they would pay,
## double the tribute they would get, a shorter-term pact instead of an
## alliance, or the same deal otherwise.
func counter_terms(p: Dictionary) -> Dictionary:
	var kind: String = String(p["kind"])
	var t: Dictionary = (p["terms"] as Dictionary).duplicate(true)
	match kind:
		"tribute":
			var g: int = int(t.get("gold_per_min", 1))
			t["gold_per_min"] = maxi(1, g / 2) if String(t.get("payer", "")) == PLAYER_TOWN else g * 2
			return {"kind": "tribute", "terms": t}
		"alliance":
			return {"kind": "pact", "terms": {}}
		"peace":
			return {"kind": "peace", "terms": counter_peace_terms(t)}
		"trade_deal":
			return {"kind": "trade_deal", "terms": {"a_gives": String(t.get("b_gives", "wood")),
				"b_gives": String(t.get("a_gives", "iron")), "per_min": maxi(1, int(t.get("per_min", 10)) / 2)}}
	return {"kind": kind, "terms": t}


## Breaks treaty `treaty_id` early on behalf of `by`: a betrayal (grudge,
## relations, "Oathbreaker" crown penalty, remembered by every AI).
func break_treaty(by: String, treaty_id: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("break_treaty", [by, treaty_id])
	var t: Dictionary = treaties.treaty(treaty_id)
	if t.is_empty() or not Treaties.involves(t, by):
		return false
	var victim: String = Treaties.partner(t, by)
	var kind: String = String(t["kind"])
	treaties.remove(t)
	if kind == "alliance":
		diplomacy.break_alliance(by, victim)
	_accords_broken(t, by, victim)
	treaties.record_betrayal(by, victim, kind, clock)
	chron("betrayal", by, victim, {"thing": Treaties.kind_name(kind).to_lower()})
	_chron_grieve(victim, by, "betrayal", {"thing": Treaties.kind_name(kind).to_lower()})
	_life_rep(by, "betrayal")
	if late_game.has_title(by, "chancellor"):
		late_game.strip("chancellor", clock)
		_late_say("title_lost", by, "%s broke their word and loses the Chancellor's seal" % _them_name(by).capitalize())
	rivalry.hurt_by(victim, by, Treaties.sub("betrayal", "grudge", 6.0))
	diplomacy.change(by, victim, int(Treaties.sub("betrayal", "relation_victim", -60)))
	for o: String in lords():
		if o != by and o != victim:
			diplomacy.change(by, o, int(Treaties.sub("betrayal", "relation_others", -25)))
	_arc_say("%s %s the %s with %s: OATHBREAKER (-%d crown)" % [_them_name(by).capitalize(),
		"break" if by == PLAYER_TOWN else "breaks", Treaties.kind_name(kind).to_lower(), _them_name(victim),
		int(Treaties.sub("betrayal", "oathbreaker_crowns", 1))])
	if victim != PLAYER_TOWN:
		_lord_say(victim, "betrayed", {}, true)
	treaties_changed.emit()
	diplomacy_changed.emit()
	return true


## Treaties `owner` is part of, for the diplomacy panel.
func treaties_with(owner: String, other: String) -> Array[Dictionary]:
	return treaties.between(owner, other)


func _lord_say(owner: String, kind: String, vars: Dictionary = {}, force: bool = false) -> void:
	if owner == PLAYER_TOWN or is_npc_faction(owner) or not arc_enabled or not campaign.allows("diplomacy"):
		return
	var v: Dictionary = vars.duplicate()
	v["player"] = "my lord" if not v.has("player") else v["player"]
	v["crowns"] = crowns_of(owner)
	if not v.has("place"):
		v["place"] = "the field"
	var m: Dictionary = voice.say(owner, kind, clock, v, force)
	if not m.is_empty():
		_chron_memory(m)
		lord_message.emit(m)


# --- per-step diplomacy ---

func _diplo_step(dt: float) -> void:
	for t: Dictionary in treaties.expire(clock):
		_on_treaty_expired(t)
	for p: Dictionary in treaties.expire_proposals(clock):
		if String(p["kind"]) in ["joint_op", "aid"]:
			_ops_expire_card(p)
			treaties_changed.emit()
			continue
		log_event("%s's offer expired" % owner_name(String(p["from"])))
		treaties.bump("player_declined")
		treaties_changed.emit()
	for t: Dictionary in treaties.active.duplicate():
		match String(t["kind"]):
			"tribute":
				_flow_tribute(t, dt)
			"peace":
				if int((t["terms"] as Dictionary).get("gold_per_min", 0)) > 0:
					_flow_tribute(t, dt)
			"trade_deal":
				_flow_trade(t, dt)
	_ops_step()
	_accords_step(dt)
	if ai_enabled:
		_diplo_ai_step()
		_ai_joint_step()


func _on_treaty_expired(t: Dictionary) -> void:
	if String(t["kind"]) == "alliance":
		diplomacy.break_alliance(String(t["a"]), String(t["b"]))
	if Treaties.involves(t, PLAYER_TOWN):
		log_event("%s with %s ended" % [Treaties.kind_name(String(t["kind"])), owner_name(Treaties.partner(t, PLAYER_TOWN))])
	treaties_changed.emit()
	diplomacy_changed.emit()


func _flow_tribute(t: Dictionary, dt: float) -> void:
	var terms: Dictionary = t["terms"]
	var payer: Town = _first_town_of(String(terms.get("payer", "")))
	var payee: Town = _first_town_of(String(terms.get("payee", "")))
	if payer == null or payee == null:
		treaties.remove(t)
		return
	t["acc"] = float(t["acc"]) + float(terms.get("gold_per_min", 0)) * dt / 60.0
	while float(t["acc"]) >= 1.0:
		t["acc"] = float(t["acc"]) - 1.0
		if not Treasury.pay(payer, 1):
			# Default: the tribute lapses with a grudge.
			treaties.remove(t)
			treaties.bump("defaults")
			rivalry.hurt_by(payee.owner, payer.owner, 2.0)
			diplomacy.change(payer.owner, payee.owner, -20)
			log_event("%s can't pay tribute to %s; the deal is off" % [_them_name(payer.owner).capitalize(), _them_name(payee.owner)])
			_lord_say(payee.owner, "threat", {}, true)
			treaties_changed.emit()
			return
		Treasury.add(payee, 1)
		treaties.bump("tribute_gold")


func _flow_trade(t: Dictionary, dt: float) -> void:
	var terms: Dictionary = t["terms"]
	var a: Town = _first_town_of(String(t["a"]))
	var b: Town = _first_town_of(String(t["b"]))
	if a == null or b == null:
		treaties.remove(t)
		return
	var ra: String = String(terms.get("a_gives", "wood"))
	var rb: String = String(terms.get("b_gives", "iron"))
	t["acc"] = float(t["acc"]) + float(terms.get("per_min", 0)) * dt / 60.0
	while float(t["acc"]) >= 1.0:
		t["acc"] = float(t["acc"]) - 1.0
		var keep: float = Treaties.num("trade_deal_keep", 30.0)
		if float(a.stock.get(ra, 0.0)) >= keep + 1.0 and float(b.stock.get(rb, 0.0)) >= keep + 1.0 \
				and float(b.stock.get(ra, 0.0)) + 1.0 <= Economy.cap(b, ra) and float(a.stock.get(rb, 0.0)) + 1.0 <= Economy.cap(a, rb):
			a.stock[ra] = float(a.stock[ra]) - 1.0
			b.stock[ra] = float(b.stock.get(ra, 0.0)) + 1.0
			b.stock[rb] = float(b.stock[rb]) - 1.0
			a.stock[rb] = float(a.stock.get(rb, 0.0)) + 1.0
			treaties.bump("trade_units", 2)


## AI proposals (to each other and to the player), AI betrayals, and
## treaties voided by a lord near victory.
func _diplo_ai_step() -> void:
	for t: Dictionary in treaties.active.duplicate():
		for o: String in [String(t["a"]), String(t["b"])]:
			if near_victory(o) and t["kind"] != "joint_attack" and treaties.active.has(t):
				treaties.remove(t)
				treaties.bump("voided")
				if String(t["kind"]) == "alliance":
					diplomacy.break_alliance(String(t["a"]), String(t["b"]))
				_arc_say("%s is too close to the crown: the %s with %s is void" % [_them_name(o).capitalize(),
					Treaties.kind_name(String(t["kind"])).to_lower(), _them_name(Treaties.partner(t, o))])
				treaties_changed.emit()
	if clock < Treaties.num("first_proposal_s", 240.0):
		return
	for me: String in _arc_ai_owners():
		if clock >= float(treaties.next_betray_check.get(me, 0.0)):
			treaties.next_betray_check[me] = clock + Treaties.sub("betrayal", "check_every_s", 30.0)
			_ai_consider_betrayal(me)
		if clock >= float(treaties.next_propose.get(me, Treaties.num("first_proposal_s", 240.0))):
			var every: float = Treaties.num("ai_propose_every_s", 120.0)
			treaties.next_propose[me] = clock + every * (0.75 + treaties.rng.randf() * 0.5)
			_ai_propose(me)


func _ai_consider_betrayal(me: String) -> void:
	for t: Dictionary in treaties.of(me):
		var other: String = Treaties.partner(t, me)
		var ratio: float = _power_of(me) / _power_of(other)
		# Issue #219: a hostage in the partner's hands makes a lord think twice.
		if accords.guarded(me, other):
			ratio *= Accords.sec("hostage", "betray_guard", 0.5)
		if DiploJudge.should_betray(_personality_of(me), String(t["kind"]), ratio, treaties.rng.randf()):
			break_treaty(me, int(t["id"]))
			return


## An AI picks the deal it wants most (judged from its own side) and sends it.
func _ai_propose(me: String, only_to: String = "") -> void:
	var best: Dictionary = {}
	var best_s: float = Treaties.num("propose_desire_at", 1.0)
	for other: String in lords():
		if other == me or towns_held(other) == 0 or (only_to != "" and other != only_to):
			continue
		if other == PLAYER_TOWN and clock < treaties.next_player_proposal and not _player_is_ai():
			continue
		var options: Array[Dictionary] = []
		for kind: String in Treaties.KINDS:
			# Issue #202: trade pacts have their own cadence (TradeRoads.ai_step);
			# issue #219: peace and marriages too (_accords_ai_step).
			if kind in ["trade_pact", "peace", "marriage"]:
				continue
			options.append({"kind": kind, "terms": default_terms(kind, me, other)})
		options.append({"kind": "tribute", "terms": {"payer": other, "payee": me,
			"gold_per_min": int(Treaties.num("tribute_gold_per_min", 3))}})
		for opt: Dictionary in options:
			var kind: String = String(opt["kind"])
			if treaty_block_reason(me, other, kind, opt["terms"]) != "":
				continue
			# My desire = how I would judge it if `other` offered it.
			var desire: Dictionary = DiploJudge.evaluate(kind, _mirror_terms(kind, opt["terms"]), diplo_context(me, other, kind, _mirror_terms(kind, opt["terms"])))
			var s: float = float(desire["score"])
			if kind == "tribute" and String(opt["terms"]["payer"]) == other:
				# Demands only make sense against the much weaker.
				if _power_of(me) / _power_of(other) < Treaties.num("tribute_ratio", 1.6):
					continue
			if s > best_s:
				best_s = s
				best = {"to": other, "kind": kind, "terms": opt["terms"]}
	if best.is_empty():
		return
	var to: String = String(best["to"])
	if to == PLAYER_TOWN:
		treaties.next_player_proposal = clock + Treaties.num("player_proposal_gap_s", 150.0)
	propose_treaty(me, to, String(best["kind"]), best["terms"])


## Terms as seen from the other side (trade deal gives swap, joint target kept).
static func _mirror_terms(kind: String, terms: Dictionary) -> Dictionary:
	if kind == "trade_deal":
		return {"a_gives": terms.get("b_gives", ""), "b_gives": terms.get("a_gives", ""), "per_min": terms.get("per_min", 0)}
	return terms


## Allies of a warned town's owner march to defend it (AI allies only).
func _diplo_on_warned(a: Army, town_id: String) -> void:
	# Issue #191: alliance defence now runs through aid requests.
	_aid_on_warned(a, town_id)


## Lord reactions to a battle between `winner` and `loser`.
func _diplo_battle(winner: String, loser: String, place: String) -> void:
	if winner == PLAYER_TOWN and loser != PLAYER_TOWN:
		_lord_say(loser, "plea" if _power_of(loser) < _power_of(PLAYER_TOWN) * 0.6 else "threat", {"place": place})
	elif loser == PLAYER_TOWN and winner != PLAYER_TOWN:
		_lord_say(winner, "taunt", {"place": place})


## Lord reactions to the crown race: boasts near victory, offers to a leading player.
func _diplo_crowns(lead: String) -> void:
	for o: String in _arc_ai_owners():
		if near_victory(o):
			_lord_say(o, "boast")
	if lead == PLAYER_TOWN and crowns_of(PLAYER_TOWN) >= Crowns.danger_at() - 2:
		var ais: Array[String] = _arc_ai_owners()
		if not ais.is_empty():
			var weakest: String = ais[0]
			for o: String in ais:
				if _power_of(o) < _power_of(weakest):
					weakest = o
			_lord_say(weakest, "offer")


# --- Issue #195: late game (wonders, royal titles, endgame crises) -----------
# Bookkeeping lives in LateGame (scripts/sim/late_game.gd); this section pays
# costs, applies effects, spawns crisis armies and announces everything.
# Runs with the match arc. Tuning: data/late_game.json, GDD section 40.

## Something in the late game changed (Wonders / Titles panel refresh).
signal late_game_changed
## {"t", "kind", "owner", "text"}: wonder, title and crisis news.
signal late_game_event(event: Dictionary)

var late_game := LateGame.new()


func _late_reset() -> void:
	late_game = LateGame.new()
	late_game.reset(match_seed)
	if not engagement_started.is_connected(_late_on_engagement_started):
		engagement_started.connect(_late_on_engagement_started)
	if not engagement_ended.is_connected(_late_on_engagement_ended):
		engagement_ended.connect(_late_on_engagement_ended)


## "Your" / "The Baron's" / "the Rebels'".
func _late_poss(o: String) -> String:
	if o == PLAYER_TOWN:
		return "Your"
	var n: String = owner_name(o)
	return n + ("'" if n.ends_with("s") else "'s")


static func _late_real(o: String) -> bool:
	return not is_npc_faction(o)


func _late_town_owner() -> Dictionary:
	var out: Dictionary = {}
	for id: String in town_order:
		out[id] = (towns[id] as Town).owner
	return out


## Home town of `owner` for title bonuses and levies: its first held town.
func _late_home(owner: String) -> Town:
	var t: Town = player_town() if owner == PLAYER_TOWN else null
	if t != null and t.owner == owner:
		return t
	for id: String in town_order:
		if (towns[id] as Town).owner == owner:
			return towns[id]
	return null


func has_wonder(owner: String, wonder: String) -> bool:
	return late_game.built.has(wonder) and town(String(late_game.built[wonder])) != null \
		and town(String(late_game.built[wonder])).owner == owner


func wonders_of(owner: String) -> Array[String]:
	return late_game.wonders_of(owner, _late_town_owner())


func title_of(owner: String) -> String:
	return late_game.title_of(owner)


## Writes each lord's late-game crowns into Crowns before a rescore.
func _late_crowns() -> void:
	var map: Dictionary = _late_town_owner()
	for o: String in lords():
		crowns.late[o] = late_game.bonus_crowns(o, map)


func _late_say(kind: String, owner: String, text: String, lord_kind: String = "") -> void:
	_arc_say(text)
	late_game.note(clock, text)
	late_game_event.emit({"t": clock, "kind": kind, "owner": owner, "text": text})
	late_game_changed.emit()
	if lord_kind != "" and owner != PLAYER_TOWN:
		_lord_say(owner, lord_kind, {}, true)


func _late_step(dt: float) -> void:
	for ev: Dictionary in late_game.step_wonders(clock):
		var w: String = String(ev["wonder"])
		var wname: String = String(LateGame.wonder_def(w).get("name", w))
		var o: String = String(ev["owner"])
		var p: Dictionary = ev["project"]
		match String(ev["kind"]):
			"stage":
				var line: String = "%s %s: stage %d of %d done" % [_late_poss(o), wname, int(p["stages"]), LateGame.stages_needed(w)]
				log_event(line)
				late_game_changed.emit()
			"built":
				chron("wonder_built", o, "", {"thing": wname, "place": _site_name(String(p["town"]))})
				_late_say("wonder_built", o, "WONDER: %s %s the %s at %s (+%d crowns)" % [_them_name(o).capitalize(),
					"complete" if o == PLAYER_TOWN else "completes", wname, _site_name(String(p["town"])),
					int(LateGame.wonder_def(w).get("crowns", 2))], "wonder")
			"lost":
				_late_say("wonder_lost", o, "%s works on the %s are abandoned: it was finished elsewhere" % [_late_poss(o), wname])
	_late_effects(dt)
	_late_titles_step()
	_late_crisis_step(dt)
	_late_wonder_alarm()


func _site_name(id: String) -> String:
	var s: Town = site(id)
	return s.display_name if s != null else id


func _late_gold(t: Town, key: String, per_min: float, dt: float) -> void:
	if t == null or per_min <= 0.0:
		return
	var v: float = float(late_game.acc.get(key, 0.0)) + per_min * dt / 60.0
	var whole: int = floori(v)
	if whole >= 1:
		Treasury.add(t, whole)
		v -= float(whole)
		resources_changed.emit(t.id)
	late_game.acc[key] = v


func _late_effects(dt: float) -> void:
	if late_game.built.has("market_hall"):
		_late_gold(town(String(late_game.built["market_hall"])), "market_hall",
			float(LateGame.wonder_def("market_hall").get("gold_per_min", 0)), dt)
	if late_game.built.has("citadel"):
		var t: Town = town(String(late_game.built["citadel"]))
		var d: Dictionary = LateGame.wonder_def("citadel")
		var v: float = float(late_game.acc.get("citadel", 0.0)) + dt
		if v >= float(d.get("garrison_every_s", 60)):
			v = 0.0
			if t != null and _late_real(t.owner) and Town.count_units(t.units) < int(d.get("garrison_max", 16)):
				Town.add_units(t.units, {String(d.get("garrison_unit", "spearman")): 1})
				resources_changed.emit(t.id)
		late_game.acc["citadel"] = v
	var treasurer: String = late_game.holder("treasurer")
	if treasurer != "":
		var td: Dictionary = LateGame.title_def("treasurer")
		var home: Town = _late_home(treasurer)
		_late_gold(home, "treasurer", float(td.get("gold_per_min", 0)), dt)
		if late_game.next_levy <= 0.0:
			late_game.next_levy = clock + float(td.get("levy_every_s", 300))
		elif clock >= late_game.next_levy:
			late_game.next_levy = clock + float(td.get("levy_every_s", 300))
			_late_levy(treasurer, home, int(td.get("levy_gold", 6)))
	else:
		late_game.next_levy = 0.0
	var famine: bool = String(late_game.crisis.get("kind", "")) == "famine"
	if famine:
		var per: float = float(LateGame.crisis_def("famine").get("grain_per_citizen_per_min", 0.5)) * dt / 60.0
		for id: String in town_order:
			var t: Town = towns[id]
			var m: float = 0.5 if has_wonder(t.owner, "cathedral") else 1.0
			t.stock["grain"] = maxf(float(t.stock.get("grain", 0.0)) - per * float(t.population) * m, 0.0)


## The Treasurer's levy to the poorest lord; failing to pay loses the title.
func _late_levy(treasurer: String, home: Town, gold: int) -> void:
	var poorest: String = ""
	for o: String in lords():
		if o == treasurer or towns_held(o) == 0:
			continue
		if poorest == "" or crowns_of(o) < crowns_of(poorest):
			poorest = o
	var to: Town = _late_home(poorest)
	if to == null:
		return
	if home == null or not Treasury.pay(home, gold):
		late_game.strip("treasurer", clock)
		_late_say("title_lost", treasurer, "%s cannot pay the Treasurer's levy and loses the title" % _them_name(treasurer).capitalize())
		return
	Treasury.add(to, gold)
	resources_changed.emit(home.id)
	resources_changed.emit(to.id)
	if treasurer == PLAYER_TOWN or poorest == PLAYER_TOWN:
		log_event("Treasurer's levy: %s pays %d gold to %s" % [_them_name(treasurer).capitalize(), gold, _them_name(poorest)])


# --- Wonders (player and AI API) ---

## Why `town_id`'s owner cannot begin `wonder` there ("" when it can).
func wonder_start_reason(town_id: String, wonder: String) -> String:
	if not arc_enabled:
		return "Wonders are part of the match arc"
	var t: Town = town(town_id)
	return late_game.start_block_reason(t.owner if t != null else "", wonder, t)


## Begins `wonder` in `town_id`; resources go in with contribute_wonder.
func start_wonder(town_id: String, wonder: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("start_wonder", [town_id, wonder])
	if wonder_start_reason(town_id, wonder) != "":
		return false
	var t: Town = town(town_id)
	late_game.start(t.owner, wonder, town_id, clock)
	_late_say("wonder_started", t.owner, "%s %s the %s at %s" % [_them_name(t.owner).capitalize(),
		"begin" if t.owner == PLAYER_TOWN else "begins", String(LateGame.wonder_def(wonder).get("name", wonder)), t.display_name])
	return true


func wonder_stage_reason(owner: String) -> String:
	var p: Dictionary = late_game.project_of(owner)
	var why: String = late_game.stage_block_reason(p)
	if why != "":
		return why
	var t: Town = town(String(p["town"]))
	if t == null or t.owner != owner:
		return "The wonder's town is lost"
	return ""


static func _late_cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r: String in cost:
		parts.append("%d %s" % [ceili(float(cost[r])), r])
	return ", ".join(parts)


## Pours resources from the wonder's town into its next stage: `share` of
## what lies above `keep` (resource -> amount; "gold" too), never more than is
## owed. Returns the amount moved (0 when nothing could be given).
func contribute_wonder(owner: String, share: float = 1.0, keep: Dictionary = {}) -> float:
	if wonder_stage_reason(owner) != "":
		return 0.0
	var p: Dictionary = late_game.project_of(owner)
	var t: Town = town(String(p["town"]))
	var give: Dictionary = {}
	var moved: float = 0.0
	var owed: Dictionary = LateGame.owed(p)
	for r: String in owed:
		var have: float = float(Treasury.gold(t)) if Town.is_currency(r) else float(t.stock.get(r, 0.0))
		var amount: float = minf((have - float(keep.get(r, 0.0))) * share, float(owed[r]))
		if Town.is_currency(r):
			amount = floorf(amount)
		if amount < 1.0:
			continue
		if Town.is_currency(r):
			if not Treasury.pay(t, int(amount)):
				continue
		else:
			t.stock[r] = float(t.stock[r]) - amount
		give[r] = amount
		moved += amount
	if give.is_empty():
		return 0.0
	if late_game.pay_in(p, give, clock) and (owner == PLAYER_TOWN or towns_held(PLAYER_TOWN) > 0):
		log_event("%s %s: stage %d of %d under way" % [_late_poss(owner),
			String(LateGame.wonder_def(String(p["wonder"])).get("name", "")), int(p["stages"]) + 1, LateGame.stages_needed(String(p["wonder"]))])
	resources_changed.emit(t.id)
	late_game_changed.emit()
	return moved


## Player button: give everything the wonder's town can spare.
func fund_wonder_stage(owner: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("fund_wonder_stage", [owner])
	return contribute_wonder(owner, 1.0) > 0.0


## Raid hook: a raid on a town wrecks the wonder stage under way there.
func _late_raided(t: Town, raider: String) -> void:
	if not arc_enabled or t == null:
		return
	var p: Dictionary = late_game.raided(t.id, clock)
	if not p.is_empty() and (t.owner == PLAYER_TOWN or raider == PLAYER_TOWN):
		log_event("%s raid sets back the %s works at %s" % [_late_poss(raider),
			String(LateGame.wonder_def(String(p["wonder"])).get("name", "")), t.display_name])


func _late_captured(site_id: String, old_owner: String, new_owner: String) -> void:
	var p: Dictionary = late_game.captured(site_id, new_owner)
	if not p.is_empty():
		var wname: String = String(LateGame.wonder_def(String(p["wonder"])).get("name", ""))
		var kept: bool = late_game.projects.has(p)
		if kept:
			chron("wonder_taken", new_owner, old_owner, {"thing": wname, "place": _site_name(site_id)})
			_chron_grieve(old_owner, new_owner, "wonder_taken", {"thing": wname})
		_late_say("wonder_taken", new_owner, "%s %s the %s works at %s" % [_them_name(new_owner).capitalize(),
			("seize" if new_owner == PLAYER_TOWN else "seizes") if kept else ("raze" if new_owner == PLAYER_TOWN else "razes"), wname, _site_name(site_id)])
	for w: String in late_game.built:
		if String(late_game.built[w]) == site_id:
			_late_say("wonder_taken", new_owner, "%s %s the %s from %s" % [_them_name(new_owner).capitalize(),
				"take" if new_owner == PLAYER_TOWN else "takes", String(LateGame.wonder_def(w).get("name", w)), _them_name(old_owner)])
	# Marshal: losing an ally's town to a third lord costs the title.
	var m: String = late_game.holder("marshal")
	if m != "" and _late_real(old_owner) and old_owner != m and new_owner != m and diplomacy.allied(m, old_owner):
		late_game.strip("marshal", clock)
		_late_say("title_lost", m, "%s failed to defend an ally at %s and is stripped of the Marshal's baton" % [_them_name(m).capitalize(), _site_name(site_id)])


## AI reaction: a wonder at its alarm stage draws a coalition against the builder.
func _late_wonder_alarm() -> void:
	var b: String = late_game.alarming_builder(clock)
	if b == "" or not rivalry.coalition.is_empty() or clock < rivalry._coalition_ready_at:
		return
	var p: Dictionary = late_game.project_of(b)
	if p.is_empty() or bool(p.get("alarmed", false)):
		return
	p["alarmed"] = true
	var members: Array[String] = []
	for o: String in _arc_ai_owners():
		if o != b and not diplomacy.allied(o, b):
			members.append(o)
	if members.is_empty():
		return
	rivalry.coalition = {"against": b, "members": members, "reason": "wonder",
		"until": clock + LateGame.rule("wonder_rules", "coalition_s", 240.0)}
	arc_stats["coalitions"] = int(arc_stats.get("coalitions", 0)) + 1
	late_game.bump("wonder_coalitions")
	var names: PackedStringArray = []
	for o: String in members:
		names.append(owner_name(o))
	_late_say("wonder_coalition", b, "%s band together to stop %s's %s" % [" and ".join(names), _them_name(b),
		String(LateGame.wonder_def(String(p["wonder"])).get("name", ""))])


## Attack-score multiplier against a lord whose wonder is past the alarm stage.
func _late_target_bias(owner: String, target_owner: String) -> float:
	if owner == target_owner:
		return 1.0
	var p: Dictionary = late_game.project_of(target_owner)
	if p.is_empty() or int(p["stages"]) < int(LateGame.rule("wonder_rules", "alarm_stage", 2)):
		return 1.0
	return 1.0 + LateGame.rule("wonder_rules", "target_bias", 0.8)


func _late_army_cap_bonus(owner: String) -> int:
	return int(LateGame.title_def("marshal").get("army_cap_bonus", 1)) if late_game.has_title(owner, "marshal") else 0


# --- Titles ---

func _title_reputation_reason(owner: String, title: String) -> String:
	if title == "chancellor" and town_life.standing(owner) == "tyrant":
		return "A tyrant cannot be Chancellor"
	return ""


func title_claim_reason(owner: String, title: String) -> String:
	if not arc_enabled:
		return "Titles are part of the match arc"
	if towns_held(owner) == 0:
		return "No town"
	var reputation_reason: String = _title_reputation_reason(owner, title)
	if reputation_reason != "":
		return reputation_reason
	return late_game.claim_block_reason(owner, title, crowns.current, clock)


func claim_title(owner: String, title: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("claim_title", [owner, title])
	if title_claim_reason(owner, title) != "":
		return false
	late_game.claim(title, owner, clock)
	chron("title_claimed", owner, "", {"thing": String(LateGame.title_def(title).get("name", title))})
	if title == "treasurer":
		late_game.next_levy = 0.0
	_late_say("title_claimed", owner, "%s %s the title of %s (+1 crown)" % [_them_name(owner).capitalize(),
		"claim" if owner == PLAYER_TOWN else "claims", String(LateGame.title_def(title).get("name", title))], "title")
	return true


func title_contest_reason(owner: String, title: String) -> String:
	if not arc_enabled:
		return "Titles are part of the match arc"
	if towns_held(owner) == 0:
		return "No town"
	var reputation_reason: String = _title_reputation_reason(owner, title)
	if reputation_reason != "":
		return reputation_reason
	return late_game.contest_block_reason(owner, title, crowns.current, clock)


## Challenges the holder of `title`: the lords vote for a while; battles won
## between the two count as extra votes.
func contest_title(owner: String, title: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("contest_title", [owner, title])
	if title_contest_reason(owner, title) != "":
		return false
	var c: Dictionary = late_game.open_contest(title, owner, clock)
	_late_say("title_contest", owner, "%s %s %s claim to the %s's seat: the lords will vote (%ds)" % [
		_them_name(owner).capitalize(), "challenge" if owner == PLAYER_TOWN else "challenges", _late_poss(String(c["holder"])).to_lower() if String(c["holder"]) == PLAYER_TOWN else _late_poss(String(c["holder"])),
		String(LateGame.title_def(title).get("name", title)), int(LateGame.rule("title_rules", "contest_s", 120.0))])
	return true


func vote_title(voter: String, title: String, candidate: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("vote_title", [voter, title, candidate])
	if not late_game.vote(title, voter, candidate):
		return false
	if voter == PLAYER_TOWN:
		log_event("You vote for %s as %s" % [_them_name(candidate), String(LateGame.title_def(title).get("name", title))])
	late_game_changed.emit()
	return true


## How much one lord's vote weighs (Chancellor and Great Cathedral double it).
func title_vote_weight(voter: String) -> float:
	var w: float = 1.0
	if late_game.has_title(voter, "chancellor"):
		w *= float(LateGame.title_def("chancellor").get("vote_weight", 2))
	if has_wonder(voter, "cathedral"):
		w *= float(LateGame.wonder_def("cathedral").get("vote_weight", 2))
	return w


## An AI voter's leaning towards `cand` (relations, alliance, goodwill, grudges).
func title_vote_score(voter: String, cand: String) -> float:
	var s: float = float(diplomacy.relation(voter, cand)) / 50.0
	if diplomacy.allied(voter, cand):
		s += 2.0
	s += rivalry.goodwill_of(voter, cand) * 0.3 - rivalry.grudge(voter, cand) * 0.4
	if cand == crown_leader():
		s -= 0.5
	return s


func _late_titles_step() -> void:
	# AI lords (and the AI-run player town) cast their votes.
	for c: Dictionary in late_game.contests:
		var votes: Dictionary = c["votes"]
		for id: String in ai:
			var v: String = (ai[id] as AiController).owner
			if votes.has(v) or v == String(c["challenger"]) or v == String(c["holder"]) or towns_held(v) == 0:
				continue
			var ch: String = String(c["challenger"])
			var h: String = String(c["holder"])
			late_game.vote(String(c["title"]), v, ch if title_vote_score(v, ch) > title_vote_score(v, h) else h)
	for r: Dictionary in late_game.resolve_contests(clock, title_vote_weight):
		var tname: String = String(LateGame.title_def(String(r["title"])).get("name", ""))
		var t: Dictionary = r["tally"]
		var w: String = String(r["winner"])
		var l: String = String(r["loser"])
		var score: String = "%s-%s" % [str(snappedf(float(t.get(w, 0.0)), 0.1)), str(snappedf(float(t.get(l, 0.0)), 0.1))]
		if w != String(r.get("holder", w)):
			chron("title_stolen", w, l, {"thing": tname})
			_chron_grieve(l, w, "title_stolen", {"thing": tname})
		_late_say("title_result", w, "%s %s the vote for %s (%s)" % [_them_name(w).capitalize(), "win" if w == PLAYER_TOWN else "wins", tname, score])
	# Holders who lost every town lose their titles.
	for title: String in late_game.titles.keys():
		var h: String = late_game.holder(String(title))
		if towns_held(h) == 0:
			late_game.strip(String(title), clock)


# --- Crises ---

func _late_crisis_step(dt: float) -> void:
	var c: Dictionary = late_game.crisis
	if not c.is_empty():
		_late_apply_crisis(c, dt)
		if late_game.crisis.is_empty():
			return
		if clock >= float(c["until"]) or bool(c.get("done", false)):
			_late_end_crisis()
		return
	var order: Array[String] = lords()
	order.sort_custom(func(a: String, b: String) -> bool: return crowns_of(a) > crowns_of(b))
	var decided: bool = order.size() >= 2 and crowns_of(order[0]) - crowns_of(order[1]) >= int(LateGame.rule("crises", "decided_margin", 3))
	var kind: String = late_game.roll_crisis(clock, decided)
	if kind != "":
		start_crisis(kind)


## Starts an endgame crisis now (also used by tests). Returns the entry or {}.
## `town_id` (issue #209): a revolt rises in that town instead of the largest.
func start_crisis(kind: String, town_id: String = "") -> Dictionary:
	var d: Dictionary = LateGame.crisis_def(kind)
	if d.is_empty() or not late_game.crisis.is_empty():
		return {}
	var lead: String = crown_leader()
	var text: String = String(d.get("text", kind))
	var c: Dictionary = {}
	match kind:
		"succession":
			if towns_held(lead) == 0:
				return {}
			var home: Town = _late_home(lead)
			c = late_game.start_crisis(kind, clock, lead, home.id if home != null else "")
			text = text % _them_name(lead)
			var title: String = late_game.title_of(lead)
			var rival: String = _late_runner_up(lead)
			if title != "" and rival != "" and late_game.contest_of(title).is_empty() \
					and _title_reputation_reason(rival, title) == "":
				late_game.open_contest(title, rival, clock)
		"revolt":
			var t: Town = town(town_id) if town_id != "" else _late_largest_town(true)
			if town_id != "" and t != null and has_wonder(t.owner, "cathedral"):
				return {}
			if t == null:
				return {}
			var units: Dictionary = {}
			var grow: float = 1.0 + float(d.get("per_citizen", 0.0)) * float(t.population)
			for u: String in (d.get("units", {}) as Dictionary):
				units[u] = maxi(1, roundi(float(d["units"][u]) * grow))
			var a: Army = _spawn_raiding_host(t.id, {"units": units}, "rebels", false, "Peasant rebels")
			if a == null:
				return {}
			c = late_game.start_crisis(kind, clock, t.owner, t.id)
			c["army"] = a.id
			text = text % t.display_name if town_id == "" else "Peasants of %s rise in revolt against their lord!" % t.display_name
		"invasion":
			var t: Town = _late_largest_town(false, lead)
			if t == null:
				return {}
			var a: Army = _spawn_raiding_host(t.id, d, "invaders", true, "Foreign host")
			if a == null:
				return {}
			c = late_game.start_crisis(kind, clock, t.owner, t.id)
			c["army"] = a.id
			c["answered"] = {}
			c["sent"] = []
			c["start_size"] = a.size()
			c["last_size"] = a.size()
			text = text % t.display_name
		"famine":
			c = late_game.start_crisis(kind, clock, "", "")
		_:
			return {}
	c["text"] = text
	chron("crisis", String(c.get("target", "")), "", {"thing": text})
	_late_say("crisis", String(c.get("target", "")), "CRISIS: %s" % text)
	for o: String in lords():
		if o != PLAYER_TOWN and towns_held(o) > 0:
			_lord_say(o, "crisis")
			break
	return c


func _late_runner_up(not_owner: String) -> String:
	var best: String = ""
	for o: String in lords():
		if o == not_owner or towns_held(o) == 0 or late_game.title_of(o) != "":
			continue
		if best == "" or crowns_of(o) > crowns_of(best):
			best = o
	return best


## Largest town by population (ties: Town Hall). `skip_cathedral`: spare the
## Great Cathedral's towns. `prefer_owner`: pick among that lord's towns first.
func _late_largest_town(skip_cathedral: bool, prefer_owner: String = "") -> Town:
	var best: Town = null
	for pass_i: int in 2:
		for id: String in town_order:
			var t: Town = towns[id]
			if not _late_real(t.owner) or (skip_cathedral and has_wonder(t.owner, "cathedral")):
				continue
			if pass_i == 0 and prefer_owner != "" and t.owner != prefer_owner:
				continue
			if best == null or t.population > best.population or (t.population == best.population and t.level("town_hall") > best.level("town_hall")):
				best = t
		if best != null:
			return best
	return best


func _late_apply_crisis(c: Dictionary, _dt: float) -> void:
	match String(c["kind"]):
		"succession":
			var o: String = String(c["target"])
			var d: Dictionary = LateGame.crisis_def("succession")
			if o != PLAYER_TOWN and ai_enabled and clock - float(c["started"]) >= float(d.get("ai_settle_after_s", 30)):
				settle_succession(o)
		"revolt":
			if army(int(c.get("army", -1))) == null:
				c["done"] = true
		"invasion":
			var a: Army = army(int(c.get("army", -1)))
			if a == null:
				c["done"] = true
				return
			c["last_size"] = a.size()
			if ai_enabled:
				_late_answer_invasion(c, a)


## AI lords send part of their home army to meet the foreign host on its road:
## each picks the node ahead of the host it can reach first.
func _late_answer_invasion(c: Dictionary, invader: Army) -> void:
	var answered: Dictionary = c.get("answered", {})
	if clock < float(c.get("next_answer", 0.0)):
		return
	c["next_answer"] = clock + 5.0
	var need: int = int(LateGame.crisis_def("invasion").get("ai_answer_units", 6))
	var ahead: Array[String] = invader.nodes_ahead()
	for id: String in ai:
		var o: String = (ai[id] as AiController).owner
		if answered.has(o) or towns_held(o) == 0 or is_npc_faction(o):
			continue
		var home: Town = (ai[id] as AiController).home()
		if home == null:
			continue
		# An idle formed army marches out and holds the road (the invaded lord
		# defends its outskirts).
		var sent: bool = false
		for a: Army in armies.duplicate():
			var free: bool = a.state == Army.State.IDLE or (a.state == Army.State.MARCHING and a.order in [Army.Order.RETURN, Army.Order.NONE])
			if a.owner != o or not free or a.engagement_id >= 0 or a.size() < need:
				continue
			if o == String(c["target"]):
				if issue_order(a.id, Army.Order.DEFEND_OUTSKIRTS, String(c["town"])):
					sent = true
					break
				continue
			var at: String = _late_meet_node_from(a.location() if a.location() != "" else a.origin, a.units, invader, ahead)
			if at != "" and issue_order(a.id, Army.Order.HALT, at):
				(c.get("sent", []) as Array).append(a.id)
				sent = true
				break
		if sent:
			answered[o] = true
			_late_say("invasion_answer", o, "%s %s the call and %s against the foreign host" % [_them_name(o).capitalize(),
				"answer" if o == PLAYER_TOWN else "answers", "march" if o == PLAYER_TOWN else "marches"])
			continue
		var send: Dictionary = {}
		var n: int = 0
		for u: String in home.units:
			if u in AiController.SIEGE:
				continue
			# The invaded lord keeps a third at home; others send two thirds.
			var k: int = int(home.units[u]) - int(home.units[u]) / 3
			if k > 0:
				send[u] = k
				n += k
		if n < need:
			continue
		var node: String = _late_meet_node(home, send, invader, ahead)
		if node == "":
			continue
		if intercept(invader.id, home.id, node, send) != null:
			answered[o] = true
			_late_say("invasion_answer", o, "%s %s the call and %s against the foreign host" % [_them_name(o).capitalize(),
				"answer" if o == PLAYER_TOWN else "answers", "march" if o == PLAYER_TOWN else "marches"])
	c["answered"] = answered


## Road node ahead of `invader` that an army from `home` reaches before it ("" when none).
func _late_meet_node(home: Town, units: Dictionary, invader: Army, ahead: Array[String]) -> String:
	return _late_meet_node_from(home.id, units, invader, ahead)


func _late_meet_node_from(from: String, units: Dictionary, invader: Army, ahead: Array[String]) -> String:
	var my_speed: float = maxf(Army.march_speed(units), 0.01)
	var inv_speed: float = maxf(invader.speed, 0.01)
	var best: String = ""
	var best_d: float = INF
	for node: String in ahead:
		if node == from or roads.nodes[node].get("kind", "waypoint") == "town":
			continue
		var path: Array[String] = roads.shortest_path(from, node)
		if path.is_empty():
			continue
		var d: float = roads.path_length(path)
		if d / my_speed <= invader.distance_to_node(node) / inv_speed and d < best_d:
			best = node
			best_d = d
	return best


func _late_on_engagement_started(e: Engagement) -> void:
	_late_note_invasion_fight(e, false)


func _late_on_engagement_ended(e: Engagement) -> void:
	_late_note_invasion_fight(e, true)


func _late_note_invasion_fight(e: Engagement, ended: bool) -> void:
	var c: Dictionary = late_game.crisis
	if not arc_enabled or String(c.get("kind", "")) != "invasion":
		return
	var inv: int = int(c.get("army", -1))
	var side: int = -1
	for s: int in 2:
		for a: Army in e.sides[s]:
			if a.id == inv:
				side = s
	if side < 0:
		return
	var parts: Dictionary = c["participants"]
	for a: Army in e.sides[1 - side]:
		if _late_real(a.owner):
			parts[a.owner] = true
	var st: Town = site(e.site_id) if e.site_id != "" else null
	if st != null and _late_real(st.owner):
		parts[st.owner] = true
	if ended:
		var host: Army = army(inv)
		if host == null or host.size() <= 0 or host.order == Army.Order.RETREAT:
			c["beaten"] = true


func settle_succession_reason(owner: String) -> String:
	var c: Dictionary = late_game.crisis
	if String(c.get("kind", "")) != "succession" or String(c.get("target", "")) != owner:
		return "No succession dispute"
	var gold: int = int(LateGame.crisis_def("succession").get("settle_gold", 15))
	var home: Town = _late_home(owner)
	if home == null or not Treasury.can_pay(home, gold):
		return "Needs %d gold" % gold
	return ""


## Buys off the pretender: pays the gold and ends the dispute early.
func settle_succession(owner: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("settle_succession", [owner])
	if settle_succession_reason(owner) != "":
		return false
	Treasury.pay(_late_home(owner), int(LateGame.crisis_def("succession").get("settle_gold", 15)))
	late_game.bump("succession_settled")
	late_game.crisis["done"] = true
	_late_say("crisis_end", owner, "%s %s the pretender and settle%s the succession" % [_them_name(owner).capitalize(),
		"buy off" if owner == PLAYER_TOWN else "buys off", "" if owner == PLAYER_TOWN else "s"])
	_late_end_crisis()
	return true


func _late_end_crisis() -> void:
	var c: Dictionary = late_game.end_crisis()
	if c.is_empty():
		return
	match String(c["kind"]):
		"invasion":
			# Armies that held the road go home.
			for id: Variant in (c.get("sent", []) as Array):
				var held: Army = army(int(id))
				if held != null and held.order in [Army.Order.HALT, Army.Order.DEFEND_OUTSKIRTS]:
					issue_order(held.id, Army.Order.RETURN)
			var parts: Dictionary = c.get("participants", {})
			# Worn down to half its strength (walls, garrison, armies) also counts
			# as beaten; the invaded lord then shares the glory.
			if int(c.get("last_size", 0)) * 2 <= int(c.get("start_size", 0)):
				c["beaten"] = true
				if _late_real(String(c.get("target", ""))):
					parts[String(c["target"])] = true
			if bool(c.get("beaten", false)) and not parts.is_empty():
				late_game.bump("invasions_beaten")
				var names: PackedStringArray = []
				for o: String in parts:
					late_game.defender_crowns[o] = int(late_game.defender_crowns.get(o, 0)) + int(LateGame.crisis_def("invasion").get("crowns", 1))
					late_game.bump("defender_crowns")
					names.append(_them_name(String(o)))
				_late_say("crisis_end", "", "The foreign host is beaten! Crowns for its defenders: %s" % ", ".join(names))
				var m: String = late_game.holder("marshal")
				if m != "" and not parts.has(m):
					late_game.strip("marshal", clock)
					_late_say("title_lost", m, "%s stayed home while the realm fought and loses the Marshal's baton" % _them_name(m).capitalize())
			else:
				_late_say("crisis_end", "", "The foreign host withdraws with its plunder")
		"revolt":
			_late_say("crisis_end", String(c.get("target", "")), "The peasant revolt at %s is over" % _site_name(String(c.get("town", ""))))
		"famine":
			_late_say("crisis_end", "", "The famine ends")
		"succession":
			if not bool(c.get("done", false)):
				_late_say("crisis_end", String(c.get("target", "")), "The succession dispute of %s burns itself out" % _them_name(String(c.get("target", ""))))
	late_game_changed.emit()


## End-screen lines: wonders built, titles held, crises.
func late_game_summary_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	var map: Dictionary = _late_town_owner()
	for w: String in late_game.built:
		out.append("%s: built by %s, held by %s" % [String(LateGame.wonder_def(w).get("name", w)),
			owner_name(String((late_game.built_by.get(w, {}) as Dictionary).get("owner", ""))), owner_name(String(map.get(String(late_game.built[w]), "")))])
	for t: String in late_game.titles:
		out.append("%s: %s" % [String(LateGame.title_def(t).get("name", t)), owner_name(late_game.holder(t))])
	for f: Dictionary in late_game.crises_fired:
		out.append("Crisis at %s: %s" % [format_clock(float(f["t"])), String(f["name"])])
	return out


# --- Issue #191: allies that fight together --------------------------------

## A joint attack was planned / changed state (AllianceOps op dict).
signal joint_op_changed(op: Dictionary)
## An ally of the player is under attack: alert, minimap ping, lord feed.
signal ally_under_attack(ally: String, town_id: String, attacker_id: int)
## An aid request for the player (AllianceOps aid request dict).
signal aid_requested(request: Dictionary)
## A unit stack moved between armies (UI refresh).
signal armies_changed

var ops := AllianceOps.new()


func _ops_reset() -> void:
	ops = AllianceOps.new()
	ops.reset()
	if not ally_under_attack.is_connected(_noop_ally):
		ally_under_attack.connect(_noop_ally)


func _noop_ally(_a: String, _t: String, _id: int) -> void:
	pass


## True when `a` and `b` are allies who may fight together.
func joint_partners(a: String, b: String) -> bool:
	return a != b and diplomacy.allied(a, b)


## True when a hostile army marches on one of `owner`'s own sites.
func threatened(owner: String) -> bool:
	return _attacked_site(owner) != ""


func _is_human(owner: String) -> bool:
	return owner == PLAYER_TOWN and not _player_is_ai()


## "" when `from` may propose a synced joint attack on `target` to `to`.
func joint_block_reason(from: String, to: String, target: String) -> String:
	if match_over:
		return "The match is over"
	if not joint_partners(from, to):
		return "Only allies fight together"
	# Issue #221: a lord who lost every town cannot join an attack (old cards).
	for o: String in [from, to]:
		if towns_held(o) == 0:
			return "%s has fallen" % owner_name(o)
	var s: Town = site(target)
	if s == null:
		return "Pick a target town or fort"
	if s.owner == from or s.owner == to or diplomacy.allied(s.owner, from) or diplomacy.allied(s.owner, to):
		return "That site is friendly"
	if s.owner != "neutral" and (at_peace(from, s.owner) or at_peace(to, s.owner)):
		return "At peace with %s" % owner_name(s.owner)
	if ops.has_open_between(from, to):
		return "Already planning a joint attack with %s" % owner_name(to)
	return ""


## Strength (0 = no army) of what `owner` could send against `target`.
func _op_ratio(owner: String, target: String, a: Army, raid: bool = false) -> float:
	var s: Town = site(target)
	var pow_me: float = AiController.power(a.units) if a != null else AiController.power(_op_spare_units(owner))
	if pow_me <= 0.0 or s == null:
		return 0.0
	# Round 8: wall-2 forts with their archers beat combined legs at even
	# power, so allies judge a fort's defence x fort_defence_mult.
	var fort_k: float = AllianceOps.c("joint_ops", "fort_defence_mult", 1.0) if s.is_fort else 1.0
	# Round 9: a joint raid meets the garrison in the fields, not the walls.
	var def: float = _site_defence(s) / AiController.wall_mult(s.level("wall")) if raid else _site_defence(s) * fort_k
	return pow_me / maxf(def + 1.0, 1.0)


func _op_spare_units(owner: String) -> Dictionary:
	var t: Town = _first_town_of(owner)
	var out: Dictionary = {}
	if t == null:
		return out
	var share: float = AllianceOps.c("joint_ops", "share", 0.6)
	for u: String in t.units:
		if AiController.SIEGE.has(u):
			out[u] = int(t.units[u])
			continue
		var n: int = roundi(int(t.units[u]) * share)
		if n > 0:
			out[u] = n
	if Town.count_units(out) < int(AllianceOps.c("joint_ops", "min_units", 4)):
		return {}
	return out


## The army `owner` would bring: `prefer_id` when usable, else its biggest
## free army, else (AI) a new one from the garrison when `form` is true.
func _op_army(owner: String, prefer_id: int = -1, form: bool = false) -> Army:
	var p: Army = army(prefer_id) if prefer_id >= 0 else null
	if p != null and p.owner == owner and _op_army_ok(p):
		return p
	var best: Army = null
	for a: Army in armies_of(owner):
		if _op_army_ok(a) and (best == null or a.size() > best.size()):
			best = a
	var units: Dictionary = _op_spare_units(owner) if form else {}
	# Round 8: an AI brings the stronger of its biggest free army and a
	# garrison share (small leftover armies made joint legs of 3-4 units).
	if best != null and (units.is_empty() or AiController.power(best.units) >= AiController.power(units)):
		return best
	if not form:
		return null
	var t: Town = _first_town_of(owner)
	if units.is_empty() or t == null:
		return null
	var na: Army = create_army(t.id, units)
	if na != null and not _is_human(owner):
		na.disband_on_return = true
	return na


func _op_army_ok(a: Army) -> bool:
	return a.name != "" and a.engagement_id < 0 and a.state != Army.State.MARCHING and a.state != Army.State.RAIDING \
		and a.size() >= int(AllianceOps.c("joint_ops", "min_units", 4)) and ops.op_of_army(a.id).is_empty() \
		and a.mode != Army.Mode.RETURN


func _joint_ctx(me: String, from: String, target: String, a: Army, theirs: Army = null, raid: bool = false) -> Dictionary:
	var s: Town = site(target)
	var tgt_owner: String = s.owner if s != null else ""
	var own: float = _op_ratio(me, target, a, raid)
	# Round 8: an ally judges the strength of both legs together.
	var both: float = own + (_op_ratio(from, target, theirs, raid) if theirs != null and own > 0.0 else 0.0)
	return {"relation": diplomacy.relation(me, from), "grudge": rivalry.grudge(me, tgt_owner),
		"target_is_leader": tgt_owner == crown_leader(), "target_near_victory": near_victory(tgt_owner),
		"ratio": both, "betrayed_me": treaties.betrayals_by(from, me),
		"threatened": threatened(me),
		"trust_bonus": AllianceOps.c("joint_ops", "player_trust_bonus", 0.2) if from == PLAYER_TOWN else 0.0}


## Proposes a synced joint attack on site `target` from `from` to its ally
## `to`. `at_clock` < 0 = now; else the launch clock (seconds). `army_id` is
## the proposer's army (-1 = its biggest free army). AI allies answer at once:
## {"accepted", "reason", "op"}; the human player gets a card: {"pending"}.
## Round 9: `mode` "raid" makes it a joint raid (both legs raid the fields).
func propose_joint_attack(from: String, to: String, target: String, at_clock: float = -1.0, army_id: int = -1,
		mode: String = "attack") -> Dictionary:
	var _cmd_guard: RefCounted = _record_command("propose_joint_attack", [from, to, target, at_clock, army_id, mode])
	var raid: bool = mode == "raid"
	var block: String = joint_block_reason(from, to, target)
	if block != "":
		return {"accepted": false, "reason": block}
	var mine: Army = _op_army(from, army_id, not _is_human(from))
	if mine == null:
		return {"accepted": false, "reason": "You need a free army of %d+ units" % int(AllianceOps.c("joint_ops", "min_units", 4))
			if from == PLAYER_TOWN else "No army to send"}
	if not _is_human(from) and _joint_cost_reason(mine) != "":
		if mine.disband_on_return and mine.location() == mine.origin:
			disband_army(mine.id)
		return {"accepted": false, "reason": "Can't pay the march"}
	ops.bump("joint_proposed")
	if from == PLAYER_TOWN:
		ops.bump("joint_player_proposed")
	var launch: float = maxf(clock, at_clock)
	if _is_human(to):
		ops.bump("joint_to_player")
		var text: String = "%s asks you to %s %s together%s" % [owner_name(from), "raid" if raid else "attack", site(target).display_name,
			"" if launch <= clock + 1.0 else " at %s" % format_clock(launch)]
		var p: Dictionary = treaties.add_proposal("joint_op", from, to, {"target": target, "launch_at": launch, "army": mine.id, "mode": mode}, clock, text)
		_lord_say(from, "propose", {"deal": "a joint %s on %s" % ["raid" if raid else "attack", site(target).display_name]}, true)
		log_event(text)
		proposal_received.emit(p)
		treaties_changed.emit()
		return {"accepted": false, "pending": p, "reason": "Waiting for your answer"}
	var theirs: Army = _op_army(to, -1, not _is_human(to))
	var v: Dictionary = AllianceOps.judge_joint(_joint_ctx(to, from, target, theirs, mine, raid))
	if theirs == null:
		v = {"accept": false, "reason": "I have no army to spare"}
	elif _joint_cost_reason(theirs) != "":
		v = {"accept": false, "reason": "My treasury can't pay the march"}
	if not bool(v["accept"]):
		ops.bump("joint_refused")
		ops.bump("why:" + String(v["reason"]))
		if theirs != null and theirs.disband_on_return and theirs.location() == theirs.origin:
			disband_army(theirs.id)
		if from == PLAYER_TOWN:
			v["reason"] = _chron_reason(String(v["reason"]), to, from)
			_lord_say(to, "refuse", {}, true)
			log_event("%s refuses the joint attack: %s" % [owner_name(to), String(v["reason"])])
		if not _is_human(from) and mine.disband_on_return and mine.location() == mine.origin:
			disband_army(mine.id)
		return {"accepted": false, "reason": String(v["reason"])}
	var o: Dictionary = _start_joint_op(from, to, target, launch, mine, theirs, mode)
	if o.is_empty():
		return {"accepted": false, "reason": "No road to the target"}
	if from == PLAYER_TOWN:
		_lord_say(to, "thanks", {}, true)
		log_event("%s agrees (%s): joint attack on %s, arrival %s" % [owner_name(to), String(v["reason"]),
			site(target).display_name, format_clock(float(o["arrive_at"]))])
	return {"accepted": true, "reason": String(v["reason"]), "op": o}


## Why `a` could not pay its (shared-supply) joint-attack launch, or "".
func _joint_cost_reason(a: Army) -> String:
	march_cost_mult = AllianceOps.c("joint_ops", "march_cost_mult", 0.5)
	var r: String = send_cost_block_reason(a.origin, a.units, Army.Mode.CAPTURE)
	march_cost_mult = 1.0
	return r


## Seconds `a` needs from where it stands to `to_node` (INF when no road).
func _travel(a: Army, to_node: String) -> float:
	if a.location() == to_node:
		return 0.0
	var r: Dictionary = a.route_to(to_node, roads)
	if (r["path"] as Array).is_empty():
		return INF
	var v: float = Army.march_speed(a.units) * a.stance_march_mult()
	return (float(r["length"]) - float(r["travelled"])) / maxf(v, 0.001) + a.reform_left + float(Defs.mil("reform_time"))


## Plans the op: staging node per leg (the last road node before the target)
## and departures offset so both legs arrive at the same time.
func _start_joint_op(a_owner: String, b_owner: String, target: String, launch: float, aa: Army, ab: Army,
		mode: String = "attack") -> Dictionary:
	var legs: Dictionary = {}
	for pair: Array in [[a_owner, aa], [b_owner, ab]]:
		var ar: Army = pair[1]
		var r: Dictionary = ar.route_to(target, roads)
		var path: Array = r["path"]
		if path.is_empty():
			return {}
		var stage: String = String(path[path.size() - 2]) if path.size() >= 3 else (ar.location() if ar.location() != "" else String(path[0]))
		var stage_travel: float = Army.eta_for(roads.path_length(roads.shortest_path(stage, target)), ar.units)
		legs[String(pair[0])] = {"army": ar.id, "stage": stage, "travel": _travel(ar, target),
			"stage_travel": stage_travel, "depart": 0.0, "staged": false, "departed": false, "arrived_at": -1.0}
	var sch: Dictionary = AllianceOps.schedule(legs, launch)
	for k: String in legs:
		legs[k]["depart"] = float(sch["depart"][k])
	var s: Town = site(target)
	var o: Dictionary = {"id": ops.next_id(), "a": a_owner, "b": b_owner, "target": target, "target_owner": s.owner,
		"launch_at": launch, "arrive_at": float(sch["arrive_at"]), "state": "planned", "created": clock, "won": false, "legs": legs,
		"mode": mode}
	ops.ops.append(o)
	ops.bump("joint_accepted")
	if a_owner == PLAYER_TOWN or b_owner == PLAYER_TOWN:
		ops.bump("joint_player_accepted")
	diplomacy.change(a_owner, b_owner, 3)
	joint_op_changed.emit(o)
	return o


## Seconds until the op's armies hit the target (shared countdown).
func joint_countdown(o: Dictionary) -> float:
	return maxf(float(o.get("arrive_at", clock)) - clock, 0.0)


## Open joint attacks the player is part of (for the HUD countdown).
func player_joint_ops() -> Array[Dictionary]:
	return ops.open_ops_of(PLAYER_TOWN)


## Army ids in open joint ops (map / minimap highlight).
func joint_op_army_ids() -> Array[int]:
	var out: Array[int] = []
	for o: Dictionary in ops.open_ops():
		for k: String in o["legs"]:
			out.append(int(o["legs"][k]["army"]))
	return out


## `by` backs out of a promised joint attack: trust and a grudge with the ally.
func cancel_joint_attack(by: String, op_id: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("cancel_joint_attack", [by, op_id])
	var o: Dictionary = ops.op(op_id)
	if o.is_empty() or not AllianceOps.is_open(o) or not (o["legs"] as Dictionary).has(by):
		return false
	_break_op(o, by, "called off")
	return true


func _break_op(o: Dictionary, by: String, why: String) -> void:
	o["state"] = "broken"
	o["broken_by"] = by
	ops.bump("broken:" + why)
	ops.bump("joint_broken")
	var other: String = String(o["b"]) if String(o["a"]) == by else String(o["a"])
	diplomacy.change(by, other, int(AllianceOps.c("joint_ops", "break_relation", -30)))
	rivalry.hurt_by(other, by, AllianceOps.c("joint_ops", "break_grudge", 3.0))
	chron("joint_broken", by, other, {"place": _op_place(o)})
	_chron_grieve(other, by, "joint_broken", {"place": _op_place(o)})
	if by == PLAYER_TOWN or other == PLAYER_TOWN:
		log_event("Joint attack on %s %s by %s: trust with %s falls" % [_op_place(o), why, _them_name(by), _them_name(other)])
	if other != PLAYER_TOWN:
		_lord_say(other, "betrayed", {}, true)
	# Legs still waiting go home.
	for k: String in o["legs"]:
		var ar: Army = army(int(o["legs"][k]["army"]))
		if ar != null and not bool(o["legs"][k]["departed"]) and ar.engagement_id < 0 and ar.location() != ar.origin \
				and order_block_reason(ar.id, Army.Order.RETURN) == "":
			issue_order(ar.id, Army.Order.RETURN)
	joint_op_changed.emit(o)


## Garrison + wall-defender power x wall bonus at `s` (joint-op telemetry).
func _site_defence(s: Town) -> float:
	var u: Dictionary = s.units.duplicate()
	for w: Army in stationed_defenders(s.id, "", false):
		Town.add_units(u, w.units)
	return AiController.power(u) * AiController.wall_mult(s.level("wall"))


func _op_place(o: Dictionary) -> String:
	var s: Town = site(String(o["target"]))
	return s.display_name if s != null else String(o["target"])


func _ops_step() -> void:
	var radius: float = float(Defs.mil("engagement_radius"))
	for o: Dictionary in ops.open_ops():
		var s: Town = site(String(o["target"]))
		if s == null:
			o["state"] = "failed"
			ops.bump("joint_failed")
			continue
		if s.owner == String(o["a"]) or s.owner == String(o["b"]):
			_finish_op(o, true)
			continue
		var all_arrived: bool = true
		var any_fighting: bool = false
		for k: String in o["legs"]:
			var leg: Dictionary = o["legs"][k]
			var ar: Army = army(int(leg["army"]))
			if ar == null or not armies.has(ar) or ar.owner != k:
				if not bool(leg["departed"]):
					if bool(leg.get("fought", false)) or towns_held(k) == 0:
						# Beaten on the way: nobody broke a promise.
						o["state"] = "failed"
						ops.bump("joint_failed")
						ops.bump("fail:army lost")
						joint_op_changed.emit(o)
					else:
						ops.bump("gone:%s" % k)
						_break_op(o, k, "abandoned")
					break
				if float(leg["arrived_at"]) < 0.0:
					leg["arrived_at"] = clock
				continue
			if ar.engagement_id >= 0:
				any_fighting = true
				leg["fought"] = true
			if not bool(leg["departed"]):
				if not bool(leg["staged"]) and clock >= float(o["launch_at"]):
					leg["staged"] = true
					var stage: String = String(leg["stage"])
					if ar.location() != stage and order_block_reason(ar.id, Army.Order.HALT, stage) == "":
						issue_order(ar.id, Army.Order.HALT, stage)
				elif bool(leg["staged"]) and ar.order != Army.Order.HALT and ar.engagement_id < 0 \
						and ar.state != Army.State.IDLE and not bool(leg.get("fought", false)):
					# Ordered away from the plan by its lord.
					ops.bump("reorder:%s" % Army.ORDER_NAMES[ar.order])
					_break_op(o, k, "abandoned")
					break
				# Self-correcting departure: leave once the live ETA reaches the
				# shared arrival time (reform pauses and stances included).
				var due: bool = clock >= float(leg["depart"]) or (bool(leg["staged"]) and ar.state != Army.State.MARCHING \
					and clock + _travel(ar, String(o["target"])) >= float(o["arrive_at"]))
				if due and ar.engagement_id < 0:
					march_cost_mult = AllianceOps.c("joint_ops", "march_cost_mult", 0.5)
					var leg_order: int = Army.Order.RAID if String(o.get("mode", "attack")) == "raid" else Army.Order.ATTACK
					var why: String = order_block_reason(ar.id, leg_order, String(o["target"]))
					var went: bool = why == "" and issue_order(ar.id, leg_order, String(o["target"]))
					march_cost_mult = 1.0
					if went:
						leg["departed"] = true
						leg["power"] = AiController.power(ar.units)
						leg["size"] = ar.size()
						if not o.has("def_power"):
							o["def_power"] = _site_defence(s)
							o["wall"] = s.level("wall")
						o["state"] = "marching"
					elif s.owner != String(o["target_owner"]) or (s.owner != "neutral" and at_peace(k, s.owner)):
						# The target changed hands or made peace: no one's fault.
						o["state"] = "failed"
						ops.bump("joint_failed")
						ops.bump("fail:" + why)
						joint_op_changed.emit(o)
						break
					elif clock > float(leg["depart"]) + AllianceOps.c("joint_ops", "max_wait_s", 240.0):
						ops.bump("march:" + why)
						_break_op(o, k, "could not march")
						break
				all_arrived = false
				continue
			if float(leg["arrived_at"]) < 0.0:
				var p: Vector3 = ar.position(roads)
				var tp: Vector3 = roads.position_of(String(o["target"]))
				if ar.engagement_id >= 0 or ar.location() == String(o["target"]) \
						or Vector2(p.x, p.z).distance_to(Vector2(tp.x, tp.z)) <= radius:
					leg["arrived_at"] = clock
				elif ar.mode == Army.Mode.RETURN:
					leg["arrived_at"] = clock
			# Round 8 fix: reaching the ring is not the end of the attack. A leg
			# is done once it has fought and turned home (or is gone); until
			# then the op stays open so the siege it starts is credited.
			var standing: bool = ar.state == Army.State.IDLE or ar.state == Army.State.HALTED or ar.state == Army.State.DEPLOYED
			# Round 9: a joint-raid leg is busy until it turns home with its loot.
			if String(o.get("mode", "attack")) == "raid" and ar.mode == Army.Mode.RAID:
				standing = false
			# Issue #212: a leg in a siege camp is still attacking.
			if not camp_of_army(ar.id).is_empty():
				standing = false
			if not AllianceOps.leg_done(ar.mode == Army.Mode.RETURN, ar.engagement_id >= 0, standing):
				all_arrived = false
		if not AllianceOps.is_open(o):
			continue
		if all_arrived and not any_fighting and siege_at(String(o["target"])) == null:
			_finish_op(o, AllianceOps.op_won(o, s.owner))
		elif clock > float(o["arrive_at"]) + AllianceOps.c("joint_ops", "timeout_s", 300.0) and not invested(String(o["target"])):
			_finish_op(o, AllianceOps.op_won(o, s.owner))


## Round 8 fix: units that hold a won capture ring for `lead`: its own
## survivors plus those of allied attackers still in the siege (the ring
## counts them all, so a joint attack of two small legs can take a town;
## the lead's owner gets it and its allies march home).
func _capture_holders(e: Engagement, lead: Army) -> Dictionary:
	var out: Dictionary = lead.units.duplicate()
	for a: Army in e.sides[BattleSim.ATTACKER]:
		if a == lead or not armies.has(a) or a.engagement_id >= 0 or a.mode == Army.Mode.RETURN:
			continue
		if a.owner == lead.owner or diplomacy.allied(a.owner, lead.owner):
			Town.add_units(out, a.units)
	return out


## A siege ended: joint ops whose legs fought in it remember the outcome
## and how many of their legs were in the same fight.
func _ops_note_siege(e: Engagement, attacker_won: bool, captured: bool) -> void:
	for o: Dictionary in ops.open_ops():
		if String(o["target"]) != e.site_id:
			continue
		var in_fight: int = 0
		for k: String in o["legs"]:
			if _engaged_ids(e).has(int(o["legs"][k]["army"])):
				in_fight += 1
		if in_fight == 0:
			continue
		o["sieges"] = int(o.get("sieges", 0)) + 1
		o["legs_together"] = maxi(int(o.get("legs_together", 0)), in_fight)
		if attacker_won:
			o["siege_won"] = true
		if captured:
			o["captured"] = true


## Round 9: a joint-raid leg burned a field at the target.
func _ops_note_raid(a: Army, t: Town) -> void:
	var o: Dictionary = ops.op_of_army(a.id)
	if not o.is_empty() and String(o.get("mode", "attack")) == "raid" and String(o["target"]) == t.id:
		o["raided"] = int(o.get("raided", 0)) + 1


func _engaged_ids(e: Engagement) -> Array[int]:
	var out: Array[int] = []
	for side: Array in e.sides:
		for a: Army in side:
			out.append(a.id)
	return out


func _finish_op(o: Dictionary, won: bool) -> void:
	var departed: int = 0
	for k: String in o["legs"]:
		if bool(o["legs"][k]["departed"]):
			departed += 1
			if float(o["legs"][k]["arrived_at"]) < 0.0:
				o["legs"][k]["arrived_at"] = clock
	if departed == 0:
		o["state"] = "failed"
		ops.bump("joint_failed")
		joint_op_changed.emit(o)
		return
	o["state"] = "done"
	o["won"] = won
	for k: String in o["legs"]:
		ops.bump("leg:%s" % ("late" if float(o["legs"][k]["arrived_at"]) > float(o["arrive_at"]) + 15.0 else "early" if float(o["legs"][k]["arrived_at"]) < float(o["arrive_at"]) - 15.0 else "on_time"))
	ops.bump("joint_executed")
	if String(o["a"]) == PLAYER_TOWN or String(o["b"]) == PLAYER_TOWN:
		ops.bump("joint_player_joined")
	var sp: float = AllianceOps.spread(o)
	o["spread"] = sp
	if sp >= 0.0:
		ops.bump("joint_spread_sum", roundi(sp))
		ops.stats["joint_spread_max"] = maxi(int(ops.stats.get("joint_spread_max", 0)), roundi(sp))
	if won:
		ops.bump("joint_won")
	ops.note_finished(o)
	diplomacy.change(String(o["a"]), String(o["b"]), int(AllianceOps.c("joint_ops", "keep_relation", 8)))
	if String(o["a"]) == PLAYER_TOWN or String(o["b"]) == PLAYER_TOWN:
		log_event("Joint attack on %s %s (arrivals %ds apart)" % [_op_place(o), "won" if won else "ended", maxi(roundi(sp), 0)])
	joint_op_changed.emit(o)


## The player answers an AI ally's joint-attack card.
func _answer_joint_card(p: Dictionary, answer: String) -> Dictionary:
	var from: String = String(p["from"])
	var terms: Dictionary = p["terms"]
	var target: String = String(terms.get("target", ""))
	if answer != "accept":
		diplomacy.change(from, PLAYER_TOWN, int(AllianceOps.c("joint_ops", "refuse_relation", -3)))
		var theirs: Army = army(int(terms.get("army", -1)))
		if theirs != null and theirs.disband_on_return and theirs.location() == theirs.origin:
			disband_army(theirs.id)
		ops.bump("joint_refused")
		return {"ok": true, "text": "Declined the joint attack"}
	var block: String = joint_block_reason(from, PLAYER_TOWN, target)
	var ally_army: Army = army(int(terms.get("army", -1)))
	if ally_army == null or ally_army.owner != from:
		ally_army = _op_army(from, -1, true)
	var mine: Army = _op_army(PLAYER_TOWN)
	if block == "" and mine == null:
		block = "You need a free army of %d+ units" % int(AllianceOps.c("joint_ops", "min_units", 4))
	if block == "" and ally_army == null:
		block = "%s has no army left" % owner_name(from)
	if block != "":
		return {"ok": false, "text": block}
	var o: Dictionary = _start_joint_op(from, PLAYER_TOWN, target, maxf(clock, float(terms.get("launch_at", clock))), ally_army, mine,
		String(terms.get("mode", "attack")))
	if o.is_empty():
		return {"ok": false, "text": "No road to the target"}
	_lord_say(from, "thanks", {}, true)
	return {"ok": true, "text": "Joint attack on %s with %s: %s arrives at %s" % [_op_place(o), owner_name(from),
		mine.name, format_clock(float(o["arrive_at"]))]}


## AI lords ask an ally (another AI or the player) to attack together.
func _ai_joint_step() -> void:
	if clock < AllianceOps.c("joint_ops", "first_s", 300.0):
		return
	for me: String in _arc_ai_owners():
		if clock < float(ops.next_joint.get(me, 0.0)):
			continue
		ops.next_joint[me] = clock + AllianceOps.c("joint_ops", "every_s", 150.0) * (0.75 + treaties.rng.randf() * 0.5)
		if threatened(me) or near_victory(me):
			continue
		for ally: String in diplomacy.allies_of(me):
			if ops.has_open_between(me, ally) or towns_held(ally) == 0:
				continue
			# Only ask when the ally looks able to come.
			if not _is_human(ally) and _op_army(ally) == null and _op_spare_units(ally).is_empty():
				continue
			var plan: Dictionary = joint_plan(me, ally)
			if plan.is_empty():
				continue
			propose_joint_attack(me, ally, String(plan["target"]), -1.0, -1, String(plan["mode"]))
			break


## Round 8: the power both allies could bring (a free army or a garrison
## share each) over the defence of `target`.
func _joint_strength(a: String, b: String, target: String, raid: bool = false) -> float:
	return _op_ratio(a, target, _op_army(a), raid) + _op_ratio(b, target, _op_army(b), raid)


## Round 9: what allies `a` and `b` would do together now: {"target", "mode"}
## ("attack" when both legs can break the best site, else "raid" on the
## rival lord's nearest town when they can beat its garrison in the
## fields), or {} (counted as skip:too weak).
func joint_plan(a: String, b: String) -> Dictionary:
	var target: String = _joint_site(a, b)
	if target != "" and joint_block_reason(a, b, target) == "" \
			and _joint_strength(a, b, target) >= AllianceOps.c("joint_ops", "propose_ratio", 0.0):
		return {"target": target, "mode": "attack"}
	if AllianceOps.c("joint_ops", "raids", 0.0) > 0.0:
		var rt: String = _joint_raid_site(a, b)
		if rt != "" and joint_block_reason(a, b, rt) == "" \
				and _joint_strength(a, b, rt, true) >= AllianceOps.c("joint_ops", "raid_propose_ratio", 1.0):
			return {"target": rt, "mode": "raid"}
	if target != "":
		ops.bump("skip:too weak")
	return {}


## Round 9: the rival lord's town closest to `a` (a joint raid target).
func _joint_raid_site(a: String, b: String) -> String:
	var lord: String = _joint_lord(a, b)
	var home: Town = _first_town_of(a)
	if lord == "" or home == null:
		return ""
	var best: String = ""
	var best_d: float = INF
	for s: Town in _arc_sites():
		if s.owner != lord or s.is_fort:
			continue
		var d: float = roads.path_length(roads.shortest_path(home.id, s.id))
		if d < best_d:
			best_d = d
			best = s.id
	return best


## The lord two allies would turn on together: the crown leader / worst
## grudge, else any lord at war with both ("" = none).
func _joint_lord(a: String, b: String) -> String:
	var lord: String = _joint_target(a, b)
	if lord == "" or diplomacy.allied(lord, a) or diplomacy.allied(lord, b) or at_peace(a, lord) or at_peace(b, lord):
		lord = ""
		for o: String in lords():
			if o != a and o != b and towns_held(o) > 0 and not at_peace(a, o) and not at_peace(b, o):
				lord = o
				break
	return lord


## The site two allies would best attack together: a site of the crown
## leader / worst grudge. Round 8: the weakest-held one (defence x wall,
## plus a distance term), not simply the closest.
func _joint_site(a: String, b: String) -> String:
	var lord: String = _joint_lord(a, b)
	if lord == "":
		return ""
	var home: Town = _first_town_of(a)
	var best: String = ""
	var best_d: float = INF
	var per_m: float = AllianceOps.c("joint_ops", "target_distance_w", 0.0)
	# Round 8: allies don't wipe a lord off the map (its last town) unless
	# it threatens the crown; they go for its other sites, else a neutral fort.
	var spare: bool = AllianceOps.c("joint_ops", "spare_last_town", 0.0) > 0.0 and not near_victory(lord) \
		and crowns_of(lord) - maxi(crowns_of(a), crowns_of(b)) < int(AllianceOps.c("joint_ops", "last_town_lead", 99.0))
	for pass_owner: String in [lord, "neutral"]:
		for s: Town in _arc_sites():
			if s.owner != pass_owner or (pass_owner == "neutral" and not s.is_fort):
				continue
			if spare and pass_owner == lord and not s.is_fort and _towns_of_kind(lord) <= 1:
				continue
			var d: float = roads.path_length(roads.shortest_path(home.id, s.id)) if home != null else 0.0
			var score: float = d * maxf(per_m, 0.0001) + (_site_defence(s) if per_m > 0.0 else 0.0)
			if score < best_d:
				best_d = score
				best = s.id
		if best != "" or not spare:
			break
	return best


## Non-fort towns `owner` holds.
func _towns_of_kind(owner: String) -> int:
	var n: int = 0
	for s: Town in _arc_sites():
		if s.owner == owner and not s.is_fort:
			n += 1
	return n


# --- aid and defence ---

## `town_id`'s owner is warned of attacker `a`: its allies are told, and the
## victim asks them for aid (AI victims; the player asks with request_aid).
func _aid_on_warned(a: Army, town_id: String) -> void:
	if not arc_enabled or a == null:
		return
	var t: Town = site(town_id)
	if t == null or t.owner == "neutral" or a.owner == t.owner:
		return
	for ally: String in diplomacy.allies_of(t.owner):
		if ally == a.owner:
			continue
		if ally == PLAYER_TOWN:
			ops.bump("ally_attack_alerts")
			log_event("Your ally %s is under attack at %s!" % [owner_name(t.owner), t.display_name])
			_lord_say(t.owner, "plea", {"place": t.display_name}, true)
			ally_under_attack.emit(t.owner, town_id, a.id)
		if t.owner != PLAYER_TOWN and ai_enabled:
			request_aid(t.owner, ally, town_id, a.id)
	if t.owner == PLAYER_TOWN and _player_is_ai() and ai_enabled:
		for ally: String in diplomacy.allies_of(PLAYER_TOWN):
			request_aid(PLAYER_TOWN, ally, town_id, a.id)


## "" when `from` may ask `to` for aid at `town_id`.
func aid_block_reason(from: String, to: String, town_id: String = "") -> String:
	if not diplomacy.allied(from, to):
		return "Only allies send aid"
	if towns_held(from) == 0 or towns_held(to) == 0:
		return "%s has fallen" % owner_name(from if towns_held(from) == 0 else to)
	var key: String = "%s|%s" % [from, to]
	if clock < float(ops.aid_cooldown.get(key, -1000.0)) + AllianceOps.c("aid", "cooldown_s", 90.0):
		return "You asked %s recently" % owner_name(to)
	if town_id != "" and site(town_id) == null:
		return "No such town"
	if not threatened(from) and town_id == "":
		return "You are not under attack"
	return ""


## The first of `owner`'s sites an enemy marches on, or "".
func _attacked_site(owner: String) -> String:
	for w: Army in warnings_for(owner):
		var d: Dictionary = warnings.get(w.id, {})
		var tid: String = String(d.get("town", w.order_target))
		if site(tid) != null and site(tid).owner == owner:
			return tid
	return ""


## `from` asks its ally `to` for aid at `town_id` (default: its attacked town).
## AI allies answer now: {"answer": army|gold|grain|refuse|pending, "reason"}.
func request_aid(from: String, to: String, town_id: String = "", attacker_id: int = -1) -> Dictionary:
	var _cmd_guard: RefCounted = _record_command("request_aid", [from, to, town_id, attacker_id])
	if town_id == "":
		town_id = _attacked_site(from)
	var block: String = aid_block_reason(from, to, town_id)
	if block != "":
		return {"answer": "refuse", "reason": block, "blocked": true}
	if town_id == "":
		town_id = _first_town_of(from).id
	ops.aid_cooldown["%s|%s" % [from, to]] = clock
	ops.bump("aid_requests")
	if from == PLAYER_TOWN:
		ops.bump("aid_player_requested")
	if _is_human(to):
		ops.bump("aid_to_player")
		var r: Dictionary = ops.add_aid_request(from, to, town_id, attacker_id, clock)
		var text: String = "%s begs your aid at %s" % [owner_name(from), site(town_id).display_name]
		var p: Dictionary = treaties.add_proposal("aid", from, to, {"town": town_id, "request": int(r["id"])}, clock, text)
		p["expires"] = float(r["expires"])
		_lord_say(from, "plea", {"place": site(town_id).display_name}, true)
		log_event(text)
		aid_requested.emit(r)
		proposal_received.emit(p)
		treaties_changed.emit()
		return {"answer": "pending", "reason": "Waiting for your answer"}
	var v: Dictionary = _judge_aid(to, from, town_id, attacker_id)
	var answer: String = String(v["answer"])
	if answer == "army" and not _send_aid(to, from, town_id, answer):
		# No army could march after all: fall back to gold / grain.
		answer = "gold" if Treasury.gold(_first_town_of(to)) >= int(AllianceOps.c("aid", "gold", 40.0)) * 2 else "refuse"
		v["reason"] = "I can't spare soldiers, take this gold" if answer == "gold" else "I have nothing to send"
	if answer != "refuse" and answer != "army" and not _send_aid(to, from, town_id, answer):
		answer = "refuse"
		v["reason"] = "I have nothing to send"
	if answer == "refuse":
		ops.bump("aid_why:" + String(v["reason"]))
	_note_aid_answer(to, from, answer)
	if from == PLAYER_TOWN:
		if answer == "refuse":
			_lord_say(to, "refuse", {}, true)
		else:
			_lord_say(to, "aid", {"place": site(town_id).display_name}, true)
		log_event("%s %s (%s)" % [owner_name(to), {"army": "sends an army to help", "gold": "sends gold",
			"grain": "sends grain", "refuse": "refuses aid"}[answer], String(v["reason"])])
	return {"answer": answer, "reason": String(v["reason"])}


func _judge_aid(me: String, from: String, town_id: String, attacker_id: int) -> Dictionary:
	var home: Town = _first_town_of(me)
	var att: Army = army(attacker_id)
	var att_pow: float = AiController.power(att.units) if att != null else 10.0
	var free: Army = _op_army(me)
	var my_pow: float = (AiController.power(home.units) if home != null else 0.0) + (AiController.power(free.units) if free != null else 0.0)
	var ctx: Dictionary = {"relation": diplomacy.relation(me, from), "threatened": threatened(me),
		"ratio": my_pow / maxf(att_pow, 1.0),
		"gold": Treasury.gold(home) if home != null else 0, "grain": float(home.stock.get("grain", 0.0)) if home != null else 0.0,
		"betrayed_me": treaties.betrayals_by(from, me), "roll": treaties.rng.randf()}
	return AllianceOps.judge_aid(ctx)


func _note_aid_answer(by: String, to: String, answer: String) -> void:
	ops.note_aid(by, to, answer, clock)
	match answer:
		"army":
			ops.bump("aid_army")
			_life_rep(by, "answered_aid")
		"gold", "grain":
			ops.bump("aid_gold")
		"ignore":
			ops.bump("aid_ignored")
			_life_rep(by, "ignored_aid")
		_:
			ops.bump("aid_refused")
	var rel: int = int(AllianceOps.c("aid", "answer_relation", 10)) if answer in ["army", "gold", "grain"] \
		else int(AllianceOps.c("aid", "ignore_relation", -10)) if answer == "ignore" \
		else int(AllianceOps.c("aid", "refuse_relation", -4))
	diplomacy.change(by, to, rel)
	diplomacy_changed.emit()


## `by` sends `kind` aid (army / gold / grain) to `to` at `town_id`.
func _send_aid(by: String, to: String, town_id: String, kind: String) -> bool:
	var home: Town = _first_town_of(by)
	var dest: Town = _first_town_of(to)
	if home == null or dest == null:
		return false
	match kind:
		"gold":
			if invested(dest.id) or invested(town_id):
				return false
			return gift(home.id, to, "gold", AllianceOps.c("aid", "gold", 40.0))
		"grain":
			if invested(dest.id) or invested(town_id):
				return false
			return gift(home.id, to, "grain", AllianceOps.c("aid", "grain", 60.0))
		"army":
			# Round 8: a free field army goes first (AI lords too), else a
			# share of the garrison.
			var ar: Army = _op_army(by)
			if ar == null:
				var share: float = AllianceOps.c("aid", "share", 0.5)
				var units: Dictionary = {}
				for u: String in home.units:
					var n: int = int(floor(int(home.units[u]) * share))
					if n > 0:
						units[u] = n
				if Town.count_units(units) < int(AllianceOps.c("aid", "min_units", 3)):
					return false
				ar = create_army(home.id, units)
				if ar == null:
					return false
				if not _is_human(by):
					ar.disband_on_return = true
			if order_block_reason(ar.id, Army.Order.DEFEND_WALLS, town_id) != "" \
					or not issue_order(ar.id, Army.Order.DEFEND_WALLS, town_id):
				if ar.disband_on_return:
					disband_army(ar.id)
				return false
			treaties.bump("defence_joins")
			log_event("%s marches to defend %s (aid)" % [owner_name(by), site(town_id).display_name])
			return true
	return false


## The player answers an ally's aid card: send an army (else gold, else grain).
func _answer_aid_card(p: Dictionary, answer: String) -> Dictionary:
	var from: String = String(p["from"])
	var town_id: String = String((p["terms"] as Dictionary).get("town", ""))
	ops.aid_requests.erase(ops.aid_request(int((p["terms"] as Dictionary).get("request", -1))))
	if answer == "accept" and towns_held(from) == 0:
		# Issue #221: the plea outlived the lord who made it.
		return {"ok": false, "text": "%s has fallen; there is no one left to aid" % owner_name(from)}
	if answer != "accept":
		_note_aid_answer(PLAYER_TOWN, from, "refuse")
		return {"ok": true, "text": "You refuse %s's plea" % owner_name(from)}
	for kind: String in ["army", "gold", "grain"]:
		if _send_aid(PLAYER_TOWN, from, town_id, kind):
			_note_aid_answer(PLAYER_TOWN, from, kind)
			ops.bump("aid_player_answered")
			_lord_say(from, "thanks", {}, true)
			return {"ok": true, "text": "You send %s to %s" % ["an army" if kind == "army" else kind, owner_name(from)]}
	return {"ok": false, "text": "Nothing to send: no free army, %d gold or %d grain" % [
		int(AllianceOps.c("aid", "gold", 40.0)), int(AllianceOps.c("aid", "grain", 60.0))]}


## Card answers for issue #191 kinds ("joint_op", "aid"); {} for treaties.
func _answer_ops_card(p: Dictionary, answer: String) -> Dictionary:
	match String(p["kind"]):
		"joint_op":
			return _answer_joint_card(p, answer)
		"aid":
			return _answer_aid_card(p, answer)
	return {}


## Expired joint / aid cards: an ignored plea costs trust and honour.
func _ops_expire_card(p: Dictionary) -> void:
	match String(p["kind"]):
		"aid":
			ops.aid_requests.erase(ops.aid_request(int((p["terms"] as Dictionary).get("request", -1))))
			_note_aid_answer(PLAYER_TOWN, String(p["from"]), "ignore")
			log_event("You ignored %s's plea for aid (trust and honour fall)" % owner_name(String(p["from"])))
		"joint_op":
			diplomacy.change(String(p["from"]), PLAYER_TOWN, int(AllianceOps.c("joint_ops", "refuse_relation", -3)))
			ops.bump("joint_refused")


# --- always-assigned troops and army transfers ---

## True when `owner`'s trained units must always be in an army (the human
## player; AI lords keep a garrison pool their controllers form armies from).
func always_assigned(owner: String) -> bool:
	return _is_human(owner) and not stress_test and not allow_loose_units


## Test hook: turns the always-assigned rule off (legacy garrison tests).
var allow_loose_units: bool = false


## Units a new army can be formed from: the garrison, plus (always-assigned
## owners) the units of armies standing idle in the town.
func _formable_units(t: Town) -> Dictionary:
	var pool: Dictionary = t.units.duplicate()
	if always_assigned(t.owner):
		for a: Army in _home_pool_armies(t):
			Town.add_units(pool, a.units)
	return pool


func _home_pool_armies(t: Town) -> Array[Army]:
	var out: Array[Army] = []
	for a: Army in armies_of_town(t.id):
		if _can_join_army_now(a, t.id) and a.state == Army.State.IDLE and ops.op_of_army(a.id).is_empty():
			out.append(a)
	# Take from the newest first so the home army keeps its core.
	out.reverse()
	return out


## Moves the units `picked` needs (beyond the garrison) out of idle home
## armies back into the garrison, so a new army can be formed from them.
func _pull_home_units(t: Town, picked: Dictionary) -> void:
	if not always_assigned(t.owner):
		return
	for u: String in picked:
		var need: int = int(picked[u]) - int(t.units.get(u, 0))
		for a: Army in _home_pool_armies(t):
			if need <= 0:
				break
			var take: int = mini(need, int(a.units.get(u, 0)))
			if take <= 0:
				continue
			Town.add_units(a.units, {u: take}, -1)
			a.units = _clean_units(a.units)
			Town.add_units(t.away, {u: take}, -1)
			Town.add_units(t.units, {u: take})
			need -= take
			if a.size() <= 0:
				if a.commander != null:
					a.commander.army_id = -1
					a.commander = null
				_remove_army(a)
			else:
				a.speed = Army.march_speed(a.units)


## The rally army of `town_id` (new recruits join it), or null.
func rally_army(town_id: String) -> Army:
	var t: Town = town(town_id)
	if t == null or t.rally_army < 0:
		return null
	var a: Army = army(t.rally_army)
	if a == null or not armies.has(a) or a.owner != t.owner or a.origin != town_id:
		return null
	return a


func set_rally_army(town_id: String, army_id: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("set_rally_army", [town_id, army_id])
	var t: Town = town(town_id)
	if t == null:
		return false
	if army_id < 0:
		t.rally_army = -1
		armies_changed.emit()
		return true
	var a: Army = army(army_id)
	if a == null or a.owner != t.owner or a.origin != town_id or a.name == "":
		return false
	t.rally_army = army_id
	t.train_spawn_to = str(army_id)
	armies_changed.emit()
	return true


## The town's home army: its oldest formed army standing in town, created
## ("Home Guard") when there is none and the cap allows.
func home_army(town_id: String, create: bool = true) -> Army:
	var t: Town = town(town_id)
	if t == null:
		return null
	for a: Army in armies_of_town(town_id):
		if a.location() == town_id and a.state != Army.State.MARCHING and a.engagement_id < 0:
			return a
	if not create or t.units.is_empty() or army_cap_reason(town_id) != "":
		return null
	var na: Army = create_army(town_id, t.units.duplicate())
	return na


## Moves loose garrison units of an always-assigned town into its rally army
## (when home) or home army, else walks them to the rally army. Returns the
## number moved.
func assign_loose_units(t: Town) -> int:
	if t == null or not always_assigned(t.owner) or t.units.is_empty():
		return 0
	var loose: Dictionary = _clean_units(t.units)
	var n: int = Town.count_units(loose)
	if n <= 0:
		t.units = {}
		return 0
	var dest: Army = rally_army(t.id)
	if dest != null and not _can_join_army_now(dest, t.id):
		dest = null
	if dest == null:
		dest = home_army(t.id, false)
	if dest == null:
		dest = home_army(t.id, true)
		if dest != null:
			return n
	if dest != null and _can_join_army_now(dest, t.id):
		Town.add_units(t.units, loose, -1)
		Town.add_units(t.away, loose)
		dest.dilute_veterancy(dest.size(), n)
		Town.add_units(dest.units, loose)
		dest.speed = Army.march_speed(dest.units)
		dest.peak_size = maxi(dest.peak_size, dest.size())
		armies_changed.emit()
		return n
	# Every army is out and the cap is full: walk to the rally / oldest army.
	var far: Army = rally_army(t.id)
	if far == null:
		var formed: Array[Army] = armies_of_town(t.id)
		far = formed[0] if not formed.is_empty() else null
	if far == null:
		return 0
	Town.add_units(t.units, loose, -1)
	_spawn_walker(t, far, loose)
	armies_changed.emit()
	return n


## Units of always-assigned owners that sit in no army (should be 0).
func unassigned_units(owner: String = PLAYER_TOWN) -> int:
	var n: int = 0
	for id: String in town_order:
		var t: Town = towns[id]
		if t.owner == owner:
			n += Town.count_units(_clean_units(t.units))
	return n


func _assign_step() -> void:
	for id: String in town_order:
		var t: Town = towns[id]
		if always_assigned(t.owner) and not t.units.is_empty() and siege_at(id) == null:
			assign_loose_units(t)


## "" when `count` of `unit` can move from army `src_id` to `dst_id`.
func transfer_block_reason(src_id: int, dst_id: int, unit: String = "", count: int = 1) -> String:
	var src: Army = army(src_id)
	var dst: Army = army(dst_id)
	if src == null or dst == null or src == dst:
		return "Pick two armies"
	if src.owner != dst.owner:
		return "Not your army"
	if src.origin != dst.origin:
		return "Armies of different towns"
	if src.engagement_id >= 0 or dst.engagement_id >= 0:
		return "In battle"
	if not co_located(src, dst):
		return "Armies must stand at the same place"
	if unit != "" and (count <= 0 or count > int(src.units.get(unit, 0))):
		return "Not enough units"
	return ""


## Moves `units` from army `src_id` to `dst_id` (same place). An emptied
## source army merges away. Returns true on success.
func transfer_units(src_id: int, dst_id: int, p_units: Dictionary) -> bool:
	var _cmd_guard: RefCounted = _record_command("transfer_units", [src_id, dst_id, p_units])
	var picked: Dictionary = _clean_units(p_units)
	if picked.is_empty():
		return false
	for u: String in picked:
		if transfer_block_reason(src_id, dst_id, u, int(picked[u])) != "":
			return false
	var src: Army = army(src_id)
	var dst: Army = army(dst_id)
	if Town.count_units(picked) >= src.size():
		return merge_armies(src_id, dst_id) and _after_transfer(dst)
	dst.veterancy = Commander.vet_merge(dst.veterancy, dst.size(), src.veterancy, Town.count_units(picked))
	Town.add_units(src.units, picked, -1)
	src.units = _clean_units(src.units)
	Town.add_units(dst.units, picked)
	for a: Army in [src, dst]:
		a.speed = Army.march_speed(a.units)
		a.peak_size = maxi(a.peak_size, a.size())
	return _after_transfer(dst)


func _after_transfer(dst: Army) -> bool:
	var t: Town = town(dst.origin)
	if t != null and t.rally_army >= 0 and army(t.rally_army) == null:
		t.rally_army = dst.id
	armies_changed.emit()
	return true


## Split half of every stack (at least one unit stays) into a new army.
func split_half(army_id: int) -> Army:
	var _cmd_guard: RefCounted = _record_command("split_half", [army_id])
	var a: Army = army(army_id)
	if a == null:
		return null
	var half: Dictionary = {}
	for u: String in a.units:
		var n: int = int(a.units[u]) / 2
		if n > 0:
			half[u] = n
	var out: Army = split_army(army_id, half)
	if out != null:
		armies_changed.emit()
	return out


## Formed armies of `owner` standing with army `army_id` (transfer targets).
func transfer_partners(army_id: int) -> Array[Army]:
	var out: Array[Army] = []
	var a: Army = army(army_id)
	if a == null:
		return out
	for b: Army in armies_of(a.owner):
		if b != a and b.name != "" and transfer_block_reason(a.id, b.id) == "":
			out.append(b)
	return out


# --- The Road to the Crown --------------------------------------------------

func start_campaign(mission_id: String, skip_story: bool = false) -> bool:
	var mission: Dictionary = Campaign.mission(mission_id)
	if mission.is_empty():
		return false
	guided_match = false
	stress_test = false
	loaded_from_save = false
	arc_enabled = true
	new_game(int(mission["seed"]), String(mission["difficulty"]), (mission["rivals"] as Dictionary).size(),
		String(mission["style"]), String(mission["size"]), mission_id, skip_story)
	set_speed(SPEEDS[0])
	paused = false
	return true


func restart_match() -> void:
	if campaign.active():
		start_campaign(campaign.mission_id, campaign.story_skipped)
	else:
		new_game(match_seed, difficulty, ai_count, map_style, map_size)
		paused = false


func campaign_build_allowed(t: Town, building: String) -> bool:
	return t.owner != PLAYER_TOWN or campaign.allows(Campaign.building_feature(building))


func _campaign_facts() -> Dictionary:
	var buildings: Dictionary = {}
	var mission: Dictionary = campaign.definition()
	var held_forts: int = 0
	for id: String in forts:
		if site(id).owner == PLAYER_TOWN:
			held_forts += 1
	var goals: Array = (mission.get("goals", []) as Array) + (mission.get("bonus", []) as Array)
	for goal: Dictionary in goals:
		if goal["type"] == "building":
			var id: String = goal["building"]
			for town_id: String in town_order:
				var t: Town = town(town_id)
				if t.owner == PLAYER_TOWN:
					buildings[id] = maxi(int(buildings.get(id, 0)), t.level(id))
	return {"building": buildings, "bank_sold": campaign.bank_sold, "trained": stats["units_trained"],
		"road_posts": campaign.road_posts.size(), "stance": campaign.stances_used,
		"raids_survived": campaign.raids_survived, "battle_wins": stats["battles_won"],
		"forts": held_forts, "alliance": diplomacy.allies_of(PLAYER_TOWN), "crowns": crowns_of(PLAYER_TOWN)}


func _campaign_say(beat: String) -> void:
	if campaign.story_skipped:
		return
	var mission: Dictionary = campaign.definition()
	var line: String = mission["story"].get(beat, "")
	if line != "":
		lord_message.emit(voice.speak(String(mission["lord"]), "campaign_" + beat, clock, line))


func _campaign_step() -> void:
	var out_of_time: bool = campaign.time_left(clock) == 0.0
	if match_over or (clock < campaign.check_at and not out_of_time):
		return
	campaign.check_at = clock + Campaign.CHECK_EVERY_S
	if towns_held(PLAYER_TOWN) == 0:
		_finish_campaign(false, "defeat")
		return
	var mission: Dictionary = campaign.definition()
	_campaign_raids(mission)
	var old_rows: Array[Dictionary] = campaign.rows.duplicate()
	var checked: Array[Dictionary] = campaign.update(_campaign_facts())
	if campaign.rows != old_rows:
		campaign_goals_changed.emit()
	for goal: Dictionary in checked:
		log_event("%s complete · %s" % ["Bonus" if goal["bonus"] else "Objective", goal["text"]])
		campaign_goal_completed.emit(goal)
	if campaign.won():
		_finish_campaign(true, "objectives")
	elif out_of_time:
		_finish_campaign(false, "time")
	elif campaign.allows("crowns") and crowns.target_winner(lords()) != "":
		_finish_campaign(false, "crowns")
	elif not campaign.mid_told:
		var mid_goal: String = String(mission.get("mid_goal", ""))
		if campaign.announced.has(mid_goal) or clock >= float(mission["mid_at_s"]):
			campaign.mid_told = true
			_campaign_say("mid")


func _campaign_raids(mission: Dictionary) -> void:
	var times: Array = mission.get("raid_times_s", [])
	var lord: String = String(mission.get("raid_owner", mission.get("lord", "warlord")))
	var wave_name: String = String(mission.get("raid_name", ""))
	while campaign.next_raid < times.size() and clock >= float(times[campaign.next_raid]):
		var a: Army = _spawn_raiding_host(PLAYER_TOWN, mission.get("raid_force", {}), lord, false, wave_name)
		if a == null:
			break
		campaign.raid_armies.append(a.id)
		campaign.next_raid += 1
		log_event("%s approaches %s" % [a.name, player_town().display_name if player_town() != null else "your town"])
	for id: int in campaign.raid_armies.duplicate():
		var raider: Army = army(id)
		if raider == null or raider.mode == Army.Mode.RETURN:
			campaign.raid_armies.erase(id)
			campaign.raids_survived += 1


func _finish_campaign(won: bool, reason: String) -> void:
	match_over = true
	paused = true
	match_winner = PLAYER_TOWN if won else (crown_leader() if reason == "crowns" else "")
	match_reason = reason
	_campaign_say("victory" if won else "defeat")
	if won:
		record_campaign_victory()
	match_finished.emit(match_winner, match_reason)
	match_ended.emit(won)


func record_campaign_victory() -> Error:
	if not campaign.active() or not match_over or match_winner != PLAYER_TOWN:
		return ERR_INVALID_PARAMETER
	return CampaignProgress.record(campaign.mission_id, campaign.stars())


# --- Issue #202: living trade roads ---------------------------------------------

func _is_ai_lord(owner: String) -> bool:
	return owner != PLAYER_TOWN or _player_is_ai()


func embargo_block_reason(by: String, against: String) -> String:
	if not campaign.allows("diplomacy"):
		return "Diplomacy unlocks in a later mission"
	if match_over:
		return "The match is over"
	return trade_roads.block_reason(by, against)


## `by` closes its land and its market to `against` for a while.
func declare_embargo(by: String, against: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("declare_embargo", [by, against])
	if embargo_block_reason(by, against) != "":
		return false
	trade_roads.declare(by, against, clock)
	diplomacy.change(by, against, int(TradeRoads.sub("embargo", "relation", -10)))
	rivalry.hurt_by(against, by, TradeRoads.sub("embargo", "grudge", 1.0))
	var mins: int = roundi(TradeRoads.sub("embargo", "duration_s", 360.0) / 60.0)
	if by == PLAYER_TOWN or against == PLAYER_TOWN:
		log_event("%s declares an embargo on %s (%d min): no trade, no caravans through %s land" % [
			_them_name(by).capitalize(), _them_name(against), mins, "your" if by == PLAYER_TOWN else _late_poss(by)])
	if against == PLAYER_TOWN:
		_trade_say(by, "embargo", "My roads are closed to your caravans, and my market to your gold. %d minutes, perhaps more." % mins)
	elif by == PLAYER_TOWN:
		_trade_say(against, "embargoed", "An embargo? You will regret strangling the roads, my lord.")
	embargo_changed.emit(by, against, true)
	diplomacy_changed.emit()
	if roads != null:
		roads.invalidate_routes("embargo")
	return true


func lift_embargo(by: String, against: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("lift_embargo", [by, against])
	if not trade_roads.lift(by, against):
		return false
	if by == PLAYER_TOWN or against == PLAYER_TOWN:
		log_event("%s lifts the embargo on %s" % [_them_name(by).capitalize(), _them_name(against)])
	embargo_changed.emit(by, against, false)
	if roads != null:
		roads.invalidate_routes("embargo")
	diplomacy_changed.emit()
	return true


## A lord-feed line from an AI lord about trade (ambushes, embargoes).
func _trade_say(owner: String, kind: String, text: String) -> void:
	if owner == PLAYER_TOWN or is_npc_faction(owner):
		return
	var m: Dictionary = voice.speak(owner, kind, clock, text)
	lord_message.emit(m)


## Called by TradeRoads after an ambush (taken = the cargo was lost).
func _on_caravan_ambush(c: Dictionary, by: String, place: String, taken: bool) -> void:
	var owner: String = String(c["owner"])
	var cargo: String = "%d %s" % [int(c["units"]), String(c["resource"])]
	var raider: String = owner_name(by) if by != "" else "raiders"
	if taken and not is_npc_faction(by):
		rivalry.hurt_by(owner, by, 0.5)
		diplomacy.change(owner, by, -3)
	if owner == PLAYER_TOWN:
		if taken:
			log_event("Caravan ambushed at %s: %s lost to %s" % [place, cargo, raider])
			_trade_say(by, "ambush", "Your caravan of %s made a fine prize at %s." % [cargo, place])
		else:
			log_event("Your escort beat off %s at %s; the caravan rolls on" % [raider, place])
	elif by == PLAYER_TOWN:
		if taken:
			log_event("Your raiders took %s's caravan at %s: +%s" % [owner_name(owner), place, cargo])
			_trade_say(owner, "robbed", "Thieves on my road at %s! I will remember this." % place)
		else:
			log_event("%s's escort beat off your raiders at %s" % [owner_name(owner), place])
	caravan_ambushed.emit(c, by, place, taken)
	resources_changed.emit(String(c["buyer"]))


## Caravans the viewer can see: its own, its allies', and those inside the
## road nodes it watches.
func visible_caravans(viewer: String = PLAYER_TOWN) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var nodes: Dictionary = _visible_road_nodes(viewer, intel_level(viewer))
	for c: Dictionary in trade_roads.caravans:
		var o: String = String(c["owner"])
		if o == viewer or String(c["seller_owner"]) == viewer or diplomacy.allied(viewer, o):
			out.append(c)
			continue
		var path: Array = c["path"]
		var i: int = int(c["edge"])
		if nodes.has(String(path[i])) or (i + 1 < path.size() and nodes.has(String(path[i + 1]))):
			out.append(c)
	return out


## Tooltip text for a caravan: goods, route, ETA, escort.
func caravan_text(c: Dictionary) -> String:
	var esc: Dictionary = c.get("escort", {})
	var esc_text: String = "none"
	if not esc.is_empty():
		var parts: PackedStringArray = []
		for u: String in esc:
			parts.append("%d %s" % [int(esc[u]), String(Defs.unit(u).get("name", u))])
		esc_text = ", ".join(parts)
	var buyer: Town = town(String(c["buyer"]))
	var seller: Town = town(String(c["seller"]))
	return "%s caravan: %d %s\nFrom %s to %s\nETA %ds · %s route\nEscort: %s" % [
		_them_name(String(c["owner"])).capitalize() if String(c["owner"]) != PLAYER_TOWN else "Your",
		int(c["units"]), String(c["resource"]),
		seller.display_name if seller != null else String(c["seller"]),
		buyer.display_name if buyer != null else String(c["buyer"]),
		roundi(trade_roads.eta(c)), String(c.get("pref", "safe")), esc_text]


# --- Issue #209: town mood, edicts and realm reputation ----------------------
# Bookkeeping lives in TownMood (scripts/sim/town_mood.gd); this section builds
# each town's mood context, pays edict costs, applies effects to Town and
# announces strikes and revolts. Tuning: data/edicts.json, GDD section 44.

## Edicts, moods or reputation changed (Edicts tab / town card refresh).
signal town_life_changed
## {"t", "kind" ("strike" / "calm" / "revolt" / "edict"), "owner", "town", "text"}.
signal town_life_event(event: Dictionary)

var town_life := TownMood.new()
var _life_acc: float = 0.0
## Seconds between mood updates (moods drift slowly; no need to run per tick).
const LIFE_EVERY_S := 1.0


func _life_reset() -> void:
	town_life = TownMood.new()
	town_life.reset(match_seed)
	_life_acc = 0.0
	for id: String in town_order:
		var t: Town = towns[id]
		t.life_mult = {}
		t.life_train = 1.0
		t.life_swap = 0.0


func _life_real_towns() -> Array[String]:
	var out: Array[String] = []
	for id: String in town_order:
		var t: Town = towns[id]
		if not t.is_fort and _late_real(t.owner):
			out.append(id)
	return out


## Mood inputs for a town (see TownMood.target).
func life_context(t: Town) -> Dictionary:
	var burned: int = 0
	for p: Dictionary in t.plots:
		if bool(p.get("burned", false)):
			burned += 1
	var plague: Dictionary = world_events.of_kind("plague") if world_events != null else {}
	var crisis: Dictionary = late_game.crisis if late_game != null else {}
	var pop_max: float = maxf(1.0, float((Defs.econ("population") as Dictionary).get("max", 50)))
	var fed: bool = Economy.food_share(t) >= 1.0
	return {
		"fed": fed,
		"hungry": not fed,
		"market": t.level("market"),
		"taxes": Economy.taxes(t),
		"crowd": float(t.population) / pop_max,
		"burned": burned,
		"plague": not plague.is_empty() and String(plague.get("town", "")) == t.id,
		"famine": String(crisis.get("kind", "")) == "famine",
		"crisis_home": String(crisis.get("kind", "")) in ["revolt", "invasion"] and String(crisis.get("town", "")) == t.id,
	}


func _life_step(dt: float) -> void:
	_life_acc += dt
	if _life_acc < LIFE_EVERY_S:
		return
	var step_s: float = _life_acc
	_life_acc = 0.0
	for pair: Array in town_life.expire(clock):
		if String(pair[0]) == PLAYER_TOWN:
			log_event("The %s is over" % String(TownMood.edict_def(String(pair[1])).get("name", pair[1])))
		town_life_changed.emit()
	_life_upkeep(step_s)
	town_life.step_rep(lords(), step_s)
	var ids: Array[String] = _life_real_towns()
	for id: String in ids:
		var t: Town = towns[id]
		var ev: String = town_life.step_town(id, t.owner, life_context(t), step_s, clock)
		_life_apply(t)
		if ev != "":
			_life_event(t, ev)
	town_life.sample(ids, step_s)
	if ai_enabled:
		_life_ai_step()


## Copies the TownMood multipliers onto the Town for Economy / Military / Trade.
func _life_apply(t: Town) -> void:
	var m: Dictionary = {}
	for r: String in Defs.RESOURCE_IDS:
		m[r] = town_life.production_mult(t.id, t.owner, r)
	t.life_mult = m
	t.life_train = town_life.train_mult(t.id, t.owner)
	t.life_swap = town_life.edict_value(t.owner, "swap_ratio")


## Running gold costs (Poor Relief) per held town; unpaid edicts lapse.
func _life_upkeep(dt: float) -> void:
	for o: String in lords():
		for e: String in town_life.active_of(o):
			var per: float = float(TownMood.edict_def(e).get("gold_per_town_min", 0.0))
			if per <= 0.0:
				continue
			var home: Town = _late_home(o)
			if home == null:
				continue
			var key: String = "life_upkeep_" + o
			var owed: float = float(late_game.acc.get(key, 0.0)) + per * float(towns_held(o)) * dt / 60.0
			var whole: int = int(floorf(owed))
			if whole > 0:
				if int(home.stock.get("gold", 0)) < whole:
					town_life.revoke(o, e, clock)
					if o == PLAYER_TOWN:
						log_event("%s lapsed: the treasury is empty" % String(TownMood.edict_def(e).get("name", e)))
					town_life_changed.emit()
					owed = 0.0
				else:
					Treasury.take(home, whole)
					owed -= float(whole)
			late_game.acc[key] = owed


func _life_event(t: Town, ev: String) -> void:
	var text: String = ""
	match ev:
		"strike":
			text = "Workers strike in %s: the people are unhappy (mood %d)" % [t.display_name, roundi(town_life.mood(t.id))]
		"calm":
			text = "The strike in %s is over" % t.display_name
		"revolt":
			text = "%s rises in revolt against %s!" % [t.display_name, _them_name(t.owner)]
			chron("revolt", t.owner, "", {"place": t.display_name})
			_life_revolt(t)
	if t.owner == PLAYER_TOWN:
		log_event(text)
	elif ev != "calm":
		_life_feed(t.owner, "unrest", text)
	town_life_event.emit({"t": clock, "kind": ev, "owner": t.owner, "town": t.id, "text": text})
	town_life_changed.emit()


## A line in the lord feed: unrest in an AI town, told by its own lord.
func _life_feed(owner: String, kind: String, text: String) -> void:
	if is_npc_faction(owner) or not arc_enabled:
		return
	var m: Dictionary = voice.speak(owner, kind, clock, text)
	if not m.is_empty():
		lord_message.emit(m)


## Revolt: the late-game Peasant revolt rises in this town (or a local rebel
## band when another crisis is running). The lord's reputation suffers.
func _life_revolt(t: Town) -> void:
	_life_rep(t.owner, "revolt")
	if late_game.crisis.is_empty() and not LateGame.crisis_def("revolt").is_empty():
		if not start_crisis("revolt", t.id).is_empty():
			return
	var units: Dictionary = {}
	var rebels: Dictionary = TownMood.rule("unrest", "rebels", {})
	var grow: float = 1.0 + TownMood.num("unrest", "rebels_per_citizen", 0.05) * float(t.population)
	for u: String in rebels:
		units[u] = maxi(1, roundi(float(rebels[u]) * grow))
	var a: Army = _spawn_raiding_host(t.id, {"units": units}, "rebels", false, "Peasant rebels")


func _life_rep(owner: String, why: String) -> void:
	town_life.add_rep(owner, TownMood.num("reputation", why, 0.0))
	town_life_changed.emit()


func _life_captured(site_id: String, old_owner: String, new_owner: String) -> void:
	var s: Town = site(site_id)
	if s == null or s.is_fort:
		return
	town_life.forget_town(site_id)
	if _late_real(old_owner) and _late_real(new_owner):
		town_life.set_mood(site_id, minf(town_life.mood(site_id), TownMood.num("mood", "capture_cap", 40.0)))
		_life_rep(new_owner, "sacked_town")
	_life_apply(s)


func town_mood(town_id: String) -> float:
	return town_life.mood(town_id)


func reputation_of(owner: String) -> float:
	return town_life.rep(owner)


## What an edict costs `owner` now ({} when free).
func edict_cost(edict: String) -> Dictionary:
	return TownMood.edict_def(edict).get("cost", {})


## "" when `owner` may enact or revoke `edict` now, else a short UI reason.
func edict_block_reason(owner: String, edict: String) -> String:
	if towns_held(owner) == 0:
		return "No town"
	var afford: String = ""
	if not town_life.is_active(owner, edict):
		var home: Town = _late_home(owner)
		var cost: Dictionary = edict_cost(edict)
		for r: String in cost:
			var have: float = float(home.stock.get(r, 0)) if home != null else 0.0
			if have < float(cost[r]):
				afford = "Needs %d %s" % [int(cost[r]), r]
				break
	return town_life.block_reason(owner, edict, clock, afford)


## Enacts (or, when active, revokes) `edict` for `owner`. Returns true on success.
func toggle_edict(owner: String, edict: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("toggle_edict", [owner, edict])
	if edict_block_reason(owner, edict) != "":
		return false
	var d: Dictionary = TownMood.edict_def(edict)
	var ename: String = String(d.get("name", edict))
	if town_life.is_active(owner, edict):
		town_life.revoke(owner, edict, clock)
		if owner == PLAYER_TOWN:
			log_event("Edict revoked: %s" % ename)
	else:
		var home: Town = _late_home(owner)
		var cost: Dictionary = edict_cost(edict)
		for r: String in cost:
			if r == "gold":
				Treasury.take(home, int(cost[r]))
			else:
				home.stock[r] = float(home.stock.get(r, 0.0)) - float(cost[r])
		town_life.enact(owner, edict, clock)
		var push: float = float(d.get("pushes_mood", 0.0))
		if push != 0.0:
			for id: String in town_order:
				if (towns[id] as Town).owner == owner:
					town_life.set_mood(id, town_life.mood(id) + push)
		if owner == PLAYER_TOWN:
			log_event("Edict proclaimed: %s" % ename)
		elif owner_name(owner) != "":
			_life_feed(owner, "edict", "By my decree: %s." % ename)
		town_life_event.emit({"t": clock, "kind": "edict", "owner": owner, "town": "", "text": ename})
		resources_changed.emit(home.id)
	for id: String in town_order:
		if (towns[id] as Town).owner == owner:
			_life_apply(towns[id])
	town_life_changed.emit()
	return true


## The human-like bot makes its own edict decisions through its action budget.
func _life_ai_step() -> void:
	for o: String in lords():
		if not _is_ai_lord(o) or towns_held(o) == 0:
			continue
		if o == PLAYER_TOWN and ai.get(PLAYER_TOWN) is HumanLikePlayer:
			continue
		EdictAi.think_if_due(self, o)


# --- Issue #212: siege camps, engines, sallies, breaches, starvation ----------
# Bookkeeping and rules live in SiegeWarfare (scripts/sim/siege_warfare.gd);
# this section invests sites, builds engines, starves towns, runs sallies and
# relief battles and launches the assault from a camp. Tuning: data/siege.json,
# GDD section 47.

## A camp opened / changed / closed at `site_id` (siege panel, map camp).
signal siege_changed(site_id: String)

var sieges := SiegeWarfare.new()


func _siege_reset() -> void:
	sieges = SiegeWarfare.new()
	sieges.reset(match_seed)


## The camp at `site_id` ({} when not invested).
func siege_camp(site_id: String) -> Dictionary:
	return sieges.camp(site_id)


func invested(site_id: String) -> bool:
	return sieges.camps.has(site_id)


## The camp army `army_id` belongs to ({} when none).
func camp_of_army(army_id: int) -> Dictionary:
	for id: String in sieges.camps:
		if (sieges.camps[id]["armies"] as Array).has(army_id):
			return sieges.camps[id]
	return {}


## "assault" / "invest" / "" (AI default: by personality and strength).
func set_siege_plan(army_id: int, plan: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("set_siege_plan", [army_id, plan])
	var a: Army = army(army_id)
	if a == null or plan not in ["", "assault", "invest"]:
		return false
	a.siege_plan = plan
	return true


func _siege_personality(owner: String) -> String:
	return owner if owner in ["baron", "warlord", "merchant"] else "player"


## Attacker power over the site's defence (garrison, wall armies, walls).
func _siege_ratio(units: Dictionary, t: Town, morale: float = 1.0) -> float:
	var def: float = AiController.defence(t)
	for w: Army in stationed_defenders(t.id, "", false):
		def += AiController.power(w.units) * AiController.wall_mult(t.level("wall"))
	def *= SiegeWarfare.morale_damage(morale)
	return AiController.power(units) / maxf(def, 1.0)


func _siege_wants_camp(a: Army, dest: Town) -> bool:
	if not SiegeWarfare.enabled() or a.mode != Army.Mode.CAPTURE:
		return false
	if a.siege_plan == "invest":
		return true
	if a.siege_plan == "assault":
		return false
	if a.owner == PLAYER_TOWN and not _player_is_ai():
		return false
	if not ai_enabled and a.owner != PLAYER_TOWN:
		return false
	var have: Dictionary = SiegeWarfare.engines_with_units({}, a.units)
	var ok: bool = SiegeWarfare.is_ready(dest.level("wall"), have, SiegeWarfare.breached(dest))
	var plan: String = SiegeWarfare.choose_plan(_siege_personality(a.owner), _siege_ratio(a.units, dest), ok, sieges.rng.randf())
	return plan == "invest"


## Where camp army number `i` pitches its tents outside `t`.
func camp_position(t: Town, i: int = 0) -> Vector3:
	var f: Dictionary = Engagement.site_frame(roads.position_of(t.id), t.is_fort)
	var inward: Vector3 = f["inward"]
	var side := Vector3(inward.z, 0.0, -inward.x)
	var spread: float = float((i + 1) / 2) * 7.0 * (1.0 if i % 2 == 1 else -1.0)
	return (f["gate"] as Vector3) - inward * SiegeWarfare.sub("camp", "camp_distance", 26.0) + side * spread


func _camp_place(a: Army, t: Town, i: int) -> void:
	warnings.erase(a.id)
	a.station(t.id, Army.State.DEPLOYED)
	a.off_road = true
	a.world_pos = camp_position(t, i)


## `a` invests `dest`: it pitches a camp instead of storming the walls.
func _siege_open_camp(a: Army, dest: Town) -> void:
	var food0: float = 0.0 if dest.is_fort else float(dest.stock.get("grain", 0.0))
	var c: Dictionary = SiegeWarfare.new_camp(dest.id, a.owner, [a.id], clock, food0, dest.is_fort)
	var here: Array = []
	for w: Army in armies:
		if w.location() == dest.id and w.owner != a.owner:
			here.append(w.id)
	c["garrison_armies"] = here
	sieges.camps[dest.id] = c
	_camp_place(a, dest, 0)
	sieges.bump("camps")
	if dest.owner == PLAYER_TOWN or a.owner == PLAYER_TOWN:
		log_event("SIEGE CAMP: %s invests %s - caravans and aid are cut off" % [owner_name(a.owner), dest.display_name])
	_siege_say(a.owner, "camp", dest.display_name)
	siege_changed.emit(dest.id)
	resources_changed.emit(dest.id)


## A friendly army reaching an invested site joins the camp.
func _camp_add_army(c: Dictionary, a: Army, dest: Town) -> void:
	var ids: Array = c["armies"]
	if not ids.has(a.id):
		ids.append(a.id)
	_camp_place(a, dest, ids.size() - 1)
	if a.owner == PLAYER_TOWN:
		log_event("%s joins the siege camp at %s" % [a.name if a.name != "" else "Army", dest.display_name])
	siege_changed.emit(dest.id)


## Camp armies still at the site (in camp or fighting a sally / relief there).
func camp_armies(c: Dictionary, idle_only: bool = false) -> Array[Army]:
	var out: Array[Army] = []
	for id: Variant in c["armies"]:
		var a: Army = army(int(id))
		if a == null or a.size() <= 0:
			continue
		if a.engagement_id >= 0:
			if not idle_only and sieges.field_battles.has(a.engagement_id):
				out.append(a)
			continue
		if a.location() == String(c["site"]) and a.state == Army.State.DEPLOYED and a.order == Army.Order.ATTACK:
			out.append(a)
	return out


func _camp_units(c: Dictionary) -> Dictionary:
	var u: Dictionary = {}
	for a: Army in camp_armies(c):
		Town.add_units(u, a.units)
	return u


## Engines the camp has, its armies' siege units included.
func camp_engines(c: Dictionary) -> Dictionary:
	return SiegeWarfare.engines_with_units(c.get("engines", {}), _camp_units(c))


## True when the camp has what the wall needs to storm it.
func camp_ready(site_id: String) -> bool:
	var c: Dictionary = siege_camp(site_id)
	var t: Town = site(site_id)
	if c.is_empty() or t == null:
		return false
	return SiegeWarfare.is_ready(t.level("wall"), camp_engines(c), SiegeWarfare.breached(t))


## Siege panel data for `site_id` ({} when not invested).
func siege_info(site_id: String) -> Dictionary:
	var c: Dictionary = siege_camp(site_id)
	var t: Town = site(site_id)
	if c.is_empty() or t == null:
		return {}
	var have: Dictionary = camp_engines(c)
	var food: float = float(c["store"]) if bool(c["fort"]) else float(t.stock.get("grain", 0.0))
	return {
		"site": site_id, "name": t.display_name, "attacker": String(c["owner"]), "defender": t.owner,
		"age": clock - float(c["start"]), "food": food, "starving": bool(c["starving"]),
		"morale": float(c["morale"]), "engines": have, "queue": (c["queue"] as Array).duplicate(true),
		"missing": SiegeWarfare.missing(t.level("wall"), have, SiegeWarfare.breached(t)),
		"ready": SiegeWarfare.is_ready(t.level("wall"), have, SiegeWarfare.breached(t)),
		"wall": t.level("wall"), "sections": SiegeWarfare.section_hp(t), "breaches": SiegeWarfare.broken_sections(t),
		"oil": bool(c["oil"]), "archers": bool(c["archers"]), "armies": camp_armies(c).size(),
		"units": Town.count_units(_camp_units(c)), "repairing": sieges.repairing.has(site_id),
		"sally_in": maxf(0.0, float(c["last_sally"]) + SiegeWarfare.sub("defence", "sally_cooldown_s", 60.0) - clock),
		"ratio": _siege_ratio(_camp_units(c), t, float(c["morale"])),
	}


## The camp's home town that pays for engines (its lead army's origin).
func _camp_payer(c: Dictionary) -> Town:
	for a: Army in camp_armies(c):
		var h: Town = town(a.origin)
		if h != null and h.owner == a.owner:
			return h
	return _first_town_of(String(c["owner"]))


func _siege_pay(t: Town, cost: Dictionary) -> bool:
	if t == null or not t.can_afford(cost):
		return false
	if not Treasury.pay_cost(t, cost):
		return false
	for r: String in cost:
		if not Town.is_currency(r):
			t.stock[r] = float(t.stock.get(r, 0.0)) - float(cost[r])
	resources_changed.emit(t.id)
	return true


## "" when the camp at `site_id` may build `engine` for `owner`.
func engine_block_reason(site_id: String, engine: String, owner: String = PLAYER_TOWN) -> String:
	var c: Dictionary = siege_camp(site_id)
	if c.is_empty():
		return "No siege camp here"
	if String(c["owner"]) != owner and not diplomacy.allied(String(c["owner"]), owner):
		return "Not your camp"
	if SiegeWarfare.engine_def(engine).is_empty():
		return "Unknown engine"
	if SiegeWarfare.queued(c, engine):
		return "Already being built"
	var payer: Town = _camp_payer(c)
	if payer == null or not payer.can_afford(SiegeWarfare.engine_cost(engine)):
		return "Needs %s" % _cost_text(SiegeWarfare.engine_cost(engine))
	return ""


func _cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r: String in cost:
		parts.append("%d %s" % [int(cost[r]), r])
	return ", ".join(parts)


## Queues a siege engine at the camp (paid by the camp's home town).
func build_engine(site_id: String, engine: String, owner: String = PLAYER_TOWN) -> bool:
	var _cmd_guard: RefCounted = _record_command("build_engine", [site_id, engine, owner])
	if engine_block_reason(site_id, engine, owner) != "":
		return false
	var c: Dictionary = siege_camp(site_id)
	if not _siege_pay(_camp_payer(c), SiegeWarfare.engine_cost(engine)):
		return false
	SiegeWarfare.queue_engine(c, engine)
	sieges.bump("engines_" + engine)
	if owner == PLAYER_TOWN:
		log_event("Siege camp at %s: building %s" % [site(site_id).display_name, SiegeWarfare.engine_name(engine)])
	siege_changed.emit(site_id)
	return true


## "" when the camp at `site_id` may storm now.
func assault_block_reason(site_id: String, owner: String = PLAYER_TOWN) -> String:
	var c: Dictionary = siege_camp(site_id)
	if c.is_empty():
		return "No siege camp here"
	if String(c["owner"]) != owner:
		return "Not your camp"
	if camp_armies(c, true).is_empty():
		return "The camp is fighting"
	return ""


## Storms the walls from the camp: one live SIEGE engagement with every camp
## army, the engines, breaches and the garrison's morale applied.
func siege_assault(site_id: String, owner: String = PLAYER_TOWN) -> bool:
	var _cmd_guard: RefCounted = _record_command("siege_assault", [site_id, owner])
	if assault_block_reason(site_id, owner) != "":
		return false
	var c: Dictionary = siege_camp(site_id)
	var t: Town = site(site_id)
	var live: Array[Army] = camp_armies(c, true)
	var lead: Army = live[0]
	for a: Army in live:
		if a.size() > lead.size():
			lead = a
	sieges.camps.erase(site_id)
	var e: Engagement = _start_siege(lead, town(lead.origin), t)
	for a: Army in live:
		if a == lead:
			continue
		var at: Vector3 = e.center - e.fwd * float(Defs.mil("siege_deploy_distance"))
		a.off_road = true
		a.world_pos = at
		e.add_army(a, BattleSim.ATTACKER, at, town(a.origin))
		a.engagement_id = e.id
	_siege_apply_assault(e, c, t)
	sieges.assault_start[e.id] = float(c["start"])
	sieges.bump("assaults")
	sieges.bump("camp_assaults")
	if owner == PLAYER_TOWN or t.owner == PLAYER_TOWN:
		log_event("ASSAULT on %s from the siege camp%s" % [t.display_name, " through the breach" if SiegeWarfare.breached(t) else ""])
	siege_changed.emit(site_id)
	return true


## Engines, breaches, oil and garrison morale shape the assault's BattleSim.
func _siege_apply_assault(e: Engagement, c: Dictionary, t: Town) -> void:
	var sim: BattleSim = e.sim
	var have: Dictionary = SiegeWarfare.engines_with_units(c.get("engines", {}), {})
	var walled: bool = sim.has_wall()
	if walled and SiegeWarfare.breached(t):
		sim.wall_hp = 0.0
		sim.wall_breached = true
	if walled and int(have.get("ram", 0)) > 0:
		sim.ram_engine = true
		sim.gate_hp *= 1.0 - SiegeWarfare.sub("assault", "ram_gate_share", 0.65)
	if walled and int(have.get("catapult", 0)) > 0:
		sim.gate_hp *= 1.0 - SiegeWarfare.sub("assault", "catapult_gate_share", 0.2)
	var m: float = SiegeWarfare.morale_damage(float(c["morale"]))
	var tower: bool = walled and int(have.get("tower", 0)) > 0
	var climbers: Array[BattleSim.Soldier] = []
	var oil_targets: Array[BattleSim.Soldier] = []
	for s: BattleSim.Soldier in sim.soldiers:
		if not s.alive:
			continue
		if s.team == BattleSim.DEFENDER:
			s.dmin *= m
			s.dmax *= m
			if tower and s.on_wall:
				s.accuracy *= SiegeWarfare.sub("assault", "tower_wall_accuracy_mult", 0.55)
		elif not s.ranged and not s.structures_only:
			climbers.append(s)
			oil_targets.append(s)
	if bool(c["oil"]) and walled:
		var kill: int = int(round(float(oil_targets.size()) * SiegeWarfare.sub("assault", "oil_kill_share", 0.12)))
		for i: int in mini(kill, oil_targets.size()):
			sim._hurt(oil_targets[i], oil_targets[i].hp + 1.0, "boiling_oil", BattleSim.DEFENDER)
		sieges.bump("oil_used")
	if walled and int(have.get("ladders", 0)) > 0 and not sim.gate_open():
		var n: int = int(round(float(climbers.size()) * SiegeWarfare.sub("assault", "ladder_share", 0.3)))
		var loss: float = SiegeWarfare.sub("assault", "ladder_loss", 0.35)
		var placed: int = 0
		for s: BattleSim.Soldier in climbers:
			if placed >= n:
				break
			if not s.alive:
				continue
			placed += 1
			if sieges.rng.randf() < loss:
				sim._hurt(s, s.hp + 1.0, "ladders", BattleSim.DEFENDER)
				continue
			s.pos = Vector2(sieges.rng.randf_range(-sim.gate_half * 3.0, sim.gate_half * 3.0), sieges.rng.randf_range(0.8, 2.5))
			s.retarget_in = 0.0
		sieges.bump("ladder_climbers", placed)


## The garrison of `site_id` sallies out against the camp. Its biggest wall
## army goes, else a share of the garrison forms one.
func sally_block_reason(site_id: String, owner: String = PLAYER_TOWN) -> String:
	var c: Dictionary = siege_camp(site_id)
	var t: Town = site(site_id)
	if c.is_empty() or t == null:
		return "Not under siege"
	if t.owner != owner:
		return "Not your town"
	if clock < float(c["last_sally"]) + SiegeWarfare.sub("defence", "sally_cooldown_s", 60.0):
		return "The garrison is still recovering"
	if camp_armies(c, true).is_empty():
		return "The camp is already fighting"
	if _sally_army(t, false) == null and Town.count_units(_sally_units(t)) < 3:
		return "Too few soldiers to sally"
	return ""


func _sally_units(t: Town) -> Dictionary:
	var out: Dictionary = {}
	var share: float = SiegeWarfare.sub("defence", "sally_share", 0.65)
	for u: String in t.units:
		if AiController.SIEGE.has(u):
			continue
		var n: int = int(floor(int(t.units[u]) * share))
		if n > 0:
			out[u] = n
	return out


func _sally_army(t: Town, make: bool) -> Army:
	var best: Army = null
	for w: Army in stationed_defenders(t.id, "", false):
		if w.owner == t.owner and w.engagement_id < 0 and w.size() >= 3 and (best == null or w.size() > best.size()):
			best = w
	if best != null or not make:
		return best
	var a: Army = create_army(t.id, _sally_units(t))
	if a != null:
		a.disband_on_return = true
	return a


func siege_sally(site_id: String, owner: String = PLAYER_TOWN) -> bool:
	var _cmd_guard: RefCounted = _record_command("siege_sally", [site_id, owner])
	if sally_block_reason(site_id, owner) != "":
		return false
	var c: Dictionary = siege_camp(site_id)
	var t: Town = site(site_id)
	var s: Army = _sally_army(t, true)
	if s == null:
		return false
	var e: Engagement = _camp_field_battle(c, t, s, "sally")
	if e == null:
		return false
	c["last_sally"] = clock
	c["sallies"] = int(c["sallies"]) + 1
	var done: Dictionary = c.get("relief_done", {})
	done[s.id] = true
	c["relief_done"] = done
	sieges.bump("sallies")
	if owner == PLAYER_TOWN or String(c["owner"]) == PLAYER_TOWN:
		log_event("SALLY! The garrison of %s charges the siege camp" % t.display_name)
	siege_changed.emit(site_id)
	return true


## A field fight at the camp: `a` (sally or relief) against every camp army.
func _camp_field_battle(c: Dictionary, t: Town, a: Army, kind: String) -> Engagement:
	var live: Array[Army] = camp_armies(c, true)
	if live.is_empty():
		return null
	var lead: Army = live[0]
	for o: Army in live:
		if o.size() > lead.size():
			lead = o
	var f: Dictionary = Engagement.site_frame(roads.position_of(t.id), t.is_fort)
	var from: Vector3 = (f["gate"] as Vector3) - (f["inward"] as Vector3) * 4.0 if kind == "sally" else a.position(roads)
	a.off_road = true
	a.world_pos = from
	var e: Engagement = _start_engagement(a, from, lead, lead.world_pos, t.id)
	for o: Army in live:
		if o != lead:
			e.add_army(o, 1, o.world_pos, town(o.origin))
			o.engagement_id = e.id
	if kind == "sally":
		e.sim.add_shock(1, lead.id, SiegeWarfare.sub("defence", "sally_shock", 0.35))
	sieges.field_battles[e.id] = {"site": t.id, "kind": kind, "army": a.id}
	return e


## A sally or relief battle at a camp ended (`win` = winning side; side 0 is
## the town's side).
func _siege_field_done(e: Engagement, win: int) -> void:
	var info: Dictionary = sieges.field_battles.get(e.id, {})
	sieges.field_battles.erase(e.id)
	var site_id: String = String(info.get("site", ""))
	var kind: String = String(info.get("kind", ""))
	var c: Dictionary = siege_camp(site_id)
	var t: Town = site(site_id)
	var s: Army = army(int(info.get("army", -1)))
	if s != null and kind == "relief" and s.engagement_id < 0 and s.location() == s.origin and armies.has(s):
		if s.disband_on_return or s.name == "":
			_remove_away(town(s.origin), s.owner, s.units)
			Town.add_units(town(s.origin).units, s.units)
			_remove_army(s)
		else:
			s.off_road = false
			s.order = Army.Order.NONE
			s.mode = Army.Mode.REINFORCE
			s.station(s.origin)
	if s != null and kind == "sally" and s.engagement_id < 0:
		if s.disband_on_return and s.location() == s.origin:
			disband_army(s.id)
		elif s.mode != Army.Mode.RETURN and s.location() != s.origin:
			s.turn_home()
		else:
			s.off_road = false
	if c.is_empty() or t == null:
		return
	var town_won: bool = win == 0
	if town_won:
		sieges.bump(kind + "_wins")
		c["beaten"] = true
		c["engines"] = {}
		c["queue"] = []
		c["morale"] = minf(1.0, float(c["morale"]) + SiegeWarfare.sub("camp", "relief_win_morale" if kind == "relief" else "sally_win_morale", 0.15))
	elif kind == "sally":
		c["morale"] = maxf(0.0, float(c["morale"]) + SiegeWarfare.sub("camp", "sally_loss_morale", -0.12))
	if t.owner == PLAYER_TOWN or String(c["owner"]) == PLAYER_TOWN:
		if town_won:
			log_event("The %s at %s wins: the siege engines burn" % ["sally" if kind == "sally" else "relief army", t.display_name])
		else:
			log_event("The %s at %s is thrown back" % ["sally" if kind == "sally" else "relief army", t.display_name])
	siege_changed.emit(site_id)


## The defender's choice: boiling oil over the gate for the next assault.
func oil_block_reason(site_id: String, owner: String = PLAYER_TOWN) -> String:
	var c: Dictionary = siege_camp(site_id)
	var t: Town = site(site_id)
	if c.is_empty() or t == null:
		return "Not under siege"
	if t.owner != owner:
		return "Not your town"
	if bool(c["oil"]):
		return "The oil is already hot"
	if t.level("wall") <= 0:
		return "Needs a wall"
	var cost: Dictionary = SiegeWarfare.cfg()["defence"]["oil_cost"]
	if t.is_fort or not t.can_afford(cost):
		return "Needs %s" % _cost_text(cost)
	return ""


func prepare_oil(site_id: String, owner: String = PLAYER_TOWN) -> bool:
	var _cmd_guard: RefCounted = _record_command("prepare_oil", [site_id, owner])
	if oil_block_reason(site_id, owner) != "":
		return false
	var t: Town = site(site_id)
	if not _siege_pay(t, SiegeWarfare.cfg()["defence"]["oil_cost"]):
		return false
	siege_camp(site_id)["oil"] = true
	sieges.bump("oil_prepared")
	if owner == PLAYER_TOWN:
		log_event("%s: cauldrons of oil heat over the gate" % t.display_name)
	siege_changed.emit(site_id)
	return true


## Archers on the walls pick off camp soldiers but eat more grain.
func set_wall_archers(site_id: String, on: bool, owner: String = PLAYER_TOWN) -> bool:
	var _cmd_guard: RefCounted = _record_command("set_wall_archers", [site_id, on, owner])
	var c: Dictionary = siege_camp(site_id)
	var t: Town = site(site_id)
	if c.is_empty() or t == null or t.owner != owner:
		return false
	c["archers"] = on
	siege_changed.emit(site_id)
	return true


func _ranged_of(units: Dictionary) -> int:
	var n: int = 0
	for u: String in units:
		if Combat.role_of(u) in ["archer", "crossbow"]:
			n += int(units[u])
	return n


## "" when `owner` may repair the breached / damaged wall of `site_id`.
func repair_block_reason(site_id: String, owner: String = PLAYER_TOWN) -> String:
	var t: Town = site(site_id)
	if t == null or t.owner != owner:
		return "Not your town"
	if not SiegeWarfare.damaged(t):
		return "The wall is whole"
	if float(t.stock.get("stone", 0.0)) < 1.0:
		return "Needs stone"
	return ""


## Starts (or stops) repairing the wall: stone is spent as the masons work.
func repair_breach(site_id: String, owner: String = PLAYER_TOWN, on: bool = true) -> bool:
	var _cmd_guard: RefCounted = _record_command("repair_breach", [site_id, owner, on])
	if not on:
		sieges.repairing.erase(site_id)
		siege_changed.emit(site_id)
		return true
	if repair_block_reason(site_id, owner) != "":
		return false
	sieges.repairing[site_id] = true
	if owner == PLAYER_TOWN:
		log_event("Masons repair the wall of %s" % site(site_id).display_name)
	siege_changed.emit(site_id)
	return true


## The defender calls its allies through the aid system.
func _siege_call_aid(site_id: String) -> int:
	var t: Town = site(site_id)
	var c: Dictionary = siege_camp(site_id)
	if t == null or c.is_empty() or t.owner == "neutral":
		return 0
	c["aid_called"] = true
	var asked: int = 0
	for ally: String in diplomacy.allies_of(t.owner):
		if ally == String(c["owner"]):
			continue
		var r: Dictionary = request_aid(t.owner, ally, site_id)
		if not bool(r.get("blocked", false)):
			asked += 1
	if asked > 0:
		sieges.bump("aid_calls")
	return asked


## Player button: ask every ally to break the siege of `site_id`.
func call_siege_aid(site_id: String) -> int:
	var _cmd_guard: RefCounted = _record_command("call_siege_aid", [site_id])
	var t: Town = site(site_id)
	if t == null or t.owner != PLAYER_TOWN or not invested(site_id):
		return 0
	return _siege_call_aid(site_id)


## Attacker gives up: camp armies march home.
func lift_siege(site_id: String, owner: String = PLAYER_TOWN) -> bool:
	var _cmd_guard: RefCounted = _record_command("lift_siege", [site_id, owner])
	var c: Dictionary = siege_camp(site_id)
	if c.is_empty() or String(c["owner"]) != owner:
		return false
	for a: Army in camp_armies(c, true):
		a.turn_home()
	_siege_close(site_id, "lifted")
	return true


func _siege_close(site_id: String, why: String) -> void:
	var c: Dictionary = siege_camp(site_id)
	if c.is_empty():
		return
	sieges.camps.erase(site_id)
	sieges.bump("ended_" + why)
	if why != "assault":
		sieges.note_length(clock - float(c["start"]))
	var t: Town = site(site_id)
	if t != null and (t.owner == PLAYER_TOWN or String(c["owner"]) == PLAYER_TOWN) and why != "surrender":
		log_event("The siege of %s is over (%s)" % [t.display_name, why])
	if t != null and why in ["lifted", "broken"]:
		_siege_say(t.owner, "broken", t.display_name)
	siege_changed.emit(site_id)


func _siege_say(owner: String, kind: String, place: String) -> void:
	if owner == PLAYER_TOWN or is_npc_faction(owner) or not arc_enabled:
		return
	var pool: Array = ((SiegeWarfare.cfg().get("lord_lines", {}) as Dictionary).get(owner, {}) as Dictionary).get(kind, [])
	if pool.is_empty():
		return
	var text: String = String(pool[sieges.rng.randi() % pool.size()]).replace("{place}", place)
	var m: Dictionary = voice.speak(owner, "siege_" + kind, clock, text)
	if not m.is_empty():
		lord_message.emit(m)


## The town starved: the garrison surrenders and the camp's lead army takes it.
func _siege_surrender(site_id: String) -> void:
	var c: Dictionary = siege_camp(site_id)
	var t: Town = site(site_id)
	var live: Array[Army] = camp_armies(c, true)
	var lead: Army = null
	for a: Army in live:
		if lead == null or a.size() > lead.size():
			lead = a
	sieges.bump("starvations")
	_siege_close(site_id, "surrender")
	if lead == null or not War.can_capture(lead.units):
		return
	var def_owner: String = t.owner
	var att_owner: String = lead.owner
	if _accords_spare(t, def_owner, att_owner):
		for a: Army in live:
			if armies.has(a):
				a.turn_home()
		return
	# The starving garrison lays down its arms; the town's wall armies with it.
	t.units = {}
	for w: Army in armies.duplicate():
		if w.location() != site_id or w.engagement_id >= 0 or w.owner == att_owner:
			continue
		if w.origin == site_id:
			w.units = {}
			_remove_army(w)
		elif not diplomacy.allied(w.owner, att_owner):
			w.turn_home()
	var home: Town = town(lead.origin)
	var keep_army: bool = _keeps_army_on_capture(lead)
	if not keep_army:
		_remove_away(home, lead.owner, lead.units)
	if roads != null:
		roads.invalidate_routes("capture")
	War.apply_capture(t, lead.owner, home.color if home != null else t.color,
		{} if keep_army else lead.units, production_mult_for(lead.owner))
	update_production_bonuses()
	_rehome_orphans(site_id, def_owner)
	_arc_captured(site_id, def_owner, att_owner)
	if keep_army:
		_garrison_with_army(lead, site_id)
	else:
		_remove_army(lead)
	for a: Army in live:
		if a != lead and armies.has(a):
			a.turn_home()
	site_captured.emit(site_id, att_owner)
	player_town_id()
	if def_owner == PLAYER_TOWN or att_owner == PLAYER_TOWN:
		log_event("%s STARVED into surrender: %s takes it" % [t.display_name, owner_name(att_owner)])
	_siege_say(att_owner, "starved", t.display_name)
	walls_changed.emit(site_id)
	resources_changed.emit(site_id)
	check_match_end()


func _siege_step(dt: float) -> void:
	var s: float = sieges.tick_due(dt)
	if s <= 0.0:
		return
	_siege_repairs(s)
	for site_id: String in sieges.camps.keys():
		if not sieges.camps.has(site_id):
			continue
		var c: Dictionary = sieges.camps[site_id]
		var t: Town = site(site_id)
		var live: Array[Army] = camp_armies(c)
		var keep: Array = []
		for a: Army in live:
			keep.append(a.id)
		c["armies"] = keep
		if t == null or live.is_empty() or t.owner == String(c["owner"]) or diplomacy.allied(t.owner, String(c["owner"])):
			var why: String = "taken" if t == null or t.owner == String(c["owner"]) or diplomacy.allied(t.owner, String(c["owner"])) \
				else ("broken" if bool(c.get("beaten", false)) else "abandoned")
			_siege_close(site_id, why)
			continue
		_siege_tick_camp(c, t, live, s)
		if not sieges.camps.has(site_id) or match_over:
			continue
		if float(c["morale"]) <= SiegeWarfare.sub("camp", "surrender_morale", 0.0):
			_siege_surrender(site_id)
			continue
		_siege_relief(c, t)
		if sieges.camps.has(site_id):
			_siege_ai(c, t)
		siege_changed.emit(site_id)


func _siege_tick_camp(c: Dictionary, t: Town, live: Array[Army], s: float) -> void:
	for eng: String in SiegeWarfare.advance_queue(c, s):
		if String(c["owner"]) == PLAYER_TOWN:
			log_event("Siege camp at %s: %s ready" % [t.display_name, SiegeWarfare.engine_name(eng)])
	var unit_cats: int = 0
	for a: Army in live:
		if a.engagement_id < 0:
			unit_cats += int(a.units.get("catapult", 0))
	var dps: float = SiegeWarfare.bombard_dps(t.level("wall"), unit_cats, int((c["engines"] as Dictionary).get("catapult", 0)))
	if dps > 0.0 and SiegeWarfare.bombard(t, dps * s):
		sieges.bump("breaches")
		t.breach = "wall"
		walls_changed.emit(t.id)
		if t.owner == PLAYER_TOWN or String(c["owner"]) == PLAYER_TOWN:
			log_event("BREACH at %s: the catapults bring a wall section down" % t.display_name)
	var garrison: int = Town.count_units(t.units)
	if bool(c["fort"]):
		c["store"] = maxf(0.0, float(c["store"]) - s * (SiegeWarfare.sub("defence", "archers_food_mult", 1.4) if bool(c["archers"]) else 1.0))
		c["starving"] = float(c["store"]) <= 0.0
	else:
		var prod_s: float = float(Economy.production(t).get("grain", 0.0)) / 60.0
		var drain: float = SiegeWarfare.food_drain(float(c["food0"]), garrison, prod_s, bool(c["archers"]))
		t.stock["grain"] = maxf(0.0, float(t.stock.get("grain", 0.0)) - drain * s)
		c["starving"] = float(t.stock["grain"]) < 1.0
	if bool(c["starving"]) and not bool(c["warned_starving"]):
		c["warned_starving"] = true
		if t.owner == PLAYER_TOWN or String(c["owner"]) == PLAYER_TOWN:
			log_event("%s is STARVING: the garrison's morale is falling" % t.display_name)
	c["morale"] = SiegeWarfare.step_morale(float(c["morale"]), bool(c["starving"]), s)
	if bool(c["archers"]):
		var ranged: int = _ranged_of(t.units)
		for w: Army in stationed_defenders(t.id, String(c["owner"]), false):
			ranged += _ranged_of(w.units)
		c["attrition"] = float(c.get("attrition", 0.0)) + float(ranged) * SiegeWarfare.sub("defence", "archer_attrition_per_s", 0.0018) * s
		while float(c["attrition"]) >= 1.0:
			c["attrition"] = float(c["attrition"]) - 1.0
			_camp_lose_unit(c)


## Wall archers shoot one camp soldier (the biggest idle army's most numerous unit).
func _camp_lose_unit(c: Dictionary) -> void:
	var live: Array[Army] = camp_armies(c, true)
	var big: Army = null
	for a: Army in live:
		if big == null or a.size() > big.size():
			big = a
	if big == null:
		return
	var pick: String = ""
	for u: String in big.units:
		if pick == "" or int(big.units[u]) > int(big.units[pick]):
			pick = u
	if pick == "":
		return
	big.units[pick] = int(big.units[pick]) - 1
	if int(big.units[pick]) <= 0:
		big.units.erase(pick)
	_remove_away(town(big.origin), big.owner, {pick: 1})
	sieges.bump("archer_kills")
	if big.size() <= 0:
		_remove_army(big)


## Masons mend damaged walls (stone per HP) while the site's owner pays.
func _siege_repairs(s: float) -> void:
	for site_id: String in sieges.repairing.keys():
		var t: Town = site(site_id)
		if t == null or not SiegeWarfare.damaged(t) or siege_at(site_id) != null:
			if t == null or not SiegeWarfare.damaged(t):
				sieges.repairing.erase(site_id)
			continue
		var per_hp: float = SiegeWarfare.sub("walls", "repair_stone_per_hp", 0.06)
		var hp: float = SiegeWarfare.sub("walls", "repair_hp_per_s", 18.0) * s
		if per_hp > 0.0:
			hp = minf(hp, float(t.stock.get("stone", 0.0)) / per_hp)
		if hp <= 0.0:
			continue
		var was: bool = SiegeWarfare.breached(t)
		var real: float = SiegeWarfare.repair(t, hp)
		t.stock["stone"] = maxf(0.0, float(t.stock.get("stone", 0.0)) - real * per_hp)
		if was and not SiegeWarfare.breached(t):
			sieges.bump("breaches_repaired")
			t.breach = ""
			walls_changed.emit(site_id)
			if t.owner == PLAYER_TOWN:
				log_event("The breach at %s is closed" % t.display_name)
		if not SiegeWarfare.damaged(t):
			sieges.repairing.erase(site_id)


## Armies friendly to the town that stand at the invested site (aid / relief
## from another town) attack the camp.
func _siege_relief(c: Dictionary, t: Town) -> void:
	var done: Dictionary = c.get("relief_done", {})
	for a: Army in armies.duplicate():
		if a.engagement_id >= 0 or a.size() <= 0 or a.location() != t.id or done.has(a.id) \
				or (c.get("garrison_armies", []) as Array).has(a.id):
			continue
		if a.state != Army.State.IDLE and a.state != Army.State.DEPLOYED:
			continue
		if not (a.owner == t.owner or diplomacy.allied(a.owner, t.owner)) or a.owner == String(c["owner"]) \
				or diplomacy.allied(a.owner, String(c["owner"])):
			continue
		done[a.id] = true
		c["relief_done"] = done
		if _camp_field_battle(c, t, a, "relief") != null:
			sieges.bump("reliefs")
			if t.owner == PLAYER_TOWN or String(c["owner"]) == PLAYER_TOWN or a.owner == PLAYER_TOWN:
				log_event("RELIEF ARMY: %s attacks the siege camp at %s" % [owner_name(a.owner), t.display_name])
			_siege_say(a.owner, "relief", t.display_name)
		return


## Issue #212: one of the town's own armies (or an ally's) coming home to an
## invested town fights its way through the camp first.
func _siege_relief_arrival(a: Army) -> bool:
	var t: Town = site(a.target)
	if t == null or a.size() <= 0 or not invested(t.id) or a.order == Army.Order.RETREAT or a.mode == Army.Mode.INTERCEPT:
		return false
	var c: Dictionary = siege_camp(t.id)
	var foe: String = String(c["owner"])
	if a.owner == foe or diplomacy.allied(a.owner, foe) or not (a.owner == t.owner or diplomacy.allied(a.owner, t.owner)):
		return false
	var done: Dictionary = c.get("relief_done", {})
	if done.has(a.id) or camp_armies(c, true).is_empty():
		return false
	done[a.id] = true
	c["relief_done"] = done
	a.station(t.id, Army.State.IDLE)
	if _camp_field_battle(c, t, a, "relief") == null:
		return false
	sieges.bump("reliefs")
	if t.owner == PLAYER_TOWN or foe == PLAYER_TOWN or a.owner == PLAYER_TOWN:
		log_event("RELIEF: %s fights through the siege camp at %s" % [a.name if a.name != "" else owner_name(a.owner), t.display_name])
	_siege_say(a.owner, "relief", t.display_name)
	return true


## AI (and the human-like bot) on both sides of a camp.
func _siege_ai(c: Dictionary, t: Town) -> void:
	if not ai_enabled:
		return
	var att: String = String(c["owner"])
	if att != PLAYER_TOWN or _player_is_ai():
		_siege_ai_attacker(c, t, att)
	if not sieges.camps.has(t.id):
		return
	if t.owner != "neutral" and (t.owner != PLAYER_TOWN or _player_is_ai()):
		_siege_ai_defender(c, t)


func _siege_ai_attacker(c: Dictionary, t: Town, att: String) -> void:
	var have: Dictionary = camp_engines(c)
	var miss: Array[String] = SiegeWarfare.missing(t.level("wall"), have, SiegeWarfare.breached(t))
	if (c["queue"] as Array).is_empty():
		for eng: String in miss:
			if build_engine(t.id, eng, att):
				break
		if miss.is_empty() and t.level("wall") >= 2 and int(have.get("catapult", 0)) <= 0 and not SiegeWarfare.breached(t):
			build_engine(t.id, "catapult", att)
	var ok: bool = SiegeWarfare.is_ready(t.level("wall"), have, SiegeWarfare.breached(t))
	var ratio: float = _siege_ratio(_camp_units(c), t, float(c["morale"]))
	var age: float = clock - float(c["start"])
	if SiegeWarfare.assault_now(_siege_personality(att), ratio, ok) \
			or (age >= SiegeWarfare.sub("camp", "max_camp_s", 330.0) and ok and ratio >= 0.9):
		siege_assault(t.id, att)
	elif age >= SiegeWarfare.sub("camp", "max_camp_s", 330.0) + 60.0:
		lift_siege(t.id, att)


func _siege_ai_defender(c: Dictionary, t: Town) -> void:
	var me: String = t.owner
	if not bool(c["archers"]) and _ranged_of(t.units) >= int(SiegeWarfare.sub("defence", "archer_min_ranged", 3)) \
			and not bool(c["starving"]):
		set_wall_archers(t.id, true, me)
	elif bool(c["archers"]) and float(t.stock.get("grain", 0.0)) < float(c["food0"]) * 0.25 and not bool(c["fort"]):
		set_wall_archers(t.id, false, me)
	if not bool(c["oil"]) and oil_block_reason(t.id, me) == "":
		prepare_oil(t.id, me)
	if SiegeWarfare.damaged(t) and not sieges.repairing.has(t.id):
		repair_breach(t.id, me)
	if not bool(c.get("summoned", false)):
		c["summoned"] = true
		for w: Army in armies_of(me):
			if w.engagement_id >= 0 or w.location() == t.id or w.size() < 5 or w.order_locked() \
					or not ops.op_of_army(w.id).is_empty() or not camp_of_army(w.id).is_empty():
				continue
			if w.state in [Army.State.IDLE, Army.State.HALTED, Army.State.DEPLOYED] and w.mode != Army.Mode.RETURN:
				if order_block_reason(w.id, Army.Order.DEFEND_WALLS, t.id) == "":
					issue_order(w.id, Army.Order.DEFEND_WALLS, t.id)
	# The warning already asked for aid; ask again once that cooldown is over.
	if not bool(c["aid_called"]) and clock - float(c["start"]) >= SiegeWarfare.sub("ai", "aid_after_s", 95.0):
		_siege_call_aid(t.id)
	if sally_block_reason(t.id, me) == "":
		var mine: Dictionary = _sally_units(t)
		var w: Army = _sally_army(t, false)
		if w != null:
			mine = w.units
		var ratio: float = AiController.power(mine) / maxf(AiController.power(_camp_units(c)), 1.0)
		if SiegeWarfare.sally_now(ratio, float(c["morale"]), bool(c["starving"])):
			siege_sally(t.id, me)
# --- Issue #214: living chronicle (moments, named heroes, grievances) ---
# Bookkeeping lives in Chronicle (scripts/sim/chronicle.gd); this section turns
# match events into chronicle moments. Event-driven only: no per-tick cost.
# Tuning: data/chronicle.json, GDD section 47.

## A moment was recorded: {"id", "t", "kind", "drama", "text", "owners", ...}.
signal chronicle_moment(entry: Dictionary)
## A commander or company earned a name (hero record, see Chronicle.add_hero).
signal hero_named(hero: Dictionary)

var chronicle := Chronicle.new()


func _chron_reset() -> void:
	chronicle = Chronicle.new()
	chronicle.reset(match_seed)
	for o: String in lords():
		chronicle.note_held(o, towns_held(o))
	if not match_finished.is_connected(_chron_end):
		match_finished.connect(_chron_end)
	if not caravan_ambushed.is_connected(_chron_caravan):
		caravan_ambushed.connect(_chron_caravan)
	if not engagement_ended.is_connected(_chron_engagement):
		engagement_ended.connect(_chron_engagement)


## Great battles: every fight with at least great_battle_units soldiers.
func _chron_engagement(e: Engagement) -> void:
	var n: int = 0
	for k: Variant in e.joined_units:
		for u: String in (e.joined_units[k] as Dictionary):
			n += int(e.joined_units[k][u])
	var cfg: Dictionary = Chronicle.cfg()
	if n < int(cfg.get("great_battle_units", 40)) or e.sides[0].is_empty():
		return
	var att: String = (e.sides[0][0] as Army).owner
	var s: Town = site(e.site_id)
	var def: String = (e.sides[1][0] as Army).owner if not e.sides[1].is_empty() else (s.owner if s != null else "")
	if e.siege and s != null and s.owner == att and def == att:
		def = ""
	var w: int = e.winner_side()
	if w < 0:
		return
	var a: String = att if w == BattleSim.ATTACKER else def
	var b: String = def if w == BattleSim.ATTACKER else att
	if not _chron_real(a) and not _chron_real(b):
		return
	var bonus: float = float(n - int(cfg.get("great_battle_units", 40))) / 10.0 * float(cfg.get("great_battle_bonus_per_10", 2))
	chron("great_battle", a, b, {"n": n, "place": battle_place(e)}, minf(bonus, 40.0))


static func _chron_real(o: String) -> bool:
	return not is_npc_faction(o)


## Name of a lord inside a chronicle line ("the Baron", "the Lord of Ashford").
func chron_name(o: String) -> String:
	if o == PLAYER_TOWN:
		var home: Town = town(PLAYER_TOWN)
		return "the Lord of %s" % home.display_name if home != null else "the Lord"
	if is_npc_faction(o):
		return owner_name(o).to_lower() if owner_name(o) != o else o
	var n: String = owner_name(o)
	return "the " + n.substr(4) if n.begins_with("The ") else n


## Records a moment with `a` as actor and `b` as the other lord.
func chron(kind: String, a: String, b: String = "", vars: Dictionary = {}, bonus: float = 0.0) -> Dictionary:
	var v: Dictionary = vars.duplicate()
	v["a"] = chron_name(a)
	v["b"] = chron_name(b) if b != "" else "their foes"
	var owners: Array = []
	for o: String in [a, b]:
		if _chron_real(o) and not owners.has(o):
			owners.append(o)
	var e: Dictionary = chronicle.record(kind, clock, v, owners, bonus, PLAYER_TOWN)
	if not e.is_empty():
		chronicle_moment.emit(e)
	return e


## Grievance `victim` holds against `culprit` (AI lords only remember).
func _chron_grieve(victim: String, culprit: String, kind: String, vars: Dictionary = {}) -> void:
	if victim == PLAYER_TOWN or not _chron_real(victim) or not _chron_real(culprit):
		return
	chronicle.grieve(victim, culprit, kind, clock, vars)


## Adds a remembered grievance to an AI lord's line to the player.
func _chron_memory(m: Dictionary) -> void:
	if not String(m.get("kind", "")) in ["threat", "taunt", "refuse", "betrayed"]:
		return
	var line: String = chronicle.memory_line(String(m["owner"]), PLAYER_TOWN)
	if line != "":
		m["text"] = "%s %s" % [String(m["text"]), line]
		m["memory"] = true


## "...; and you broke our joint attack at Redmoor" for a refusal reason.
func _chron_reason(reason: String, by: String, against: String) -> String:
	var g: String = chronicle.grievance(by, against)
	return reason if g == "" else "%s; and %s" % [reason, g]


## Hero speech: AI heroes in the lord feed, the player's in the event log.
func _chron_herald(owner: String, text: String) -> void:
	if owner == PLAYER_TOWN:
		log_event(text)
	elif _chron_real(owner) and arc_enabled:
		lord_message.emit(voice.speak(owner, "hero", clock, text))


## Heroes: deeds after a battle; epithets, company names and hero deaths.
func _chron_battle(e: Engagement, a: Army, c: Commander, won: bool, killed: int, fate: String, place: String) -> void:
	var side: int = e.side_of(a)
	var enemy: String = ""
	for o: Army in e.sides[1 - side]:
		enemy = o.owner
		break
	if enemy == "" and side == 0:
		var s: Town = site(e.site_id)
		enemy = s.owner if s != null else ""
	if not Rivalry._real(a.owner):
		return
	var rank: int = Commander.vet_rank(a.veterancy)
	if rank >= Chronicle.company_rank() and chronicle.hero("a%d" % a.id).is_empty():
		var home: Town = site(a.origin)
		var cname: String = Chronicle.company_name(a.id, home.display_name if home != null else "the realm")
		var h: Dictionary = chronicle.add_hero("a%d" % a.id, cname, "", a.owner,
			"%s company of %s" % [Commander.vet_rank_name(a.veterancy), a.name if a.name != "" else "the army"], "company", clock)
		chron("company_named", a.owner, "", {"army": a.name if a.name != "" else "army", "hero": cname, "place": place})
		hero_named.emit(h)
	if c == null:
		return
	var key: String = "c%d" % c.id
	if fate == "killed":
		if chronicle.hero_fell(key, c.fate):
			chron("hero_fell", c.owner, enemy, {"hero": c.hero_name(), "place": place})
			_chron_grieve(c.owner, enemy, "hero_fell", {"hero": c.hero_name(), "place": place})
			_chron_herald(c.owner, "%s has fallen at %s." % [c.hero_name(), place])
		return
	var mine: int = 0
	var theirs: int = 0
	for s: int in 2:
		var n: int = 0
		for o: Army in e.sides[s]:
			for u: String in (e.joined_units.get(o.id, {}) as Dictionary):
				n += int(e.joined_units[o.id][u])
		if s == BattleSim.DEFENDER:
			for u: String in (e.joined_units.get(Engagement.GARRISON_KEY, {}) as Dictionary):
				n += int(e.joined_units[Engagement.GARRISON_KEY][u])
		if s == side:
			mine = n
		else:
			theirs = n
	var ratio: float = float((Chronicle.cfg().get("heroes", {}) as Dictionary).get("outnumbered_ratio", 1.6))
	var outnumbered: bool = mine > 0 and float(theirs) >= float(mine) * ratio
	var captured: bool = won and side == BattleSim.ATTACKER and e.siege and e.sim.captured
	var got: Dictionary = chronicle.note_deeds(c.id, won, side == BattleSim.DEFENDER and e.siege, place, killed,
		outnumbered, captured, fate == "wounded")
	if got.is_empty() or c.epithet != "":
		return
	c.epithet = String(got["epithet"])
	var h2: Dictionary = chronicle.add_hero(key, c.name, c.epithet, c.owner, String(got["deed"]), "commander", clock)
	chron("hero_named", c.owner, "", {"hero": c.hero_name(), "deed": String(got["deed"]), "place": place})
	e.commander_notes.append("%s is now called %s, %s" % [c.name, c.hero_name(), String(got["deed"])])
	_chron_herald(c.owner, "Songs begin of %s, %s." % [c.hero_name(), String(got["deed"])])
	hero_named.emit(h2)


## Siege outcome: a town captured (or a lord's last), or a siege broken.
func _chron_siege(e: Engagement, dest: Town, att_owner: String, def_owner: String, captured: bool) -> void:
	if captured:
		chron("town_captured", att_owner, def_owner, {"place": dest.display_name})
		_chron_grieve(def_owner, att_owner, "town_captured", {"place": dest.display_name})
		if _chron_real(def_owner) and towns_held(def_owner) == 0:
			chron("lord_falls", def_owner, att_owner, {"place": dest.display_name})
		for o: String in [def_owner, att_owner]:
			if not _chron_real(o):
				continue
			var held: int = towns_held(o)
			var k: String = chronicle.note_held(o, held)
			if k != "":
				chron(k, o, "", {"n": held, "place": dest.display_name})
		return
	if e.winner_side() != BattleSim.DEFENDER or not _chron_real(def_owner):
		return
	var relief: bool = false
	for a: Army in e.sides[1]:
		if a.owner != def_owner or a.origin != dest.id:
			relief = true
	var broke: bool = relief or e.breach_age >= 0.0
	if not broke:
		return
	if relief:
		chron("relief", att_owner, def_owner, {"place": dest.display_name})
	else:
		chron("siege_broken", def_owner, att_owner, {"place": dest.display_name})


func _chron_caravan(c: Dictionary, by: String, place: String, taken: bool) -> void:
	var gold: int = int(c.get("gold", 0))
	if not taken or gold < int(Chronicle.cfg().get("caravan_min_gold", 150)):
		return
	var owner: String = String(c.get("owner", ""))
	chron("caravan_lost", owner, by, {"gold": gold, "place": place}, minf(30.0, float(gold) / 50.0))
	_chron_grieve(owner, by, "caravan_lost", {"place": place})


func _chron_end(winner: String, reason: String) -> void:
	var how: Dictionary = {"crowns": "claims the crown of Lumbria", "last_lord": "stands alone as the last lord",
		"time": "holds the most crowns when time runs out", "defeat": "outlasts every rival", "towns": "holds the realm"}
	if winner == "":
		return
	chron("match_end", winner, "", {"thing": String(how.get(reason, "wins the realm")), "place": "minute %d" % int(clock / 60.0)})


## One line on how the realm ended (end-screen scroll and shared text).
func realm_fate() -> String:
	var parts: PackedStringArray = []
	for o: String in lords():
		parts.append("%s %d town%s" % [owner_name(o), towns_held(o), "" if towns_held(o) == 1 else "s"])
	var who: String = owner_name(match_winner) if match_winner != "" else ""
	var head: String = ("%s rule%s Lumbria after %s." % [who, "" if match_winner == PLAYER_TOWN else "s", format_clock(clock)]) \
		if who != "" else "The realm is still contested after %s." % format_clock(clock)
	return "%s Held: %s." % [head, ", ".join(parts)]


## Clipboard text of this match's chronicle.
func chronicle_text() -> String:
	return chronicle.share_text("The Chronicle of Lumbria", realm_fate())


# --- Issue #219: Diplomacy 3 (peace terms, vassals, marriages, hostages) ------
# Bookkeeping and judgement maths live in Accords (scripts/sim/accords.gd);
# this section applies the effects. Tuning: data/accords.json, GDD section 48.

## A lord swore fealty instead of losing its last town (or on demand).
signal vassal_sworn(vassal: String, liege: String)
## A vassal broke free: "rebellion", "bought" or "liege_fell".
signal vassal_freed(vassal: String, liege: String, how: String)


## True when vassalage keeps `a` and `b` apart: liege and vassal, two
## vassals of one liege, or a vassal and a lord its liege is not at war with.
func _vassal_shield(a: String, b: String) -> bool:
	if accords == null or accords.vassals.is_empty() or not _late_real(a) or not _late_real(b):
		return false
	var la: String = accords.liege_of(a)
	var lb: String = accords.liege_of(b)
	if la == b or lb == a or (la != "" and la == lb):
		return true
	if lb != "" and not at_war(lb, a):
		return true
	return la != "" and not at_war(la, b)


func _vassal_shield_reason(a: String, b: String) -> String:
	var la: String = accords.liege_of(a)
	var lb: String = accords.liege_of(b)
	if la == b:
		return "%s is your liege (rebel or buy your freedom in Diplomacy)" % owner_name(b)
	if lb == a:
		return "%s is your vassal" % owner_name(b)
	if lb != "":
		return "%s is a vassal of %s, who is not at war with you" % [owner_name(b), _them_name(lb)]
	return "Your liege %s is not at war with %s" % [owner_name(la), owner_name(b)]


## War score of `me` against `other`, -1 (losing badly) .. 1 (winning).
func war_score(me: String, other: String) -> float:
	return Accords.war_score({"ratio": _power_of(me) / _power_of(other),
		"towns": towns_held(me) - towns_held(other), "crowns": crowns_of(me) - crowns_of(other),
		"grudge": rivalry.grudge(other, me) - rivalry.grudge(me, other)})


## Judgement context for `me` weighing peace `terms` from `from`.
func peace_context(me: String, from: String, terms: Dictionary) -> Dictionary:
	var s: Town = site(String(terms.get("cede", "")))
	return {"me": me, "from": from, "personality": _personality_of(me),
		"greed": float(DiploJudge.personality(_personality_of(me)).get("greed", 1.0)),
		"war_score": war_score(me, from), "reputation": town_life.rep(from),
		"relation": diplomacy.relation(me, from), "grudge": rivalry.grudge(me, from),
		"betrayed_me": treaties.betrayals_by(from, me), "cede_kind": "fort" if s == null or s.is_fort else "town"}


## A site `owner` could cede in a peace: a fort first, else a town that is
## not its last. "" when it has nothing to give.
func cede_candidate(owner: String) -> String:
	for id: String in forts:
		if (forts[id] as Town).owner == owner:
			return id
	if towns_held(owner) >= 2:
		var first: Town = _first_town_of(owner)
		for id: String in town_order:
			if (towns[id] as Town).owner == owner and towns[id] != first:
				return id
	return ""


## Peace terms `me` would put to `other` (owners resolved): the winner asks
## for tribute, a fort and a hostage; the loser offers them.
func peace_terms_for(me: String, other: String) -> Dictionary:
	var ws: float = war_score(me, other)
	var g: int = int(Accords.sec("peace", "tribute_default", 3))
	var t: Dictionary = {}
	var loser: String = ""
	if ws >= 0.25:
		loser = other
		t = {"gold_per_min": g + roundi(ws * 4.0), "payer": other, "payee": me}
		if treaties.betrayals_by(other, me) > 0 or _personality_of(me) == "warlord":
			t["hostage_from"] = other
	elif ws <= -0.25:
		loser = me
		t = {"gold_per_min": g, "payer": me, "payee": other, "hostage_from": me}
	if loser != "" and absf(ws) >= 0.6:
		var c: String = cede_candidate(loser)
		if c != "":
			t["cede"] = c
			t["cede_from"] = loser
			t["cede_name"] = site(c).display_name
	if not trade_roads.embargo(me, other).is_empty() and loser == me:
		t["lift_by"] = me
	elif not trade_roads.embargo(other, me).is_empty():
		t["lift_by"] = other
	return t


## The player's counter to a peace offer: nothing ceded by the player, no
## hostage from the player and half the tribute they would pay.
func counter_peace_terms(terms: Dictionary) -> Dictionary:
	var t: Dictionary = terms.duplicate(true)
	if String(t.get("cede_from", "")) == PLAYER_TOWN:
		for k: String in ["cede", "cede_from", "cede_name"]:
			t.erase(k)
	if String(t.get("hostage_from", "")) == PLAYER_TOWN:
		t.erase("hostage_from")
	if String(t.get("payer", "")) == PLAYER_TOWN:
		t["gold_per_min"] = int(t.get("gold_per_min", 0)) / 2
		if int(t["gold_per_min"]) <= 0:
			for k: String in ["gold_per_min", "payer", "payee"]:
				t.erase(k)
	return t


func _accords_block_reason(from: String, to: String, kind: String, terms: Dictionary) -> String:
	if accords.liege_of(from) == to or accords.liege_of(to) == from:
		return "A vassal and its liege sign no treaties"
	if kind == "marriage":
		if not accords.marriage_of(from).is_empty():
			return "%s already married" % ("You are" if from == PLAYER_TOWN else owner_name(from) + " is")
		if not accords.marriage_of(to).is_empty():
			return "%s is already married" % owner_name(to)
		if at_war(from, to):
			return "At war with %s (make peace first)" % owner_name(to)
		var need: int = int(Accords.sec("marriage", "min_relation", 15))
		if diplomacy.relation(from, to) < need:
			return "Needs relation +%d" % need
		return ""
	if not at_war(from, to):
		return "Not at war with %s" % owner_name(to)
	if at_peace(from, to):
		return "Already at peace with %s" % owner_name(to)
	var t: Dictionary = _resolve_terms(terms, from, to)
	var c: String = String(t.get("cede", ""))
	if c != "":
		var s: Town = site(c)
		var giver: String = String(t.get("cede_from", ""))
		if s == null or s.owner != giver or (giver != from and giver != to) or (not s.is_fort and towns_held(giver) < 2):
			return "Can't cede that"
	var g: int = int(t.get("gold_per_min", 0))
	if g > 0:
		var payer: Town = _first_town_of(String(t.get("payer", "")))
		if payer == null or Treasury.gold(payer) < g:
			return "Needs %d gold for the tribute" % g
	var hf: String = String(t.get("hostage_from", ""))
	if hf != "" and accords.held_by(to if hf == from else from).size() >= int(Accords.sec("hostage", "max_held", 3)):
		return "No room for another hostage"
	return ""


## Applies a new peace or marriage treaty's terms.
func _accords_begin(t: Dictionary) -> void:
	var a: String = String(t["a"])
	var b: String = String(t["b"])
	var terms: Dictionary = t["terms"]
	if String(t["kind"]) == "marriage":
		var m: Dictionary = accords.add_marriage(a, b, int(t["id"]), clock)
		var names: Array = m["names"]
		chron("marriage", a, b, {"thing": "%s weds %s" % [String(names[0]), String(names[1])]})
		for o: String in [a, b]:
			_accords_say(o, "marriage")
		return
	var c: String = String(terms.get("cede", ""))
	if c != "":
		var giver: String = String(terms.get("cede_from", ""))
		_accords_cede(c, giver, Treaties.partner(t, giver))
	var lb: String = String(terms.get("lift_by", ""))
	if lb != "":
		lift_embargo(lb, Treaties.partner(t, lb))
	var hf: String = String(terms.get("hostage_from", ""))
	if hf != "":
		var h: Dictionary = accords.add_hostage(hf, Treaties.partner(t, hf), int(t["id"]), clock)
		if Treaties.involves(t, PLAYER_TOWN):
			log_event("%s goes to %s as a hostage for the peace" % [String(h["name"]).capitalize(), _them_name(String(h["holder"]))])
	accords.bump("peace_deals")
	var pt: Dictionary = accords.stats.get("peace_terms", {})
	for k: String in Accords.term_kinds(terms):
		pt[k] = int(pt.get(k, 0)) + 1
	accords.stats["peace_terms"] = pt
	# The war is over: old grudges cool by half.
	for pair: Array in [[a, b], [b, a]]:
		var row: Dictionary = rivalry.grudges.get(String(pair[0]), {})
		if row.has(String(pair[1])):
			row[String(pair[1])] = float(row[String(pair[1])]) * 0.5
	var text: String = Treaties.describe_terms(terms, _them_name).trim_prefix(": ")
	chron("peace_signed", a, b, {"thing": text if text != "" else "no terms"})
	for o: String in [a, b]:
		_accords_say(o, "peace")


## Hands `site_id` from `from` to `to` as a peace term (keeps its buildings;
## the garrison walks home).
func _accords_cede(site_id: String, from: String, to: String) -> void:
	var s: Town = site(site_id)
	if s == null or s.owner != from:
		return
	var back: Dictionary = s.units.duplicate()
	var home: Town = _first_town_of(to)
	s.owner = to
	if roads != null:
		roads.invalidate_routes("ownership")
	s.color = home.color if home != null else s.color
	s.units = {}
	s.away = {}
	s.queue.clear()
	s.training.clear()
	s.research_queue.clear()
	s.production_mult = production_mult_for(to)
	var fh: Town = _first_town_of(from)
	if fh != null:
		Town.add_units(fh.units, back)
	update_production_bonuses()
	_rehome_orphans(site_id, from)
	if not s.is_fort:
		town_life.forget_town(site_id)
	if arc_enabled:
		_late_captured(site_id, from, to)
	site_captured.emit(site_id, to)
	player_town_id()
	log_event("%s cedes %s to %s" % [_them_name(from).capitalize(), s.display_name, _them_name(to)])


## A peace or a guaranteed treaty was broken by `by`.
func _accords_broken(t: Dictionary, by: String, victim: String) -> void:
	var kind: String = String(t["kind"])
	if kind == "peace" or kind == "marriage":
		var mult: float = Accords.sec(kind, "break_rep_mult", 2.0)
		for i: int in maxi(0, roundi(mult) - 1):
			_life_rep(by, "betrayal")
	if kind == "peace":
		accords.bump("peace_breaks")
		rivalry.hurt_by(victim, by, maxf(0.0, Accords.sec("peace", "break_grudge", 8.0) - Treaties.sub("betrayal", "grudge", 6.0)))
		var extra: int = int(Accords.sec("peace", "break_relation_others", -40)) - int(Treaties.sub("betrayal", "relation_others", -25))
		for o: String in lords():
			if o != by and o != victim:
				diplomacy.change(by, o, extra)
		chron("peace_broken", by, victim)
	if kind == "marriage":
		accords.end_marriage(int(t["id"]))
	for h: Dictionary in accords.hostages_of_treaty(int(t["id"])):
		h["treaty_id"] = -1
		if String(h["giver"]) != by:
			_hostage_fate(h, false)
		elif String(h["holder"]) != PLAYER_TOWN or _player_is_ai():
			_hostage_fate(h, Accords.should_execute(_personality_of(String(h["holder"])), accords.rng.randf()))
		else:
			log_event("%s broke the treaty: their hostage %s is yours to judge (Diplomacy)" % [owner_name(by), String(h["name"])])


## Executes (or releases) a hostage: a chronicle moment either way.
func _hostage_fate(h: Dictionary, execute: bool) -> void:
	accords.hostages.erase(h)
	var holder: String = String(h["holder"])
	var giver: String = String(h["giver"])
	if execute:
		accords.bump("executed")
		town_life.add_rep(holder, Accords.sec("hostage", "execute_rep", -10.0))
		rivalry.hurt_by(giver, holder, 3.0)
		chron("hostage_executed", holder, giver, {"hero": String(h["name"])})
		_accords_say(holder, "execute")
	else:
		accords.bump("released")
		town_life.add_rep(holder, Accords.sec("hostage", "release_rep", 6.0))
		diplomacy.change(holder, giver, 5)
		chron("hostage_released", holder, giver, {"hero": String(h["name"])})
		_accords_say(holder, "release")
	town_life_changed.emit()
	treaties_changed.emit()


func hostage_block_reason(holder: String, id: int) -> String:
	var h: Dictionary = accords.hostage(id)
	if h.is_empty() or String(h["holder"]) != holder:
		return "No such hostage"
	return ""


## The holder executes a hostage. Under a live treaty this breaks it.
func execute_hostage(holder: String, id: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("execute_hostage", [holder, id])
	if hostage_block_reason(holder, id) != "":
		return false
	var h: Dictionary = accords.hostage(id)
	var tid: int = int(h["treaty_id"])
	h["treaty_id"] = -1
	if tid >= 0 and not treaties.treaty(tid).is_empty():
		break_treaty(holder, tid)
	_hostage_fate(h, true)
	return true


## The holder sends a hostage home (the treaty stays, without its guarantee).
func release_hostage(holder: String, id: int) -> bool:
	var _cmd_guard: RefCounted = _record_command("release_hostage", [holder, id])
	if hostage_block_reason(holder, id) != "":
		return false
	_hostage_fate(accords.hostage(id), false)
	return true


## Crowns from vassals and a marriage.
func accords_crowns(o: String) -> int:
	if accords == null:
		return 0
	var n: int = accords.vassal_crowns(o)
	if not accords.marriage_of(o).is_empty():
		n += int(Accords.sec("marriage", "crowns", 1))
	return n


func _accords_target_bias(owner: String, target: String) -> float:
	if accords == null:
		return 1.0
	var b: float = 1.0
	var liege: String = accords.liege_of(owner)
	if liege != "" and target != liege and at_war(liege, target):
		b *= Accords.sec("vassal", "liege_war_bias", 1.6)
	for c: Dictionary in accords.claims_of(owner):
		var s: Town = site(String(c["site"]))
		if s != null and s.owner == target:
			b *= Accords.sec("marriage", "claim_bias", 1.8)
			break
	return b


## Called when `att_owner` is about to take `def_owner`'s last town: the
## beaten lord swears fealty instead when the victor accepts. True = spared.
func _accords_spare(dest: Town, def_owner: String, att_owner: String) -> bool:
	if not arc_enabled or match_over or not campaign.allows("diplomacy") or dest.is_fort:
		return false
	if not _late_real(def_owner) or not _late_real(att_owner) or dest.owner != def_owner or towns_held(def_owner) != 1:
		return false
	if accords.is_vassal(def_owner) or accords.is_vassal(att_owner):
		return false
	if int(accords.kneels.get(def_owner, 0)) >= int(Accords.sec("vassal", "max_kneels", 2)):
		return false
	# The player (or the bot playing for them) takes the town they marched on.
	if att_owner == PLAYER_TOWN:
		return false
	if def_owner == PLAYER_TOWN and Accords.sec("vassal", "player_kneels", 1.0) <= 0.0:
		return false
	if not Accords.accepts_fealty(_personality_of(att_owner), accords.rng.randf()):
		return false
	accords.bump("spared")
	swear_fealty(def_owner, att_owner, dest.display_name)
	return true


## `vassal` becomes `liege`'s vassal: tribute, the liege's wars, protection.
func swear_fealty(vassal: String, liege: String, place: String = "") -> void:
	for v: String in accords.vassals_of(vassal):
		_free_vassal(v, "liege_fell")
	for t: Dictionary in treaties.between(vassal, liege):
		treaties.remove(t)
		if String(t["kind"]) == "alliance":
			diplomacy.break_alliance(vassal, liege)
		for h: Dictionary in accords.hostages_of_treaty(int(t["id"])):
			h["treaty_id"] = -1
	accords.make_vassal(vassal, liege, clock)
	diplomacy.change(vassal, liege, 10)
	_accords_recall()
	chron("fealty", vassal, liege, {"place": place if place != "" else "court"})
	_accords_say(liege, "fealty")
	_accords_say(vassal, "kneel")
	if vassal == PLAYER_TOWN:
		log_event("You swear fealty to %s and keep %s. You pay %d gold/min and fight only their wars; buy your freedom or rebel in Diplomacy." % [
			owner_name(liege), place, int(Accords.sec("vassal", "tribute_gold_per_min", 4))])
	else:
		log_event("%s swears fealty to %s%s" % [owner_name(vassal), _them_name(liege), " at %s" % place if place != "" else ""])
	vassal_sworn.emit(vassal, liege)
	treaties_changed.emit()
	diplomacy_changed.emit()


## Attacks that vassalage now forbids turn home.
func _accords_recall() -> void:
	for ar: Army in armies:
		if (ar.mode == Army.Mode.RAID or ar.mode == Army.Mode.CAPTURE) and ar.engagement_id < 0:
			var dest: Town = site(ar.order_target if ar.order_target != "" else ar.target)
			if dest != null and _late_real(dest.owner) and _vassal_shield(ar.owner, dest.owner) \
					and order_block_reason(ar.id, Army.Order.RETURN) == "":
				issue_order(ar.id, Army.Order.RETURN)


func _free_vassal(vassal: String, how: String) -> void:
	var liege: String = accords.free_vassal(vassal)
	if liege == "":
		return
	match how:
		"rebellion":
			accords.bump("rebellions")
			rivalry.hurt_by(liege, vassal, Accords.sec("vassal", "rebel_grudge", 4.0))
			diplomacy.change(vassal, liege, int(Accords.sec("vassal", "rebel_relation", -40)))
			chron("rebellion", vassal, liege)
			_accords_say(vassal, "rebel")
			_arc_say("%s %s against %s!" % [_them_name(vassal).capitalize(), "rise" if vassal == PLAYER_TOWN else "rises", _them_name(liege)])
		"bought":
			accords.bump("independence")
			chron("independence", vassal, liege, {"gold": int(Accords.sec("vassal", "buyout_gold", 400))})
			log_event("%s %s freedom from %s" % [_them_name(vassal).capitalize(), "buy your" if vassal == PLAYER_TOWN else "buys its", _them_name(liege)])
		_:
			accords.bump("independence")
			log_event("%s %s free: %s has fallen" % [_them_name(vassal).capitalize(), "are" if vassal == PLAYER_TOWN else "is", _them_name(liege)])
	vassal_freed.emit(vassal, liege, how)
	treaties_changed.emit()
	diplomacy_changed.emit()


## "" when vassal `o` may break free by `how` ("buy" or "rebel").
func independence_block_reason(o: String, how: String) -> String:
	if not accords.is_vassal(o):
		return "You are no one's vassal" if o == PLAYER_TOWN else "Not a vassal"
	var liege: String = accords.liege_of(o)
	if how == "buy":
		var need: int = int(Accords.sec("vassal", "buyout_gold", 400))
		var wait: float = float(accords.vassals[o]["since"]) + Accords.sec("vassal", "buyout_min_s", 180.0) - clock
		if wait > 0.0:
			return "Your liege refuses for another %ds" % ceili(wait)
		var t: Town = _first_town_of(o)
		if t == null or Treasury.gold(t) < need:
			return "Needs %d gold" % need
		return ""
	var ratio: float = _power_of(o) / _power_of(liege)
	if ratio < Accords.sec("vassal", "independence_ratio", 0.9) and town_life.rep(liege) > Accords.sec("vassal", "rebel_rep", -25.0):
		return "Too weak to rebel: %d%% of %s's power (need %d%%, or a hated liege)" % [roundi(ratio * 100.0), owner_name(liege),
			roundi(Accords.sec("vassal", "independence_ratio", 0.9) * 100.0)]
	return ""


func buy_independence(o: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("buy_independence", [o])
	if independence_block_reason(o, "buy") != "":
		return false
	var liege: String = accords.liege_of(o)
	var need: int = int(Accords.sec("vassal", "buyout_gold", 400))
	Treasury.pay(_first_town_of(o), need)
	var lt: Town = _first_town_of(liege)
	if lt != null:
		Treasury.add(lt, need)
	_free_vassal(o, "bought")
	return true


## The vassal rises against its liege: free, with a war on its hands.
func declare_independence(o: String) -> bool:
	var _cmd_guard: RefCounted = _record_command("declare_independence", [o])
	if independence_block_reason(o, "rebel") != "":
		return false
	_free_vassal(o, "rebellion")
	return true


## "" when `from` may demand that `to` swear fealty.
func fealty_block_reason(from: String, to: String) -> String:
	if not campaign.allows("diplomacy") or match_over:
		return "Not now"
	if from == to or not _late_real(to) or towns_held(to) == 0 or towns_held(from) == 0:
		return "No such lord"
	if accords.is_vassal(from):
		return "A vassal has no vassals"
	if accords.is_vassal(to):
		return "%s is already a vassal" % owner_name(to)
	if not at_war(from, to):
		return "Not at war with %s" % owner_name(to)
	if int(accords.kneels.get(to, 0)) >= int(Accords.sec("vassal", "max_kneels", 2)):
		return "%s will never kneel again" % owner_name(to)
	if war_score(from, to) < 0.5:
		return "Win the war first (war score %+d%%)" % roundi(war_score(from, to) * 100.0)
	return ""


## `to` accepts fealty when it is losing badly, or down to one town.
func _accepts_fealty_demand(to: String, from: String) -> bool:
	var ws: float = war_score(to, from)
	return ws <= -0.6 or (ws <= -0.4 and towns_held(to) == 1)


## Demands fealty. An AI (or the bot player) answers now; a human player
## gets a proposal card. {"accepted", "reason"} (+ "pending").
func demand_fealty(from: String, to: String) -> Dictionary:
	var _cmd_guard: RefCounted = _record_command("demand_fealty", [from, to])
	var block: String = fealty_block_reason(from, to)
	if block != "":
		return {"accepted": false, "reason": block}
	if to == PLAYER_TOWN and not _player_is_ai():
		var text: String = "swear fealty to %s: keep your town, pay %d gold/min and fight their wars" % [owner_name(from),
			int(Accords.sec("vassal", "tribute_gold_per_min", 4))]
		var p: Dictionary = treaties.add_proposal("fealty", from, to, {}, clock, text)
		log_event("%s demands that you %s" % [owner_name(from), text])
		proposal_received.emit(p)
		treaties_changed.emit()
		return {"accepted": false, "pending": p, "reason": "Waiting for your answer"}
	if not _accepts_fealty_demand(to, from):
		if from == PLAYER_TOWN:
			_lord_say(to, "refuse", {}, true)
		return {"accepted": false, "reason": "%s would rather fight on" % owner_name(to)}
	swear_fealty(to, from)
	return {"accepted": true, "reason": "Kneels"}


func _answer_fealty_card(p: Dictionary, answer: String) -> Dictionary:
	var from: String = String(p["from"])
	if answer == "accept":
		if fealty_block_reason(from, PLAYER_TOWN) != "":
			return {"ok": false, "text": "Too late to kneel"}
		swear_fealty(PLAYER_TOWN, from)
		return {"ok": true, "text": "You swear fealty to %s" % owner_name(from)}
	diplomacy.change(from, PLAYER_TOWN, -3)
	return {"ok": true, "text": "You refuse to kneel to %s" % owner_name(from)}


## Inheritance claims, vassals of a fallen lord, claims fulfilled.
func _accords_captured(site_id: String, old_owner: String, new_owner: String) -> void:
	if accords == null:
		return
	var s: Town = site(site_id)
	var place: String = s.display_name if s != null else site_id
	if not accords.settle_claim(new_owner, site_id).is_empty():
		accords.bump("claims_won")
		chron("claim_won", new_owner, old_owner, {"place": place})
	if not _late_real(old_owner) or towns_held(old_owner) > 0:
		return
	if int(accords.kneels.get(old_owner, 0)) > 0:
		accords.bump("rebels_crushed")
	if accords.is_vassal(old_owner):
		accords.free_vassal(old_owner)
	for v: String in accords.vassals_of(old_owner):
		_free_vassal(v, "liege_fell")
	var spouse: String = accords.spouse_of(old_owner)
	if spouse == "" or towns_held(spouse) == 0:
		return
	var m: Dictionary = accords.marriage_of(old_owner)
	var got: PackedStringArray = []
	for id: String in forts:
		if (forts[id] as Town).owner == old_owner:
			got.append(forts[id].display_name)
			_accords_cede(id, old_owner, spouse)
	if new_owner != spouse:
		accords.add_claim(spouse, old_owner, site_id)
		got.append("a claim on %s" % place)
	accords.bump("inheritances")
	accords.end_marriage(int(m["treaty_id"]))
	var t: Dictionary = treaties.treaty(int(m["treaty_id"]))
	if not t.is_empty():
		treaties.remove(t)
	chron("inheritance", spouse, old_owner, {"thing": ", ".join(got) if not got.is_empty() else "the family name"})
	if spouse == PLAYER_TOWN or old_owner == PLAYER_TOWN:
		log_event("%s %s the inheritance of %s: %s" % [_them_name(spouse).capitalize(), "claim" if spouse == PLAYER_TOWN else "claims",
			owner_name(old_owner), ", ".join(got)])
	treaties_changed.emit()


func _accords_say(owner: String, kind: String) -> void:
	if owner == PLAYER_TOWN or not _late_real(owner) or not arc_enabled or not campaign.allows("diplomacy"):
		return
	var text: String = Accords.line(owner, kind, accords.rng.randi())
	if text == "":
		return
	var m: Dictionary = voice.speak(owner, "d3_" + kind, clock, text.replace("{player}", "my lord"))
	_chron_memory(m)
	lord_message.emit(m)


func _accords_step(dt: float) -> void:
	# Hostages and marriages whose treaty ended (expiry, default, void).
	for h: Dictionary in accords.hostages.duplicate():
		if int(h["treaty_id"]) >= 0 and treaties.treaty(int(h["treaty_id"])).is_empty():
			h["treaty_id"] = -1
			_hostage_fate(h, false)
	for m: Dictionary in accords.marriages.duplicate():
		if treaties.treaty(int(m["treaty_id"])).is_empty():
			accords.marriages.erase(m)
	var rate: float = Accords.sec("vassal", "tribute_gold_per_min", 4.0)
	for v: String in accords.vassals.keys():
		var liege: String = accords.liege_of(v)
		if towns_held(v) == 0:
			accords.free_vassal(v)
			continue
		if towns_held(liege) == 0:
			_free_vassal(v, "liege_fell")
			continue
		var rec: Dictionary = accords.vassals[v]
		rec["acc"] = float(rec["acc"]) + rate * dt / 60.0
		var vt: Town = _first_town_of(v)
		var lt: Town = _first_town_of(liege)
		while float(rec["acc"]) >= 1.0:
			rec["acc"] = float(rec["acc"]) - 1.0
			if not Treasury.pay(vt, 1):
				rec["acc"] = 0.0
				break
			Treasury.add(lt, 1)
			accords.bump("tribute_gold")
	if not ai_enabled:
		return
	for v: String in _arc_ai_owners():
		if not accords.is_vassal(v) or clock < float(accords.next_rebel.get(v, 0.0)):
			continue
		accords.next_rebel[v] = clock + Accords.sec("vassal", "rebel_check_s", 60.0)
		var since: float = float(accords.vassals[v]["since"])
		var liege: String = accords.liege_of(v)
		if clock - since >= Accords.sec("vassal", "rebel_min_s", 240.0) and Accords.should_rebel(_personality_of(v),
				_power_of(v) / _power_of(liege), town_life.rep(liege), accords.rng.randf()):
			_free_vassal(v, "rebellion")
	if clock < Accords.sec("peace", "ai_first_s", 300.0):
		return
	for me: String in _arc_ai_owners():
		if clock >= float(accords.next_peace.get(me, 0.0)):
			accords.next_peace[me] = clock + Accords.sec("peace", "ai_every_s", 90.0) * (0.75 + accords.rng.randf() * 0.5)
			_ai_peace(me)
		if clock >= float(accords.next_marriage.get(me, Accords.sec("marriage", "ai_first_s", 360.0))):
			accords.next_marriage[me] = clock + Accords.sec("marriage", "ai_every_s", 150.0) * (0.75 + accords.rng.randf() * 0.5)
			_ai_marriage(me)


## An AI at war seeks peace on terms it likes, or demands fealty.
func _ai_peace(me: String) -> void:
	if accords.is_vassal(me):
		return
	var best: String = ""
	var best_s: float = Accords.sec("peace", "ai_desire_at", 0.3)
	var best_terms: Dictionary = {}
	for other: String in lords():
		if other == me or towns_held(other) == 0 or not at_war(me, other) or at_peace(me, other):
			continue
		if other == PLAYER_TOWN and clock < treaties.next_player_proposal and not _player_is_ai():
			continue
		if fealty_block_reason(me, other) == "" and _power_of(me) / _power_of(other) >= Accords.sec("vassal", "ai_demand_ratio", 2.5) \
				and accords.rng.randf() < 0.3 * Accords.trait_of(_personality_of(me), "demand", 1.0):
			if other == PLAYER_TOWN:
				treaties.next_player_proposal = clock + Treaties.num("player_proposal_gap_s", 150.0)
			demand_fealty(me, other)
			return
		var terms: Dictionary = peace_terms_for(me, other)
		if treaty_block_reason(me, other, "peace", terms) != "":
			continue
		# My desire: how I would judge these terms if `other` offered them.
		var s: float = float(Accords.evaluate_peace(terms, peace_context(me, other, terms))["score"])
		if s > best_s:
			best = other
			best_s = s
			best_terms = terms
	if best == "":
		return
	accords.bump("peace_offers")
	if best == PLAYER_TOWN:
		treaties.next_player_proposal = clock + Treaties.num("player_proposal_gap_s", 150.0)
	var r: Dictionary = propose_treaty(me, best, "peace", best_terms)
	if not bool(r.get("accepted", false)) and not r.has("pending"):
		accords.bump("peace_refused")


## An AI arranges a marriage by personality with its best-liked lord.
func _ai_marriage(me: String) -> void:
	if not accords.marriage_of(me).is_empty() or accords.is_vassal(me):
		return
	if accords.rng.randf() >= clampf(0.5 + Accords.trait_of(_personality_of(me), "marriage", 0.0), 0.0, 1.0):
		return
	var best: String = ""
	var best_s: float = Accords.sec("marriage", "ai_desire_at", 0.4)
	for other: String in lords():
		if other == me or towns_held(other) == 0 or treaty_block_reason(me, other, "marriage") != "":
			continue
		if other == PLAYER_TOWN and clock < treaties.next_player_proposal and not _player_is_ai():
			continue
		var s: float = float(Accords.evaluate_marriage(diplo_context(me, other, "marriage", {}))["score"])
		if s > best_s:
			best = other
			best_s = s
	if best == "":
		return
	if best == PLAYER_TOWN:
		treaties.next_player_proposal = clock + Treaties.num("player_proposal_gap_s", 150.0)
	propose_treaty(me, best, "marriage")


# --- Issue #217: fixed ticks, state hash, replays ---------------------------

## Emitted every HASH_EVERY_TICKS ticks (10 s of sim time) with the state hash.
signal state_hashed(tick: int, state_hash: String)
## A replay reached its recorded end tick (`matched` = same end-state hash).
signal replay_finished(matched: bool)

## The fixed simulation step (game seconds). Live play, the harness, tests
## and replays all advance the world in whole ticks.
const TICK := 0.1
## 100 ticks = 10 s of sim time between state hashes.
const HASH_EVERY_TICKS := 100
const MAX_TICKS_PER_FRAME := 64
## Replay speeds (1x / 4x / 16x).
const REPLAY_SPEEDS: Array[float] = [1.0, 4.0, 16.0]

## Fixed ticks run since the match started (saved; commands are stamped with it).
var tick_count: int = 0
var _tick_acc: float = 0.0
var _in_step: bool = false
var _cmd_depth: int = 0
## The recording of this match (saved with the match so a loaded game keeps it).
var recorder: Replay = Replay.new()
## The replay being played back (spectator mode), or null.
var playback: Replay = null
## State hashes of this session, one per HASH_EVERY_TICKS ticks.
var hash_trace: Array[String] = []
## Harness --hash-trace: print every hash.
var hash_trace_print: bool = false


## Releases the command depth when the recorded API call returns.
class CommandGuard extends RefCounted:
	var game: Object

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and game != null:
			game.set("_cmd_depth", int(game.get("_cmd_depth")) - 1)


func _reset_determinism(mission_id: String, skip_story: bool) -> void:
	tick_count = 0
	_tick_acc = 0.0
	hash_trace.clear()
	# A new match ends any replay; start_replay() sets playback after this.
	playback = null
	recorder = Replay.new()
	recorder.seed_value = match_seed
	recorder.difficulty = difficulty
	recorder.ai_count = ai_count
	recorder.mission_id = mission_id
	recorder.skip_story = skip_story


## Records a player command (a public API call made outside the sim step and
## not nested in another recorded call). Returns a guard that must stay in a
## local until the call returns.
func _record_command(cmd: String, args: Array) -> RefCounted:
	if _cmd_depth == 0 and not _in_step and playback == null and recorder != null and not match_over:
		recorder.add(tick_count, clock, cmd, args)
	_cmd_depth += 1
	var g := CommandGuard.new()
	g.game = self
	return g


## Hash of the canonical simulation state (sorted keys; see StateHash).
func state_hash() -> String:
	return StateHash.of(self)


## Advances exactly one fixed tick: due replay commands, the sim, and the
## 10 s state hash.
func advance_tick() -> void:
	if tick_count == 0 and recorder != null and playback == null and recorder.flags.is_empty():
		recorder.map_style = map_style
		recorder.map_size = map_size
		recorder.flags = {"ai_enabled": ai_enabled, "arc_enabled": arc_enabled}
	if playback != null:
		_apply_due_commands()
	var was_over: bool = match_over
	step(TICK)
	tick_count += 1
	if playback != null and playback.end_tick >= 0 and tick_count >= playback.end_tick and not match_over:
		paused = true
		_finish_replay()
	if tick_count % HASH_EVERY_TICKS == 0:
		var h: String = state_hash()
		hash_trace.append(h)
		if recorder != null and playback == null:
			recorder.hashes.append(h)
		if hash_trace_print:
			print("hash tick=%d t=%ds %s" % [tick_count, tick_count / 10, h])
		state_hashed.emit(tick_count, h)
	if match_over and not was_over:
		_on_match_finished()


## Runs `n` fixed ticks (tests and the harness).
func advance_ticks(n: int) -> void:
	for i: int in n:
		advance_tick()


func _on_match_finished() -> void:
	if playback != null:
		_finish_replay()
		return
	if recorder == null:
		return
	recorder.end_tick = tick_count
	recorder.end_hash = state_hash()
	recorder.save()


## Saves the recording of the match so far (end = now). Returns the path.
func save_replay() -> String:
	if recorder == null:
		return ""
	recorder.end_tick = tick_count
	recorder.end_hash = state_hash()
	return recorder.save()


func _apply_due_commands() -> void:
	while playback.cursor < playback.commands.size():
		var c: Dictionary = playback.commands[playback.cursor]
		if int(c["tick"]) > tick_count:
			break
		playback.cursor += 1
		var cmd: String = String(c["cmd"])
		if has_method(cmd):
			callv(cmd, Replay.decode_args(c))


## Starts a new match from `r` in spectator mode. The caller opens the match
## scene; ticks then apply the recorded commands on their ticks.
func start_replay(r: Replay) -> void:
	playback = null
	if r.mission_id != "":
		new_game(r.seed_value, r.difficulty, r.ai_count, r.map_style, r.map_size, r.mission_id, r.skip_story)
	else:
		new_game(r.seed_value, r.difficulty, r.ai_count, r.map_style, r.map_size)
	recorder = null
	playback = r
	playback.cursor = 0
	ai_enabled = bool(r.flags.get("ai_enabled", true))
	arc_enabled = bool(r.flags.get("arc_enabled", true))
	speed = REPLAY_SPEEDS[0]
	paused = false


## Spectator mode: a replay is playing (the HUD shows but takes no orders).
func is_spectating() -> bool:
	return playback != null


func stop_replay() -> void:
	playback = null


## Runs a replay headless to its end tick. Returns the final state hash.
func run_replay(r: Replay) -> String:
	start_replay(r)
	paused = true
	while tick_count < r.end_tick and not match_over:
		advance_tick()
	if not match_over:
		_finish_replay()
	return state_hash()


func _finish_replay() -> void:
	if playback == null:
		return
	var matched: bool = playback.end_hash == "" or state_hash() == playback.end_hash
	if not matched:
		push_warning("Replay desync: end hash %s, recorded %s" % [state_hash(), playback.end_hash])
	replay_finished.emit(matched)

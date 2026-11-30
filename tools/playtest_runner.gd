class_name PlaytestRunner
extends RefCounted
## Headless AI-vs-AI playtest runner (tools/playtest.gd is the CLI shell).
##
## Plays full matches through the real Game autoload and AiController, steps
## the simulation as fast as the game does, and samples economy, army, combat,
## raid and market telemetry. It is a plain RefCounted so the smoke test can
## call it without starting a second SceneTree.
##
## The player town is driven by an AiController added to Game.ai (there is no
## production flag for a player AI), so all four towns play to win. Set
## `player_ai = false` to leave the player idle instead.

const DEFAULT_SEED_BASE := 1000

var sample_every_s: float = 60.0
var player_ai: bool = true
## Issue #182: "ai" (AiController), "idle" or "human_like" (HumanLikePlayer).
var player_mode: String = "ai"
## Gap (s) with no meaningful event for the player that counts as boring.
var boring_gap_s: float = 240.0
var difficulty: String = "normal"
## Issue #164: run crowns / world events / rivalry, and the crown time limit (min, 0 = none).
var match_arc: bool = true
var time_limit_min: int = 45
var seed_base: int = DEFAULT_SEED_BASE
var map_style: String = MapGen.CLASSIC
## Issue #217 (--hash-trace): step in fixed Game.TICK ticks and print the
## state hash every 10 s of sim time (also kept in the run's "hashes").
var hash_trace: bool = false
## Challenge 1: "" = data/ai.json planner.mode, else legacy / utility.
var planner_mode: String = ""
## Challenge 1 (--ai-trace): print goal / score lines from every planner tick.
var ai_trace: bool = false

var _role_cache: Dictionary = {}
## Autoloads are looked up at call time: a --script main loop compiles global
## classes before the autoload identifiers are registered.
var _game_node: Node = null
var _defs_node: Node = null
var _report: Dictionary = {}
var _cur: Dictionary = {}
var _connected: bool = false


static func valid_map_style(style: String) -> bool:
	return style in MapGen.STYLES


## Runs `count` matches of `minutes` game minutes each and returns the report.
func run(count: int = 6, minutes: float = 30.0) -> Dictionary:
	if not _connected:
		_connect()
	_report = {
		"meta": {
			"generated_at": int(Time.get_unix_time_from_system()),
			"godot": String(Engine.get_version_info().get("string", "")),
			"seed_base": seed_base,
			"seeds": [],
			"minutes": minutes,
			"sample_every_s": sample_every_s,
			"player_ai": player_ai,
			"player_mode": _mode(),
			"difficulty": difficulty,
			"map_style": map_style,
			"planner": planner_mode if planner_mode != "" else "config",
		},
		"aggregate": {},
		"human": {},
		"runs": [],
	}
	for i: int in count:
		var seed_value: int = seed_base + i
		(_report["meta"]["seeds"] as Array).append(seed_value)
		var run_data: Dictionary = _run_seed(seed_value, minutes)
		(_report["runs"] as Array).append(run_data)
		_report["aggregate"] = _aggregate()
		_report["human"] = human_aggregate(_report["runs"])
	return _report


## Disconnects the Game signals. Call it when the runner is done.
func shutdown() -> void:
	if not _connected:
		return
	for sig: String in ["unit_deserted", "training_finished", "build_finished", "combat_hit",
			"engagement_ended", "site_captured", "raid_launched", "tile_raided", "trade_completed",
			"engagement_started", "raid_incoming", "capture_incoming", "crowns_changed", "quiet_event",
			"world_event_started", "march_ordered"]:
		var cb: Callable = Callable(self, "_on_" + sig)
		if _g().is_connected(sig, cb):
			_g().disconnect(sig, cb)
	if _g().order_book != null and _g().order_book.is_connected("trade_filled", Callable(self, "_on_market_fill")):
		_g().order_book.trade_filled.disconnect(Callable(self, "_on_market_fill"))
	_connected = false


func _g() -> Node:
	if _game_node == null:
		_game_node = (Engine.get_main_loop() as SceneTree).root.get_node("Game")
	return _game_node


func _d() -> Node:
	if _defs_node == null:
		_defs_node = (Engine.get_main_loop() as SceneTree).root.get_node("Defs")
	return _defs_node


func _connect() -> void:
	_g().unit_deserted.connect(_on_unit_deserted)
	_g().training_finished.connect(_on_training_finished)
	_g().build_finished.connect(_on_build_finished)
	_g().combat_hit.connect(_on_combat_hit)
	_g().engagement_ended.connect(_on_engagement_ended)
	_g().site_captured.connect(_on_site_captured)
	_g().raid_launched.connect(_on_raid_launched)
	_g().tile_raided.connect(_on_tile_raided)
	_g().trade_completed.connect(_on_trade_completed)
	_g().engagement_started.connect(_on_engagement_started)
	_g().raid_incoming.connect(_on_raid_incoming)
	_g().capture_incoming.connect(_on_capture_incoming)
	_g().crowns_changed.connect(_on_crowns_changed)
	# Issue #187: quiet-spell happenings and world events that touch the player.
	_g().quiet_event.connect(_on_quiet_event)
	_g().world_event_started.connect(_on_world_event_started)
	_g().march_ordered.connect(_on_march_ordered)
	_connected = true


func _mode() -> String:
	if not player_ai:
		return "idle"
	return player_mode


# --- One seed -------------------------------------------------------------

func _run_seed(seed_value: int, minutes: float) -> Dictionary:
	# Issue #164: run the match arc (crowns, events, rivalry) like the real game.
	_g().arc_enabled = match_arc
	_g().time_limit_min = time_limit_min
	_g().planner_mode_override = planner_mode
	_g().ai_trace = ai_trace
	_g().new_game(seed_value, difficulty, 3, map_style)
	_g().paused = true
	_g().ai_enabled = true
	_g().hash_trace_print = hash_trace
	var bot: HumanLikePlayer = null
	if _mode() == "human_like":
		bot = HumanLikePlayer.new("player", "player")
		_g().ai["player"] = bot
	elif _mode() == "ai" and not _g().ai.has("player"):
		_g().ai["player"] = AiController.new("player", "player")
	# new_game replaces the OrderBook, so connect the fill signal after it.
	if _g().order_book.is_connected("trade_filled", Callable(self, "_on_market_fill")):
		_g().order_book.trade_filled.disconnect(Callable(self, "_on_market_fill"))
	_g().order_book.trade_filled.connect(_on_market_fill)

	var original_owner: Dictionary = {}
	for id: String in _g().town_order:
		original_owner[id] = (_g().towns[id] as Town).owner

	_cur = _blank_run(seed_value, original_owner)
	_player_side.clear()
	_cur["samples"].append(_sample())
	var next_sample: float = sample_every_s
	var steps: int = int(round(minutes * 60.0))
	for i: int in steps:
		if _g().match_over:
			break
		var before: Dictionary = _populations()
		if hash_trace:
			_g().advance_ticks(10)  # 1 s = 10 fixed ticks of Game.TICK
		else:
			_g().step(1.0)
		_track_starvation(before)
		if _g().clock + 0.001 >= next_sample:
			_cur["samples"].append(_sample())
			next_sample += sample_every_s
	if float(_g().clock) + 0.5 < float(_cur["samples"].back()["t"]):
		_cur["samples"].append(_sample())
	elif float(_g().clock) > float(_cur["samples"].back()["t"]) + 0.5:
		_cur["samples"].append(_sample())

	if hash_trace:
		_cur["hashes"] = _g().hash_trace.duplicate()
		_g().hash_trace_print = false
	_cur["duration_s"] = float(_g().clock)
	_cur["match_over"] = _g().match_over
	_cur["summary"] = _run_summary()
	_cur["towns"] = _town_summaries()
	_cur["human"] = _human_summary(bot)
	_g().ai_enabled = false
	_g().arc_enabled = false
	_g().ai_trace = false
	_g().paused = false
	_g().match_over = false
	return _cur


func _blank_run(seed_value: int, original_owner: Dictionary) -> Dictionary:
	return {
		"seed": seed_value,
		"duration_s": 0.0,
		"match_over": false,
		"original_owner": original_owner,
		"samples": [],
		"summary": {},
		"towns": {},
		"first_battle_s": -1.0,
		"first_raid_s": -1.0,
		"battles": {
			"count": 0, "kinds": {}, "attacker_wins": 0, "defender_wins": 0, "draws": 0,
			"by_winner": {}, "decisive": 0, "duration_sum_s": 0.0, "units_sum": 0,
			"winner_units": {}, "loser_units": {},
		},
		"combat": {
			"hits": 0, "damage": 0.0, "counter_hits": 0, "counter_damage": 0.0,
			"counter_hits_by_role": {}, "tags": {},
		},
		"stances": {"armies": {}, "units": {}, "winner": {}},
		"raids": {"launched": 0, "target_tiles": 0, "tiles_raided": 0, "loot_gold": 0},
		"route_usage": _blank_route_usage(),
		"captures": [],
		"market": {
			"trades": 0, "units": 0, "gold": 0, "bank_fills": 0, "bank_units": 0,
			"by_resource": {}, "board_trades": 0, "board_bonus_gold": 0,
		},
		"ask_ratios": {},
		"starvation": {},
		"desertions": {},
		"trained": {},
		"builds": {},
		"peak_units": {},
		"player": {
			"events": [], "attacked_by": {}, "first_raid_on_s": -1.0, "first_attack_on_s": -1.0,
			"units_lost": 0, "units_killed": 0, "battles": 0, "battles_won": 0, "towns_lost": 0,
			"towns_taken": 0, "crowns_curve": [],
		},
	}


func _populations() -> Dictionary:
	var out: Dictionary = {}
	for id: String in _g().town_order:
		out[id] = (_g().towns[id] as Town).population
	return out


func _track_starvation(before: Dictionary) -> void:
	for id: String in before:
		var t: Town = _g().towns.get(id)
		if t == null:
			continue
		var lost: int = int(before[id]) - t.population
		if lost > 0:
			_cur["starvation"][id] = int(_cur["starvation"].get(id, 0)) + lost


# --- Sampling -------------------------------------------------------------

func _sample() -> Dictionary:
	var towns: Dictionary = {}
	for id: String in _g().town_order:
		var t: Town = _g().towns[id]
		var units: Dictionary = _total_units(t)
		var peak: Dictionary = _cur["peak_units"].get(id, {})
		for u: String in units:
			peak[u] = maxi(int(peak.get(u, 0)), int(units[u]))
		_cur["peak_units"][id] = peak
		var ai_last: Dictionary = {}
		for key: String in _g().ai:
			var c: AiController = _g().ai[key]
			if c != null and c.owner == t.owner:
				ai_last = c.last.duplicate(true)
				break
		towns[id] = {
			"owner": t.owner,
			"ai_last": ai_last,
			"town_hall": t.level("town_hall"),
			"wall": t.level("wall"),
			"stock": {
				"wood": float(t.stock.get("wood", 0.0)),
				"stone": float(t.stock.get("stone", 0.0)),
				"iron": float(t.stock.get("iron", 0.0)),
				"grain": float(t.stock.get("grain", 0.0)),
				"gold": Treasury.gold(t),
			},
			"grain_balance": float(Economy.net_rates(t)["grain"]),
			"gold_balance": float(Economy.net_rates(t)["gold"]),
			"population": t.population,
			"units": units,
			"away": t.away.duplicate(true),
			"army_count": _g().armies_of_town(t.id).size(),
			"buildings": _building_levels(t),
			"unpaid_wages": Economy.wages_unpaid(t),
		}
	# Ask ratios at this sample (best ask per resource; 0 when the book is dry).
	var asks: Dictionary = {}
	for r: String in OrderBook.RESOURCES:
		var rate: Dictionary = _g().market_rate(r)
		var ratio: int = int(rate.get("ratio", 0))
		asks[r] = {"ratio": ratio, "available": int(rate.get("available", 0))}
		var stats: Dictionary = _cur["ask_ratios"].get(r, {"n": 0, "sum": 0.0, "dry": 0, "min": 99, "max": 0})
		if ratio <= 0:
			stats["dry"] = int(stats["dry"]) + 1
		else:
			stats["n"] = int(stats["n"]) + 1
			stats["sum"] = float(stats["sum"]) + float(ratio)
			stats["min"] = mini(int(stats["min"]), ratio)
			stats["max"] = maxi(int(stats["max"]), ratio)
		_cur["ask_ratios"][r] = stats
	var crowns: Dictionary = {}
	for o: String in ["player", "baron", "warlord", "merchant"]:
		crowns[o] = _g().crowns_of(o)
	(_cur["player"]["crowns_curve"] as Array).append(int(crowns["player"]))
	return {"t": float(_g().clock), "towns": towns, "asks": asks, "crowns": crowns}


func _total_units(t: Town) -> Dictionary:
	var out: Dictionary = t.units.duplicate(true)
	for u: String in t.away:
		out[u] = int(out.get(u, 0)) + int(t.away[u])
	return out


func _building_levels(t: Town) -> Dictionary:
	var out: Dictionary = {}
	for b: String in _d().building_order:
		var levels: Array[int] = []
		if b == "town_hall" or b == "wall":
			var lv: int = t.level(b)
			if lv > 0:
				levels.append(lv)
		else:
			for i: int in t.plots_of(b):
				levels.append(int(t.plots[i]["level"]))
		if levels.is_empty():
			continue
		levels.sort()
		out[b] = {"count": levels.size(), "max_level": levels.back(), "levels": levels}
	return out


# --- Signals --------------------------------------------------------------

func _on_unit_deserted(town_id: String, unit_id: String) -> void:
	var row: Dictionary = _cur["desertions"].get(town_id, {"grain": 0, "gold": 0})
	if float(_d().unit(unit_id).get("gold_upkeep", 0.0)) > 0.0:
		row["gold"] = int(row["gold"]) + 1
	else:
		row["grain"] = int(row["grain"]) + 1
	_cur["desertions"][town_id] = row


func _on_training_finished(town_id: String, unit_id: String, count: int) -> void:
	var t: Town = _g().town(town_id)
	var owner: String = t.owner if t != null else ""
	var by_owner: Dictionary = _cur["trained"].get(owner, {})
	by_owner[unit_id] = int(by_owner.get(unit_id, 0)) + count
	_cur["trained"][owner] = by_owner


func _on_build_finished(town_id: String, target: String, new_level: int) -> void:
	var t: Town = _g().town(town_id)
	if t == null:
		return
	var building: String = target
	if Town.is_plot_target(target):
		building = t.building_of(target)
	var by_owner: Dictionary = _cur["builds"].get(t.owner, {})
	by_owner[building] = int(by_owner.get(building, 0)) + 1
	_cur["builds"][t.owner] = by_owner


func _on_combat_hit(_eng: int, _att: int, _def: int, unit_type: String, damage: float,
		was_counter: bool, tag: String, _pos: Vector3) -> void:
	var c: Dictionary = _cur["combat"]
	c["hits"] = int(c["hits"]) + 1
	c["damage"] = float(c["damage"]) + damage
	if was_counter:
		var role: String = _role(unit_type)
		var roles: Dictionary = c["counter_hits_by_role"]
		roles[role] = int(roles.get(role, 0)) + 1
		c["counter_hits_by_role"] = roles
		c["counter_hits"] = int(c["counter_hits"]) + 1
		c["counter_damage"] = float(c["counter_damage"]) + damage
	if tag != "":
		var tags: Dictionary = c["tags"]
		tags[tag] = int(tags.get(tag, 0)) + 1
		c["tags"] = tags


func _role(unit_id: String) -> String:
	if not _role_cache.has(unit_id):
		_role_cache[unit_id] = Combat.role_of(unit_id)
	return String(_role_cache[unit_id])


func _on_engagement_ended(e: Engagement) -> void:
	if float(_cur.get("first_battle_s", -1.0)) < 0.0:
		_cur["first_battle_s"] = float(_g().clock)
	var b: Dictionary = _cur["battles"]
	var win: int = e.winner_side()
	_track_player_battle(e, win)
	var kind: String = "road"
	if e.siege:
		kind = "raid" if e.sim.context == BattleSim.Context.RAID else "siege"
	elif e.site_id != "":
		kind = "outskirts"
	b["count"] = int(b["count"]) + 1
	var kinds: Dictionary = b["kinds"]
	kinds[kind] = int(kinds.get(kind, 0)) + 1
	b["kinds"] = kinds
	b["duration_sum_s"] = float(b["duration_sum_s"]) + e.sim.time
	if win == BattleSim.ATTACKER:
		b["attacker_wins"] = int(b["attacker_wins"]) + 1
	elif win == BattleSim.DEFENDER:
		b["defender_wins"] = int(b["defender_wins"]) + 1
	else:
		b["draws"] = int(b["draws"]) + 1
		b["units_sum"] = int(b["units_sum"]) + Town.count_units(e.joined_units.get(Engagement.GARRISON_KEY, {}))
		for s: int in 2:
			for a: Army in e.sides[s]:
				b["units_sum"] = int(b["units_sum"]) + Town.count_units(e.joined_units.get(a.id, {}))
		return
	var w_units: Dictionary = _side_units(e, win)
	var l_units: Dictionary = _side_units(e, 1 - win)
	var w_surv: Dictionary = _side_survivors(e, win)
	var l_surv: Dictionary = _side_survivors(e, 1 - win)
	var w_lost: int = Town.count_units(w_units) - Town.count_units(w_surv)
	var l_lost: int = Town.count_units(l_units) - Town.count_units(l_surv)
	b["units_sum"] = int(b["units_sum"]) + Town.count_units(w_units) + Town.count_units(l_units)
	var ratio: float = float(Combat.report_cfg().get("decisive_ratio", 2.0))
	if float(l_lost) >= float(maxi(w_lost, 1)) * ratio:
		b["decisive"] = int(b["decisive"]) + 1
	for u: String in w_units:
		var wu: Dictionary = b["winner_units"]
		wu[u] = int(wu.get(u, 0)) + int(w_units[u])
		b["winner_units"] = wu
	for u: String in l_units:
		var lu: Dictionary = b["loser_units"]
		lu[u] = int(lu.get(u, 0)) + int(l_units[u])
		b["loser_units"] = lu
	var winner: String = _side_owner(e, win)
	var by_winner: Dictionary = b["by_winner"]
	by_winner[winner] = int(by_winner.get(winner, 0)) + 1
	b["by_winner"] = by_winner
	_record_stances(e, win)


# --- Issue #182: what happened to the player -------------------------------

const PLAYER := "player"
## Engagement id -> the side the player fought on (garrison owner at the start).
var _player_side: Dictionary = {}


func _player_event(kind: String) -> void:
	(_cur["player"]["events"] as Array).append({"t": float(_g().clock), "kind": kind})


func _on_engagement_started(e: Engagement) -> void:
	var site: Town = _g().site(e.site_id)
	var site_type: String = "fort" if site != null and site.is_fort else e.terrain
	var counts: Dictionary = _cur["route_usage"]["battles_by_terrain"]
	if site_type == "fort" or bool(Terrain.route_def(site_type).get("chokepoint", false)):
		_count(counts, site_type)
	var side: int = _player_side_of(e)
	if side >= 0:
		_player_side[e.id] = side
		_player_event("battle")


func _player_side_of(e: Engagement) -> int:
	for s: int in 2:
		for a: Army in e.sides[s]:
			if a.owner == PLAYER:
				return s
	if e.site_id != "":
		var site: Town = _g().site(e.site_id)
		if site != null and site.owner == PLAYER:
			return BattleSim.DEFENDER
	return -1


func _track_player_battle(e: Engagement, win: int) -> void:
	var side: int = int(_player_side.get(e.id, _player_side_of(e)))
	_player_side.erase(e.id)
	if side < 0:
		return
	var p: Dictionary = _cur["player"]
	p["battles"] = int(p["battles"]) + 1
	if win == side:
		p["battles_won"] = int(p["battles_won"]) + 1
	for s: int in 2:
		var lost: int = 0
		for a: Army in e.sides[s]:
			if (a.owner == PLAYER) == (s == side):
				lost += Town.count_units(e.joined_units.get(a.id, {})) - Town.count_units(e.survivors_of(a.id))
		if s == BattleSim.DEFENDER:
			lost += Town.count_units(e.joined_units.get(Engagement.GARRISON_KEY, {})) \
				- Town.count_units(e.survivors_of(Engagement.GARRISON_KEY))
		if s == side:
			p["units_lost"] = int(p["units_lost"]) + maxi(lost, 0)
		else:
			p["units_killed"] = int(p["units_killed"]) + maxi(lost, 0)
	_player_event("battle_end")


func _on_raid_incoming(target_town_id: String, army_id: int) -> void:
	_incoming(target_town_id, army_id, "raid")


func _on_capture_incoming(target_town_id: String, army_id: int) -> void:
	_incoming(target_town_id, army_id, "capture")


func _incoming(target_town_id: String, army_id: int, kind: String) -> void:
	var t: Town = _g().town(target_town_id)
	var a: Army = _g().army(army_id)
	if a == null:
		return
	var p: Dictionary = _cur["player"]
	if a.owner == PLAYER:
		_player_event("sent_" + kind)
		return
	if t == null or t.owner != PLAYER:
		return
	var by: Dictionary = p["attacked_by"]
	by[a.owner] = int(by.get(a.owner, 0)) + 1
	if float(p["first_attack_on_s"]) < 0.0:
		p["first_attack_on_s"] = float(_g().clock)
	if kind == "raid" and float(p["first_raid_on_s"]) < 0.0:
		p["first_raid_on_s"] = float(_g().clock)
	_player_event("attacked_" + kind)


func _on_quiet_event(e: Dictionary) -> void:
	_player_event("quiet_" + String(e["kind"]))


func _on_world_event_started(e: Dictionary) -> void:
	var t: Town = _g().town(String(e.get("town", "")))
	if t == null or t.owner == PLAYER or String(e["kind"]) in ["harvest", "winter", "mercenaries"]:
		_player_event("event_" + String(e["kind"]))


func _on_crowns_changed(p_owner: String, _from: int, _to: int) -> void:
	if p_owner == PLAYER:
		_player_event("crowns")


func _side_owner(e: Engagement, side: int) -> String:
	if side >= 0 and side < e.sides.size() and not (e.sides[side] as Array).is_empty():
		return (e.sides[side][0] as Army).owner
	if side == BattleSim.DEFENDER and e.site_id != "":
		var s: Town = _g().site(e.site_id)
		if s != null:
			return s.owner
	return ""


func _side_units(e: Engagement, side: int) -> Dictionary:
	var out: Dictionary = {}
	for a: Army in e.sides[side]:
		for u: String in (e.joined_units.get(a.id, {}) as Dictionary):
			out[u] = int(out.get(u, 0)) + int(e.joined_units[a.id][u])
	if side == BattleSim.DEFENDER:
		for u: String in (e.joined_units.get(Engagement.GARRISON_KEY, {}) as Dictionary):
			out[u] = int(out.get(u, 0)) + int(e.joined_units[Engagement.GARRISON_KEY][u])
	return out


func _side_survivors(e: Engagement, side: int) -> Dictionary:
	var out: Dictionary = {}
	for a: Army in e.sides[side]:
		for u: String in e.survivors_of(a.id):
			out[u] = int(out.get(u, 0)) + int(e.survivors_of(a.id)[u])
	if side == BattleSim.DEFENDER:
		for u: String in e.survivors_of(Engagement.GARRISON_KEY):
			out[u] = int(out.get(u, 0)) + int(e.survivors_of(Engagement.GARRISON_KEY)[u])
	return out


func _record_stances(e: Engagement, win: int) -> void:
	var st: Dictionary = _cur["stances"]
	for s: int in 2:
		for a: Army in e.sides[s]:
			var stance: String = a.stance
			var armies: Dictionary = st["armies"]
			armies[stance] = int(armies.get(stance, 0)) + 1
			st["armies"] = armies
			var units: Dictionary = st["units"]
			units[stance] = int(units.get(stance, 0)) + Town.count_units(e.joined_units.get(a.id, {}))
			st["units"] = units
			if s == win and a == (e.sides[s][0] as Army):
				var winners: Dictionary = st["winner"]
				winners[stance] = int(winners.get(stance, 0)) + 1
				st["winner"] = winners


func _on_site_captured(site_id: String, new_owner: String) -> void:
	var s: Town = _g().site(site_id)
	var prev: String = ""
	for c: Dictionary in _cur["captures"]:
		if String(c["site"]) == site_id:
			prev = String(c["new_owner"])
	if prev == "":
		prev = String(_cur["original_owner"].get(site_id, "neutral"))
	if new_owner == PLAYER:
		_cur["player"]["towns_taken"] = int(_cur["player"]["towns_taken"]) + 1
		_player_event("captured")
	elif prev == PLAYER:
		_cur["player"]["towns_lost"] = int(_cur["player"]["towns_lost"]) + 1
		_player_event("lost_town")
	(_cur["captures"] as Array).append({
		"t": float(_g().clock), "site": site_id, "new_owner": new_owner,
		"is_fort": s != null and s.is_fort,
	})


func _on_raid_launched(_army_id: int, targets: Array) -> void:
	if float(_cur.get("first_raid_s", -1.0)) < 0.0:
		_cur["first_raid_s"] = float(_g().clock)
	_cur["raids"]["launched"] = int(_cur["raids"]["launched"]) + 1
	_cur["raids"]["target_tiles"] = int(_cur["raids"]["target_tiles"]) + targets.size()


static func _blank_route_usage() -> Dictionary:
	return {
		"army_routes": {}, "army_types": {}, "attack_routes": {}, "attack_types": {},
		"attack_edges": {}, "raid_routes": {}, "raid_types": {},
		"battles_by_terrain": {"fort": 0, "ford": 0, "pass": 0, "bridge": 0},
	}


func _on_march_ordered(a: Army, offensive: bool) -> void:
	if a.path.size() < 2:
		return
	var usage: Dictionary = _cur["route_usage"]
	var path: Array[String] = a.path.duplicate()
	# Count both directions as the same route, and omit any already walked
	# edges when a march was ordered from partway along the road.
	var roads: RoadGraph = _g().roads
	var walked: float = a.travelled
	while path.size() > 1 and walked >= roads.edge_length(path[0], path[1]):
		walked -= roads.edge_length(path[0], path[1])
		path.pop_front()
	if path.size() < 2:
		return
	if path[0] > path[-1]:
		path.reverse()
	var key: String = " > ".join(path)
	var raid: bool = offensive and a.mode == Army.Mode.RAID
	_count(usage["army_routes"], key)
	if offensive:
		_count(usage["attack_routes"], key)
	if raid:
		_count(usage["raid_routes"], key)
	var types: Dictionary = {}
	var edges: Dictionary = {}
	for i: int in range(1, path.size()):
		types[Terrain.route_type(path[i - 1], path[i], roads)] = true
		edges[RoadGraph.edge_key(path[i - 1], path[i])] = true
	for type: String in types:
		_count(usage["army_types"], type)
		if offensive:
			_count(usage["attack_types"], type)
		if raid:
			_count(usage["raid_types"], type)
	if offensive:
		for edge: String in edges:
			_count(usage["attack_edges"], edge)


static func _count(counts: Dictionary, key: String) -> void:
	counts[key] = int(counts.get(key, 0)) + 1


func _on_tile_raided(_town_id: String, _plot: int, gold: int) -> void:
	_cur["raids"]["tiles_raided"] = int(_cur["raids"]["tiles_raided"]) + 1
	_cur["raids"]["loot_gold"] = int(_cur["raids"]["loot_gold"]) + gold


func _on_trade_completed(_offer_id: int, _seller: String, _taker: String, seller_bonus: int, taker_bonus: int) -> void:
	_cur["market"]["board_trades"] = int(_cur["market"]["board_trades"]) + 1
	_cur["market"]["board_bonus_gold"] = int(_cur["market"]["board_bonus_gold"]) + seller_bonus + taker_bonus


func _on_market_fill(_buyer: String, _seller: String, resource: String, units: int, gold: int, bank: bool) -> void:
	var m: Dictionary = _cur["market"]
	m["trades"] = int(m["trades"]) + 1
	m["units"] = int(m["units"]) + units
	m["gold"] = int(m["gold"]) + gold
	if bank:
		m["bank_fills"] = int(m["bank_fills"]) + 1
		m["bank_units"] = int(m["bank_units"]) + units
	var by_res: Dictionary = m["by_resource"].get(resource, {"trades": 0, "units": 0, "gold": 0, "bank_fills": 0})
	by_res["trades"] = int(by_res["trades"]) + 1
	by_res["units"] = int(by_res["units"]) + units
	by_res["gold"] = int(by_res["gold"]) + gold
	if bank:
		by_res["bank_fills"] = int(by_res["bank_fills"]) + 1
	m["by_resource"][resource] = by_res


# --- Summaries ------------------------------------------------------------

func _run_summary() -> Dictionary:
	var summary: Dictionary = {
		"duration_s": float(_g().clock),
		"match_over": _g().match_over,
		"winner": "",
		"winner_towns": 0,
		"held": {},
		"eliminated_owners": [],
		"changed_towns": [],
		"battles": _cur["battles"],
		"first_battle_s": float(_cur["first_battle_s"]),
		"first_raid_s": float(_cur["first_raid_s"]),
		"combat": _cur["combat"],
		"stances": _cur["stances"],
		"raids": _cur["raids"],
		"route_usage": _cur["route_usage"],
		"captures": (_cur["captures"] as Array).size(),
		"market": _cur["market"],
		"ask_ratios": _ask_summary(),
		"starvation": _cur["starvation"],
		"desertions": _cur["desertions"],
		"trained": _cur["trained"],
		"builds": _cur["builds"],
		"arc": _arc_summary(),
		"trade_roads": _trade_roads_summary(),
		"town_life": (_g().town_life.stats as Dictionary).duplicate(true),
		"sieges": _g().sieges.summary(),
		"chronicle": _chronicle_summary(),
		"accords": _accords_summary(),
	}
	var owners: Array[String] = _g().lords()
	var most_towns: int = 0
	for owner: String in owners:
		var held: int = _g().towns_held(owner)
		summary["held"][owner] = held
		most_towns = maxi(most_towns, held)
		if held == 0:
			(summary["eliminated_owners"] as Array).append(owner)
	var winner: String = _g().match_winner
	summary["winner"] = winner
	summary["winner_towns"] = int(summary["held"].get(winner, most_towns))
	var original: Dictionary = _cur["original_owner"]
	for id: String in original:
		var t: Town = _g().town(id)
		if t != null and t.owner != String(original[id]):
			(summary["changed_towns"] as Array).append({"town": id, "from": original[id], "to": t.owner})
	return summary


## Issue #219: Diplomacy 3 stats of this run (peace terms, vassals, marriages, hostages).
func _accords_summary() -> Dictionary:
	var ac: Accords = _g().accords
	var out: Dictionary = (ac.stats as Dictionary).duplicate(true)
	out["vassals_end"] = (ac.vassals as Dictionary).size()
	out["marriages_end"] = (ac.marriages as Array).size()
	out["hostages_end"] = (ac.hostages as Array).size()
	return out


## Issue #219: one line over every run's Diplomacy 3 stats plus eliminations
## and decisive matches (targets: fewer eliminations, still decisive).
static func accords_line(runs: Array) -> String:
	var n: int = maxi(1, runs.size())
	var tot: Dictionary = {}
	var terms: Dictionary = {}
	var elims: int = 0
	var decisive: int = 0
	for run: Dictionary in runs:
		var s: Dictionary = run.get("summary", {})
		elims += (s.get("eliminated_owners", []) as Array).size()
		if String(s.get("winner", "")) != "":
			decisive += 1
		var ac: Dictionary = s.get("accords", {})
		for k: String in ac:
			if ac[k] is Dictionary:
				for kk: String in ac[k]:
					terms[kk] = int(terms.get(kk, 0)) + int(ac[k][kk])
			else:
				tot[k] = int(tot.get(k, 0)) + int(ac[k])
	return "Diplomacy 3: peace offers %d, deals %d (terms %s), refused %d, broken %d. Spared lords %d, vassals sworn %d (%d still vassals at the end), rebellions %d, independence %d, rebels crushed %d, vassal tribute %d gold. Marriages %d, inheritances %d, claims won %d. Hostages %d (executed %d, released %d). Eliminations %d (%.2f per match), decisive matches %d/%d." % [
		int(tot.get("peace_offers", 0)), int(tot.get("peace_deals", 0)), JSON.stringify(terms), int(tot.get("peace_refused", 0)),
		int(tot.get("peace_breaks", 0)), int(tot.get("spared", 0)), int(tot.get("vassals", 0)), int(tot.get("vassals_end", 0)),
		int(tot.get("rebellions", 0)), int(tot.get("independence", 0)), int(tot.get("rebels_crushed", 0)), int(tot.get("tribute_gold", 0)),
		int(tot.get("marriages", 0)), int(tot.get("inheritances", 0)), int(tot.get("claims_won", 0)),
		int(tot.get("hostages", 0)), int(tot.get("executed", 0)), int(tot.get("released", 0)),
		elims, float(elims) / float(n), decisive, runs.size()]


## Issue #214: chronicle entries, drama histogram and heroes of this run.
func _chronicle_summary() -> Dictionary:
	var ch: Chronicle = _g().chronicle
	var out: Dictionary = (ch.stats as Dictionary).duplicate(true)
	var top: Array = []
	for e: Dictionary in ch.top(3):
		top.append("%s %d" % [String(e["kind"]), int(e["drama"])])
	out["top"] = top
	return out


## Issue #214: one summary line over every run's chronicle stats.
static func chronicle_line(runs: Array) -> String:
	var n: int = maxi(1, runs.size())
	var tot: Dictionary = {"recorded": 0, "heroes": 0, "companies": 0, "hero_deaths": 0, "grievances": 0, "memories": 0}
	var kinds: Dictionary = {}
	var buckets: Array = []
	for run: Dictionary in runs:
		var c: Dictionary = (run.get("summary", {}) as Dictionary).get("chronicle", {})
		for k: String in tot:
			tot[k] = int(tot[k]) + int(c.get(k, 0))
		for k: String in (c.get("by_kind", {}) as Dictionary):
			kinds[k] = int(kinds.get(k, 0)) + int(c["by_kind"][k])
		var b: Array = c.get("buckets", [])
		if buckets.size() < b.size():
			buckets.resize(b.size())
			for i: int in buckets.size():
				if buckets[i] == null:
					buckets[i] = 0
		for i: int in b.size():
			buckets[i] = int(buckets[i]) + int(b[i])
	return "Chronicle: %.1f entries per match (%d total), drama buckets %s (edges %s), by kind %s. Heroes named %d (%.1f per match), companies %d, hero deaths %d. Grievances %d, recalled in lord lines %d." % [
		float(tot["recorded"]) / float(n), int(tot["recorded"]), JSON.stringify(buckets),
		JSON.stringify(Chronicle.cfg().get("drama_buckets", [])), JSON.stringify(kinds), int(tot["heroes"]),
		float(tot["heroes"]) / float(n), int(tot["companies"]), int(tot["hero_deaths"]), int(tot["grievances"]), int(tot["memories"])]


## Issue #202: caravans, ambushes, tolls and embargoes of this run.
func _trade_roads_summary() -> Dictionary:
	var out: Dictionary = (_g().trade_roads.stats as Dictionary).duplicate(true)
	out["in_transit"] = (_g().trade_roads.caravans as Array).size()
	return out


## Issue #212: one line over every run's siege stats (camps, assaults vs
## starvations, sallies, breaches, relief armies, average siege length).
static func sieges_line(runs: Array) -> String:
	var tot: Dictionary = {}
	var len_sum: float = 0.0
	for run: Dictionary in runs:
		var sw: Dictionary = (run.get("summary", {}) as Dictionary).get("sieges", {})
		for k: String in sw:
			if k != "avg_len_s":
				tot[k] = int(tot.get(k, 0)) + int(sw[k])
		len_sum += float(sw.get("avg_len_s", 0.0)) * float(sw.get("sieges", 0))
	var n: int = int(tot.get("sieges", 0))
	return "Sieges: %d (%.1f/match), avg length %.1f min. Camps %d, assaults %d (from camp %d; captured %d, won %d, failed %d), starvations %d, lifted %d, broken %d. Sallies %d (won %d), breaches %d (repaired %d), relief armies %d (won %d), oil %d, ladder climbers %d, archer kills %d." % [
		n, float(n) / maxf(1.0, float(runs.size())), (len_sum / maxf(1.0, float(n))) / 60.0,
		int(tot.get("camps", 0)), int(tot.get("assaults", 0)), int(tot.get("camp_assaults", 0)),
		int(tot.get("assault_captures", 0)), int(tot.get("assault_wins", 0)), int(tot.get("assault_fails", 0)),
		int(tot.get("starvations", 0)), int(tot.get("ended_lifted", 0)), int(tot.get("ended_broken", 0)),
		int(tot.get("sallies", 0)), int(tot.get("sally_wins", 0)), int(tot.get("breaches", 0)), int(tot.get("breaches_repaired", 0)),
		int(tot.get("reliefs", 0)), int(tot.get("relief_wins", 0)), int(tot.get("oil_used", 0)),
		int(tot.get("ladder_climbers", 0)), int(tot.get("archer_kills", 0))]


## Issue #202: one summary line over every run's trade-road stats.
static func trade_roads_line(runs: Array, dip: Dictionary) -> String:
	var tot: Dictionary = {}
	var by_route: Dictionary = {}
	var by_raider: Dictionary = {}
	for run: Dictionary in runs:
		var tr: Dictionary = (run.get("summary", {}) as Dictionary).get("trade_roads", {})
		for k: String in tr:
			if tr[k] is Dictionary:
				var dst: Dictionary = by_route if k == "by_route" else by_raider
				for kk: String in tr[k]:
					dst[kk] = int(dst.get(kk, 0)) + int(tr[k][kk])
			else:
				tot[k] = float(tot.get(k, 0.0)) + float(tr[k])
	var sent: float = maxf(1.0, float(tot.get("sent", 0.0)))
	return "Trade roads: caravans sent %d, delivered %d, ambushed %d (%.1f%%; land %d, army %d, bandit %d), repelled by escort %d, escorts lost %d, gold lost %d, units lost %d of %d sent, in transit at end %d, tolls %d (%d gold), embargoes %d, trade pacts %d, fills skipped by embargo %d. Ambushes by route %s, by raider %s." % [
		int(tot.get("sent", 0)), int(tot.get("delivered", 0)), int(tot.get("ambushed", 0)),
		100.0 * float(tot.get("ambushed", 0.0)) / sent, int(tot.get("land_ambushes", 0)), int(tot.get("army_ambushes", 0)),
		int(tot.get("bandit_ambushes", 0)), int(tot.get("repelled", 0)), int(tot.get("escort_lost", 0)),
		int(tot.get("gold_lost", 0)), int(tot.get("units_lost", 0)), int(tot.get("units_sent", 0)),
		int(tot.get("in_transit", 0)), int(tot.get("tolls", 0)), int(tot.get("toll_gold", 0)),
		int(tot.get("embargoes", 0)), int(dip.get("trade_pacts", 0)), int(tot.get("skipped_embargo", 0)),
		JSON.stringify(by_route), JSON.stringify(by_raider)]


func _ask_summary() -> Dictionary:
	var out: Dictionary = {}
	for r: String in _cur["ask_ratios"]:
		var s: Dictionary = _cur["ask_ratios"][r]
		var n: int = int(s["n"])
		out[r] = {
			"samples": n + int(s["dry"]),
			"liquid_samples": n,
			"dry_samples": int(s["dry"]),
			"avg_ratio": (float(s["sum"]) / float(n)) if n > 0 else 0.0,
			"min_ratio": int(s["min"]) if n > 0 else 0,
			"max_ratio": int(s["max"]),
		}
	return out


func _town_summaries() -> Dictionary:
	var out: Dictionary = {}
	var original: Dictionary = _cur["original_owner"]
	for id: String in _g().town_order:
		var t: Town = _g().towns[id]
		var th2: float = -1.0
		var th3: float = -1.0
		var grain_min: float = INF
		var grain_sum: float = 0.0
		var grain_n: int = 0
		var grain_neg: int = 0
		var peak: int = 0
		for sample: Dictionary in _cur["samples"]:
			var row: Dictionary = sample["towns"].get(id, {})
			if row.is_empty():
				continue
			var th: int = int(row["town_hall"])
			if th >= 2 and th2 < 0.0:
				th2 = float(sample["t"])
			if th >= 3 and th3 < 0.0:
				th3 = float(sample["t"])
			var gb: float = float(row["grain_balance"])
			grain_min = minf(grain_min, gb)
			grain_sum += gb
			grain_n += 1
			if gb < 0.0:
				grain_neg += 1
			peak = maxi(peak, Town.count_units(row["units"]))
		if grain_n == 0:
			grain_min = 0.0
		var units: Dictionary = _total_units(t)
		var peak_units: Dictionary = _cur["peak_units"].get(id, {})
		out[id] = {
			"name": t.display_name,
			"original_owner": String(original.get(id, "")),
			"final_owner": t.owner,
			"town_hall": t.level("town_hall"),
			"wall": t.level("wall"),
			"stock": {
				"wood": float(t.stock.get("wood", 0.0)),
				"stone": float(t.stock.get("stone", 0.0)),
				"iron": float(t.stock.get("iron", 0.0)),
				"grain": float(t.stock.get("grain", 0.0)),
				"gold": Treasury.gold(t),
			},
			"units": units,
			"units_peak": peak_units,
			"unit_total": Town.count_units(units),
			"unit_peak": peak,
			"buildings": _building_levels(t),
			"grain_balance": float(Economy.net_rates(t)["grain"]),
			"grain_balance_min": grain_min,
			"grain_balance_avg": (grain_sum / float(grain_n)) if grain_n > 0 else 0.0,
			"grain_negative_samples": grain_neg,
			"grain_desertions": t.grain_desertions,
			"gold_desertions": t.gold_desertions,
			"starvation": int(_cur["starvation"].get(id, 0)),
			"th2_s": th2,
			"th3_s": th3,
			"unpaid_wages": Economy.wages_unpaid(t),
		}
	return out


## Issue #182: the player's match: result, attacks on it, losses, crowns
## curve and boring stretches (>= boring_gap_s with no meaningful event).
func _human_summary(bot: HumanLikePlayer) -> Dictionary:
	var p: Dictionary = _cur["player"]
	var times: Array[float] = [0.0]
	for ev: Dictionary in p["events"]:
		times.append(float(ev["t"]))
	if bot != null:
		times.append_array(bot.events)
	var end_s: float = float(_g().clock)
	times.append(end_s)
	times.sort()
	var longest: float = 0.0
	var boring: int = 0
	var boring_s: float = 0.0
	for i: int in range(1, times.size()):
		var gap: float = times[i] - times[i - 1]
		longest = maxf(longest, gap)
		if gap >= boring_gap_s:
			boring += 1
			boring_s += gap
	var summary: Dictionary = _cur["summary"]
	var arc: Dictionary = summary.get("arc", {})
	var won: bool = String(summary.get("winner", "")) == PLAYER or String(arc.get("crown_winner", "")) == PLAYER
	var alive: bool = _g().towns_held(PLAYER) > 0
	var result: String = "win" if won else ("eliminated" if not alive else ("loss" if bool(_g().match_over) else "running"))
	var attacked: int = 0
	for o: String in p["attacked_by"]:
		attacked += int(p["attacked_by"][o])
	var town_ids: Array[String] = []
	for id: String in _cur["original_owner"]:
		if String(_cur["original_owner"][id]) == PLAYER:
			town_ids.append(id)
	var grain_des: int = 0
	for id: String in _g().town_order:
		var t: Town = _g().towns[id]
		if t.owner == PLAYER or town_ids.has(id):
			grain_des += t.grain_desertions
	var out: Dictionary = {
		"mode": _mode(), "result": result, "won": won,
		"final_crowns": _g().crowns_of(PLAYER), "crowns_curve": p["crowns_curve"],
		"first_raid_on_s": float(p["first_raid_on_s"]), "first_attack_on_s": float(p["first_attack_on_s"]),
		"times_attacked": attacked, "attacked_by": p["attacked_by"],
		"battles": int(p["battles"]), "battles_won": int(p["battles_won"]),
		"units_lost": int(p["units_lost"]), "units_killed": int(p["units_killed"]),
		"towns_lost": int(p["towns_lost"]), "towns_taken": int(p["towns_taken"]),
		"grain_desertions": grain_des, "events": (p["events"] as Array).size() + (bot.events.size() if bot != null else 0),
		"longest_quiet_s": longest, "boring_stretches": boring, "boring_s": boring_s,
	}
	if bot != null:
		out["actions"] = bot.actions
		out["apm"] = float(bot.actions) / maxf(end_s / 60.0, 0.01)
		out["actions_by_kind"] = bot.actions_by_kind.duplicate()
		out["bot"] = bot.stats.duplicate(true)
	return out


## Issue #182: the human-like player's results across seeds.
static func human_aggregate(runs: Array) -> Dictionary:
	var agg: Dictionary = {"runs": 0, "wins": 0, "results": {}, "first_raid_on_avg_s": -1.0, "never_raided": 0,
		"attacked_avg": 0.0, "units_lost_avg": 0.0, "towns_lost": 0, "grain_desertions": 0,
		"boring_stretches": 0, "runs_with_boring": 0, "longest_quiet_max_s": 0.0, "longest_quiet_avg_s": 0.0,
		"final_crowns_avg": 0.0, "crowns_curve_avg": [], "apm_avg": 0.0, "pacts": 0, "commanders": 0, "d3": {}}
	var raid_sum: float = 0.0
	var raid_n: int = 0
	var curves: Array = []
	for run: Dictionary in runs:
		var h: Dictionary = run.get("human", {})
		if h.is_empty():
			continue
		agg["runs"] = int(agg["runs"]) + 1
		if bool(h["won"]):
			agg["wins"] = int(agg["wins"]) + 1
		var r: String = String(h["result"])
		agg["results"][r] = int(agg["results"].get(r, 0)) + 1
		if float(h["first_raid_on_s"]) >= 0.0:
			raid_sum += float(h["first_raid_on_s"])
			raid_n += 1
		else:
			agg["never_raided"] = int(agg["never_raided"]) + 1
		agg["attacked_avg"] = float(agg["attacked_avg"]) + float(h["times_attacked"])
		agg["units_lost_avg"] = float(agg["units_lost_avg"]) + float(h["units_lost"])
		agg["towns_lost"] = int(agg["towns_lost"]) + int(h["towns_lost"])
		agg["grain_desertions"] = int(agg["grain_desertions"]) + int(h["grain_desertions"])
		agg["boring_stretches"] = int(agg["boring_stretches"]) + int(h["boring_stretches"])
		if int(h["boring_stretches"]) > 0:
			agg["runs_with_boring"] = int(agg["runs_with_boring"]) + 1
		agg["longest_quiet_max_s"] = maxf(float(agg["longest_quiet_max_s"]), float(h["longest_quiet_s"]))
		agg["longest_quiet_avg_s"] = float(agg["longest_quiet_avg_s"]) + float(h["longest_quiet_s"])
		agg["final_crowns_avg"] = float(agg["final_crowns_avg"]) + float(h["final_crowns"])
		agg["apm_avg"] = float(agg["apm_avg"]) + float(h.get("apm", 0.0))
		var bot: Dictionary = h.get("bot", {})
		agg["pacts"] = int(agg["pacts"]) + int(bot.get("pacts_signed", 0))
		agg["commanders"] = int(agg["commanders"]) + int(bot.get("commanders_hired", 0))
		for k: String in ["peace_tries", "peace_deals", "fealty_demands", "vassals_won", "independence", "rebellions", "hostages_released", "marriage_tries", "marriages"]:
			agg["d3"][k] = int(agg["d3"].get(k, 0)) + int(bot.get(k, 0))
		curves.append(h["crowns_curve"])
	var n: int = int(agg["runs"])
	if n > 0:
		for k: String in ["attacked_avg", "units_lost_avg", "longest_quiet_avg_s", "final_crowns_avg", "apm_avg"]:
			agg[k] = float(agg[k]) / float(n)
	if raid_n > 0:
		agg["first_raid_on_avg_s"] = raid_sum / float(raid_n)
	# Crowns every 5 minutes, averaged (a run that ended keeps its last value).
	var longest: int = 0
	for c: Array in curves:
		longest = maxi(longest, c.size())
	var avg_curve: Array = []
	var i: int = 0
	while i < longest:
		var total: float = 0.0
		for c: Array in curves:
			total += float(c[mini(i, c.size() - 1)]) if not c.is_empty() else 0.0
		avg_curve.append(snappedf(total / maxf(float(curves.size()), 1.0), 0.1))
		i += 5
	agg["crowns_curve_avg"] = avg_curve
	return agg


## Issue #164: crowns, verdict, world events and rivalry for one run.
func _arc_summary() -> Dictionary:
	var g: Node = _g()
	return {
		"crowns": (g.crowns as Crowns).current.duplicate(),
		"crown_winner": String(g.match_winner),
		"reason": String(g.match_reason),
		"milestones": (g.crowns as Crowns).milestones.duplicate(),
		"events": (g.world_events as WorldEvents).counts(),
		"coalitions": int(g.arc_stats.get("coalitions", 0)),
		"oaths": int(g.arc_stats.get("oaths", 0)),
		"mercenaries": int(g.arc_stats.get("mercenaries", 0)),
		"bandit_raids": int(g.arc_stats.get("bandit_raids", 0)),
		"crown_changes": int(g.arc_stats.get("crown_changes", 0)),
		# Issue #173: treaties, betrayals, tribute and lord messages.
		"diplomacy": _diplomacy_summary(),
		# Issue #195: wonders, titles and crises.
		"late_game": _late_game_summary(),
	}


static func _late_game_summary() -> Dictionary:
	var g: Node = (Engine.get_main_loop() as SceneTree).root.get_node("Game")
	var lg: LateGame = g.late_game
	var out: Dictionary = lg.stats.duplicate()
	out["built"] = lg.built_by.duplicate(true)
	var titles: Dictionary = {}
	for t: String in lg.titles:
		titles[t] = lg.holder(t)
	out["titles"] = titles
	var crises: Array = []
	for f: Dictionary in lg.crises_fired:
		crises.append(String(f["kind"]))
	out["crisis_kinds"] = crises
	var lines: Array = []
	for c: Dictionary in lg.chronicle:
		lines.append("%d:%02d %s" % [int(c["t"]) / 60, int(c["t"]) % 60, String(c["text"])])
	out["chronicle"] = lines
	return out


static func _diplomacy_summary() -> Dictionary:
	var g: Node = (Engine.get_main_loop() as SceneTree).root.get_node("Game")
	var out: Dictionary = {}
	for k: String in ["pacts", "alliances", "tributes", "trade_deals", "joint_attacks", "ceasefires", "betrayals",
			"tribute_gold", "trade_units", "defence_joins", "proposals", "voided", "defaults", "trade_pacts"]:
		out[k] = int((g.treaties as Treaties).stats.get(k, 0))
	out["messages"] = (g.voice as LordVoice).said
	# Issue #191: synced joint attacks and aid requests.
	for k: String in (g.ops as AllianceOps).stats:
		out[k] = int((g.ops as AllianceOps).stats.get(k, 0))
	out["joint_matches"] = 1 if int(out["joint_executed"]) > 0 else 0
	out["joint_log"] = (g.ops as AllianceOps).finished.duplicate(true)
	return out


func _aggregate() -> Dictionary:
	var agg: Dictionary = {
		"runs": 0, "match_length_avg_s": 0.0, "winners": {}, "match_over": 0,
		"battles_avg": 0.0, "battle_kinds": {}, "attacker_wins": 0, "defender_wins": 0, "draws": 0,
		"decisive": 0, "raids_launched": 0, "tiles_raided": 0, "loot_gold": 0, "captures": 0,
		"market_trades": 0, "market_units": 0, "market_gold": 0, "bank_fills": 0, "bank_units": 0,
		"board_trades": 0, "starvation": 0, "grain_desertions": 0, "gold_desertions": 0,
		"th2_reached": 0, "th3_reached": 0, "th2_avg_s": 0.0, "th3_avg_s": 0.0,
		"unit_trained": {}, "unit_peak": {}, "unit_final": {}, "counter_roles": {}, "tags": {},
		"stances_armies": {}, "stances_units": {}, "winner_stances": {},
		"ask_ratios": {}, "grain_negative_town_samples": 0, "grain_town_samples": 0,
		"crown_winners": {}, "crown_reasons": {}, "events": {}, "coalitions": 0, "oaths": 0,
		"mercenaries": 0, "bandit_raids": 0, "diplomacy": {},
		"route_usage": _blank_route_usage(),
		"town_life": {
			"strikes": 0, "revolts": 0, "matches_with_edicts": 0,
			"mood_buckets": {}, "enacted": {}, "by_edict": {},
		},
	}
	var runs: Array = _report["runs"]
	var n: int = runs.size()
	agg["runs"] = n
	var th2_sum: float = 0.0
	var th3_sum: float = 0.0
	for run: Dictionary in runs:
		var s: Dictionary = run["summary"]
		var life: Dictionary = s["town_life"]
		var life_total: Dictionary = agg["town_life"]
		_add_counts(life_total, life)
		for key: String in ["mood_buckets", "enacted", "by_edict"]:
			_add_counts(life_total[key], life[key])
		if not (life["enacted"] as Dictionary).is_empty():
			life_total["matches_with_edicts"] += 1
		var sum: float = float(s["duration_s"])
		agg["match_length_avg_s"] = float(agg["match_length_avg_s"]) + sum
		if bool(s["match_over"]):
			agg["match_over"] = int(agg["match_over"]) + 1
		var winners: Dictionary = agg["winners"]
		var w: String = String(s["winner"])
		winners[w] = int(winners.get(w, 0)) + 1
		agg["winners"] = winners
		var b: Dictionary = s["battles"]
		agg["battles_avg"] = float(agg["battles_avg"]) + float(b["count"])
		_add_counts(agg["battle_kinds"], b["kinds"])
		agg["attacker_wins"] = int(agg["attacker_wins"]) + int(b["attacker_wins"])
		agg["defender_wins"] = int(agg["defender_wins"]) + int(b["defender_wins"])
		agg["draws"] = int(agg["draws"]) + int(b["draws"])
		agg["decisive"] = int(agg["decisive"]) + int(b["decisive"])
		var raids: Dictionary = s["raids"]
		agg["raids_launched"] = int(agg["raids_launched"]) + int(raids["launched"])
		agg["tiles_raided"] = int(agg["tiles_raided"]) + int(raids["tiles_raided"])
		agg["loot_gold"] = int(agg["loot_gold"]) + int(raids["loot_gold"])
		for key: String in agg["route_usage"]:
			_add_counts(agg["route_usage"][key], s["route_usage"][key])
		agg["captures"] = int(agg["captures"]) + int(s["captures"])
		var m: Dictionary = s["market"]
		agg["market_trades"] = int(agg["market_trades"]) + int(m["trades"])
		agg["market_units"] = int(agg["market_units"]) + int(m["units"])
		agg["market_gold"] = int(agg["market_gold"]) + int(m["gold"])
		agg["bank_fills"] = int(agg["bank_fills"]) + int(m["bank_fills"])
		agg["bank_units"] = int(agg["bank_units"]) + int(m["bank_units"])
		agg["board_trades"] = int(agg["board_trades"]) + int(m["board_trades"])
		_add_counts(agg["counter_roles"], s["combat"]["counter_hits_by_role"])
		var arc: Dictionary = s.get("arc", {})
		if not arc.is_empty():
			var cw: String = String(arc["crown_winner"]) if String(arc["crown_winner"]) != "" else "-"
			agg["crown_winners"][cw] = int(agg["crown_winners"].get(cw, 0)) + 1
			var why: String = String(arc["reason"]) if String(arc["reason"]) != "" else "running"
			agg["crown_reasons"][why] = int(agg["crown_reasons"].get(why, 0)) + 1
			_add_counts(agg["events"], arc["events"])
			for k: String in ["coalitions", "oaths", "mercenaries", "bandit_raids"]:
				agg[k] = int(agg[k]) + int(arc[k])
			_add_counts(agg["diplomacy"], arc.get("diplomacy", {}))
		_add_counts(agg["tags"], s["combat"]["tags"])
		_add_counts(agg["stances_armies"], s["stances"]["armies"])
		_add_counts(agg["stances_units"], s["stances"]["units"])
		_add_counts(agg["winner_stances"], s["stances"]["winner"])
		var trained: Dictionary = s["trained"]
		for owner: String in trained:
			_add_counts(agg["unit_trained"], trained[owner])
		for id: String in run["towns"]:
			var ts: Dictionary = run["towns"][id]
			agg["starvation"] = int(agg["starvation"]) + int(ts["starvation"])
			agg["grain_desertions"] = int(agg["grain_desertions"]) + int(ts["grain_desertions"])
			agg["gold_desertions"] = int(agg["gold_desertions"]) + int(ts["gold_desertions"])
			if float(ts["th2_s"]) >= 0.0:
				agg["th2_reached"] = int(agg["th2_reached"]) + 1
				th2_sum += float(ts["th2_s"])
			if float(ts["th3_s"]) >= 0.0:
				agg["th3_reached"] = int(agg["th3_reached"]) + 1
				th3_sum += float(ts["th3_s"])
			_add_counts(agg["unit_peak"], ts["units_peak"])
			_add_counts(agg["unit_final"], ts["units"])
		for sample: Dictionary in run["samples"]:
			for id: String in sample["towns"]:
				agg["grain_town_samples"] = int(agg["grain_town_samples"]) + 1
				if float(sample["towns"][id]["grain_balance"]) < 0.0:
					agg["grain_negative_town_samples"] = int(agg["grain_negative_town_samples"]) + 1
		for r: String in s["ask_ratios"]:
			var st: Dictionary = s["ask_ratios"][r]
			var ar: Dictionary = agg["ask_ratios"].get(r, {"n": 0, "sum": 0.0, "dry": 0})
			ar["n"] = int(ar["n"]) + int(st["liquid_samples"])
			ar["sum"] = float(ar["sum"]) + float(st["avg_ratio"]) * float(st["liquid_samples"])
			ar["dry"] = int(ar["dry"]) + int(st["dry_samples"])
			agg["ask_ratios"][r] = ar
	if n > 0:
		agg["match_length_avg_s"] = float(agg["match_length_avg_s"]) / float(n)
		agg["battles_avg"] = float(agg["battles_avg"]) / float(n)
	if int(agg["th2_reached"]) > 0:
		agg["th2_avg_s"] = th2_sum / float(agg["th2_reached"])
	if int(agg["th3_reached"]) > 0:
		agg["th3_avg_s"] = th3_sum / float(agg["th3_reached"])
	for r: String in agg["ask_ratios"]:
		var ar: Dictionary = agg["ask_ratios"][r]
		ar["avg_ratio"] = (float(ar["sum"]) / float(ar["n"])) if int(ar["n"]) > 0 else 0.0
		ar.erase("sum")
	var usage: Dictionary = agg["route_usage"]
	var attacks: Array = (usage["attack_routes"] as Dictionary).values()
	var total: int = 0
	for count: int in attacks:
		total += count
	usage["attacks"] = total
	usage["peak_route_share"] = float(attacks.max()) / total if total > 0 else 0.0
	var edge_counts: Array = (usage["attack_edges"] as Dictionary).values()
	usage["peak_edge_share"] = float(edge_counts.max()) / total if total > 0 else 0.0
	return agg


static func _add_counts(dst: Dictionary, src: Dictionary) -> void:
	for k: String in src:
		if src[k] is Array or src[k] is Dictionary:
			continue
		dst[k] = int(dst.get(k, 0)) + int(src[k])


# --- Printed markdown -----------------------------------------------------

static func markdown(report: Dictionary) -> String:
	var lines: Array[String] = []
	var meta: Dictionary = report["meta"]
	lines.append("# Playtest summary")
	lines.append("")
	lines.append("%d seeds x %d min, sampled every %ds. Map: %s. Player town AI: %s. Difficulty: %s." % [
		(meta["seeds"] as Array).size(), int(meta["minutes"]), int(meta["sample_every_s"]), String(meta["map_style"]).capitalize(),
		("human-like" if String(meta.get("player_mode", "ai")) == "human_like" else "yes") if bool(meta["player_ai"]) else "no (idle)", String(meta.get("difficulty", "normal")).capitalize()])
	lines.append("")
	var agg: Dictionary = report["aggregate"]
	lines.append("| seed | length | winner | battles | raids | tiles | loot g | captures | market | bank | starved | deserters | TH2 avg | TH3 avg |")
	lines.append("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for run: Dictionary in report["runs"]:
		var s: Dictionary = run["summary"]
		var th2: String = "-"
		var th3: String = "-"
		var t2: Array[float] = []
		var t3: Array[float] = []
		for id: String in run["towns"]:
			var ts: Dictionary = run["towns"][id]
			if float(ts["th2_s"]) >= 0.0:
				t2.append(float(ts["th2_s"]))
			if float(ts["th3_s"]) >= 0.0:
				t3.append(float(ts["th3_s"]))
		if not t2.is_empty():
			th2 = "%dm" % roundi(_avg(t2) / 60.0)
		if not t3.is_empty():
			th3 = "%dm" % roundi(_avg(t3) / 60.0)
		var starved: int = 0
		var deserters: int = 0
		for id: String in run["towns"]:
			starved += int(run["towns"][id]["starvation"])
			deserters += int(run["towns"][id]["grain_desertions"]) + int(run["towns"][id]["gold_desertions"])
		lines.append("| %d | %dm | %s | %d | %d | %d | %d | %d | %d | %d | %d | %d | %s | %s |" % [
			int(run["seed"]), roundi(float(s["duration_s"]) / 60.0),
			String(s["winner"]) if String(s["winner"]) != "" else "-",
			int(s["battles"]["count"]), int(s["raids"]["launched"]), int(s["raids"]["tiles_raided"]),
			int(s["raids"]["loot_gold"]), int(s["captures"]), int(s["market"]["trades"]),
			int(s["market"]["bank_fills"]), starved, deserters, th2, th3])
	var winners: Dictionary = agg["winners"]
	var usage: Dictionary = agg["route_usage"]
	lines.append("")
	lines.append("Winners: %s. Matches finished: %d/%d. Avg length: %.1f min. Avg battles: %.1f. Captures: %d. Starvation: %d, grain desertions: %d, gold desertions: %d." % [
		_json_inline(winners), int(agg["match_over"]), int(agg["runs"]),
		float(agg["match_length_avg_s"]) / 60.0, float(agg["battles_avg"]), int(agg["captures"]),
		int(agg["starvation"]), int(agg["grain_desertions"]), int(agg["gold_desertions"])])
	lines.append("Attacker wins: %d, defender wins: %d, draws: %d, decisive: %d. Raids: %d launched, %d tiles, %d gold. Market: %d fills (%d bank), %d units, %d gold; board %d." % [
		int(agg["attacker_wins"]), int(agg["defender_wins"]), int(agg["draws"]), int(agg["decisive"]),
		int(agg["raids_launched"]), int(agg["tiles_raided"]), int(agg["loot_gold"]),
		int(agg["market_trades"]), int(agg["bank_fills"]), int(agg["market_units"]), int(agg["market_gold"]),
		int(agg["board_trades"])])
	lines.append("Side stances (armies): %s. Counter hits by role: %s. Tags: %s." % [
		_json_inline(agg["stances_armies"]), _json_inline(agg["counter_roles"]), _json_inline(agg["tags"])])
	lines.append("Attack legs: %d across %d routes. Busiest route: %.1f%%. Busiest edge: %.1f%%." % [
		int(usage["attacks"]), (usage["attack_routes"] as Dictionary).size(),
		float(usage["peak_route_share"]) * 100.0, float(usage["peak_edge_share"]) * 100.0])
	lines.append("Route types by army order, attack and raid: %s / %s / %s. Chokepoint battles: %s." % [
		_json_inline(usage["army_types"]), _json_inline(usage["attack_types"]),
		_json_inline(usage["raid_types"]), _json_inline(usage["battles_by_terrain"])])
	lines.append("")
	lines.append("| Busiest attack routes (both directions) | Attacks | Raids |")
	lines.append("| --- | ---: | ---: |")
	var routes: Dictionary = usage["attack_routes"]
	var route_keys: Array = routes.keys()
	route_keys.sort_custom(func(a: String, b: String) -> bool: return int(routes[a]) > int(routes[b]))
	for route: String in route_keys.slice(0, 5):
		lines.append("| %s | %d | %d |" % [route, int(routes[route]), int(usage["raid_routes"].get(route, 0))])
	lines.append("Units trained: %s." % _json_inline(agg["unit_trained"]))
	lines.append("Crowns: winners %s, reasons %s. Final crowns per run: %s." % [
		_json_inline(agg["crown_winners"]), _json_inline(agg["crown_reasons"]), _crowns_runs(report["runs"])])
	lines.append("World events: %s. Bandit raids: %d. Mercenaries hired: %d. Coalitions: %d. Vengeance oaths: %d." % [
		_json_inline(agg["events"]), int(agg["bandit_raids"]), int(agg["mercenaries"]), int(agg["coalitions"]), int(agg["oaths"])])
	var life: Dictionary = agg["town_life"]
	lines.append("Town life: mood samples %s. Strikes %d, mood-triggered revolts %d. Edicts enacted in %d/%d matches, by lord %s and by edict %s." % [
		_json_inline(life["mood_buckets"]), int(life["strikes"]), int(life["revolts"]),
		int(life["matches_with_edicts"]), int(agg["runs"]), _json_inline(life["enacted"]), _json_inline(life["by_edict"])])
	var dip: Dictionary = agg.get("diplomacy", {})
	lines.append("Diplomacy: pacts %d, alliances %d, betrayals %d, tributes %d (%d gold), trade deals %d, joint attacks %d, ceasefires %d, defence joins %d, voided %d, lord messages %d." % [
		int(dip.get("pacts", 0)), int(dip.get("alliances", 0)), int(dip.get("betrayals", 0)), int(dip.get("tributes", 0)),
		int(dip.get("tribute_gold", 0)), int(dip.get("trade_deals", 0)), int(dip.get("joint_attacks", 0)),
		int(dip.get("ceasefires", 0)), int(dip.get("defence_joins", 0)), int(dip.get("voided", 0)), int(dip.get("messages", 0))])
	lines.append(alliance_ops_line(dip))
	var whys: PackedStringArray = []
	for k: String in dip:
		if k.contains(":"):
			whys.append("%s=%d" % [k, int(dip[k])])
	lines.append("Joint-op refusals / breaks: %s." % ", ".join(whys))
	lines.append("Ask ratios: %s." % _json_inline(agg["ask_ratios"]))
	lines.append(trade_roads_line(report["runs"], dip))
	lines.append(sieges_line(report["runs"]))
	lines.append(chronicle_line(report["runs"]))
	lines.append(accords_line(report["runs"]))
	if String(meta.get("player_mode", "ai")) == "human_like":
		lines.append_array(human_markdown(report))
	return "\n".join(lines)


## Issue #182: the human-like player's table and headline.
static func human_markdown(report: Dictionary) -> Array[String]:
	var lines: Array[String] = ["", "## Human-like player", ""]
	lines.append("| seed | result | crowns | first raid on it | attacked | battles (won) | lost / killed | towns lost | grain deserters | longest quiet | boring | APM |")
	lines.append("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for run: Dictionary in report["runs"]:
		var h: Dictionary = run.get("human", {})
		if h.is_empty():
			continue
		var fr: float = float(h["first_raid_on_s"])
		lines.append("| %d | %s | %d | %s | %d | %d (%d) | %d / %d | %d | %d | %.1fm | %d | %.1f |" % [
			int(run["seed"]), String(h["result"]), int(h["final_crowns"]),
			"%.1fm" % (fr / 60.0) if fr >= 0.0 else "never", int(h["times_attacked"]),
			int(h["battles"]), int(h["battles_won"]), int(h["units_lost"]), int(h["units_killed"]),
			int(h["towns_lost"]), int(h["grain_desertions"]), float(h["longest_quiet_s"]) / 60.0,
			int(h["boring_stretches"]), float(h.get("apm", 0.0))])
	var a: Dictionary = report.get("human", {})
	if not a.is_empty():
		lines.append("")
		lines.append("Human-like: wins %d/%d (%s). First raid on it avg %s (never raided in %d). Attacked %.1f times/match, %.1f units lost/match, %d towns lost. Grain desertions %d. Boring stretches %d (in %d runs), longest quiet max %.1fm avg %.1fm. Final crowns avg %.1f, curve (every 5 min) %s. APM %.1f. Pacts %d, commanders %d." % [
			int(a["wins"]), int(a["runs"]), _json_inline(a["results"]),
			"%.1fm" % (float(a["first_raid_on_avg_s"]) / 60.0) if float(a["first_raid_on_avg_s"]) >= 0.0 else "-",
			int(a["never_raided"]), float(a["attacked_avg"]), float(a["units_lost_avg"]), int(a["towns_lost"]),
			int(a["grain_desertions"]), int(a["boring_stretches"]), int(a["runs_with_boring"]),
			float(a["longest_quiet_max_s"]) / 60.0, float(a["longest_quiet_avg_s"]) / 60.0,
			float(a["final_crowns_avg"]), str(a["crowns_curve_avg"]), float(a["apm_avg"]), int(a["pacts"]), int(a["commanders"])])
		lines.append("Human-like Diplomacy 3: %s." % _json_inline(a.get("d3", {})))
	return lines


static func _crowns_runs(runs: Array) -> String:
	var parts: PackedStringArray = []
	for run: Dictionary in runs:
		var arc: Dictionary = (run["summary"] as Dictionary).get("arc", {})
		parts.append("%d %s" % [int(run["seed"]), _json_inline(arc.get("crowns", {}))])
	return "; ".join(parts)


static func _avg(values: Array[float]) -> float:
	var total: float = 0.0
	for v: float in values:
		total += v
	return total / float(values.size()) if values.size() > 0 else 0.0


static func _json_inline(d: Dictionary) -> String:
	if d.is_empty():
		return "-"
	var parts: Array[String] = []
	for k: String in d:
		var v: Variant = d[k]
		var label: String = k if k != "" else "none"
		if v is float:
			parts.append("%s=%.2f" % [label, float(v)])
		elif v is Dictionary:
			parts.append("%s=%s" % [label, _json_inline(v)])
		else:
			parts.append("%s=%s" % [label, str(v)])
	return ", ".join(parts)


## Issue #191: joint attack / aid summary line from the summed diplomacy stats.
static func alliance_ops_line(dip: Dictionary) -> String:
	var ex: int = int(dip.get("joint_executed", 0))
	return ("Joint ops: proposed %d, accepted %d, refused %d, executed %d (in %d matches), broken %d, failed %d, won %d (%d%%), " +
		"arrival spread avg %.1fs; player proposed %d, joined %d. Aid: requests %d, army %d, gold/grain %d, refused %d, ignored %d; " +
		"player asked %d, asked of player %d, player answered %d; ally-attack alerts %d.") % [
		int(dip.get("joint_proposed", 0)), int(dip.get("joint_accepted", 0)), int(dip.get("joint_refused", 0)), ex,
		int(dip.get("joint_matches", 0)), int(dip.get("joint_broken", 0)), int(dip.get("joint_failed", 0)),
		int(dip.get("joint_won", 0)), roundi(100.0 * int(dip.get("joint_won", 0)) / maxf(ex, 1.0)),
		float(dip.get("joint_spread_sum", 0)) / maxf(ex, 1.0),
		int(dip.get("joint_player_proposed", 0)), int(dip.get("joint_player_joined", 0)),
		int(dip.get("aid_requests", 0)), int(dip.get("aid_army", 0)), int(dip.get("aid_gold", 0)), int(dip.get("aid_refused", 0)),
		int(dip.get("aid_ignored", 0)), int(dip.get("aid_player_requested", 0)), int(dip.get("aid_to_player", 0)),
		int(dip.get("aid_player_answered", 0)), int(dip.get("ally_attack_alerts", 0))]

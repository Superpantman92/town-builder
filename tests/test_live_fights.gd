extends GutTest
## B1 follow-up (#109): every road and outskirts fight is a live Engagement on
## the world map, stepped over game time. None of them calls
## BattleSim.run_to_end (instant resolve) or opens the Battle view.


func before_each() -> void:
	Game.new_game(33)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		(Game.towns[id] as Town).units = {}


func after_each() -> void:
	Game.paused = false


func _army(town_id: String, units: Dictionary) -> Army:
	Town.add_units(Game.town(town_id).units, units)
	return Game.create_army(town_id, units)


func _defend_outskirts(town_id: String, units: Dictionary) -> Army:
	var d: Army = _army(town_id, units)
	assert_true(Game.issue_order(d.id, Army.Order.DEFEND_OUTSKIRTS, town_id))
	assert_eq(d.state, Army.State.DEPLOYED)
	return d


func _step_until(cond: Callable, max_seconds: float, dt: float = 0.1) -> void:
	var t: float = 0.0
	while not bool(cond.call()) and t < max_seconds:
		Game.step(dt)
		t += dt


static func _alive(e: Engagement) -> int:
	var n: int = 0
	for s: BattleSim.Soldier in e.sim.soldiers:
		if s.alive:
			n += 1
	return n


## Steps the world in 0.1 s slices until `e` ends. Returns what happened:
## ticks, game seconds, sim time, distinct moments soldiers died, and the
## run_to_end calls made while the fight was on.
func _watch(e: Engagement, max_seconds: float = 400.0) -> Dictionary:
	var calls0: int = BattleSim.run_to_end_calls
	var clock0: float = Game.clock
	var ticks: int = 0
	var death_ticks: int = 0
	var last_alive: int = _alive(e)
	var start_alive: int = last_alive
	while Game.engagements.has(e) and Game.clock - clock0 < max_seconds:
		Game.step(0.1)
		ticks += 1
		var now: int = _alive(e)
		if now < last_alive:
			death_ticks += 1
		last_alive = now
	return {"ticks": ticks, "seconds": Game.clock - clock0, "sim_time": e.sim.time,
		"death_ticks": death_ticks, "start_alive": start_alive, "end_alive": last_alive,
		"instant_calls": BattleSim.run_to_end_calls - calls0, "ended": not Game.engagements.has(e)}


func _assert_live(w: Dictionary) -> void:
	assert_true(bool(w["ended"]), "the fight ends")
	assert_gt(int(w["ticks"]), 10, "lasts many sim steps")
	assert_gt(float(w["sim_time"]), 2.0, "runs over game time")
	assert_gt(int(w["death_ticks"]), 1, "soldiers die over time, not all at once")
	assert_lt(int(w["end_alive"]), int(w["start_alive"]))
	assert_eq(int(w["instant_calls"]), 0, "run_to_end is never called")


func test_raid_vs_defend_outskirts_is_live() -> void:
	var d: Army = _defend_outskirts("player", {"footman": 10})
	var r: Army = _army("baron", {"footman": 12})
	Game.issue_order(r.id, Army.Order.RAID, "player")
	_step_until(func() -> bool: return not Game.engagements.is_empty(), 300.0)
	assert_eq(Game.engagements.size(), 1)
	var e: Engagement = Game.engagements[0]
	assert_eq(e.site_id, "player", "fought in the outskirts")
	assert_true(e.has_army(d) and e.has_army(r))
	_assert_live(_watch(e))
	assert_true(Game.pending_battle.is_empty(), "no Battle view")


func test_attack_arriving_at_defend_outskirts_is_live_then_walls() -> void:
	var d: Army = _defend_outskirts("player", {"footman": 4})
	var a: Army = _army("baron", {"trained_footman": 40})
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, "player"))
	# Put the attacker on the doorstep so it arrives this tick: the
	# _order_battle path, not the outskirts patrol.
	a.travelled = a.path_length - 0.01
	var calls0: int = BattleSim.run_to_end_calls
	Game.step(0.1)
	assert_eq(Game.engagements.size(), 1, "arrival starts a live outskirts fight")
	var e: Engagement = Game.engagements[0]
	assert_eq(e.site_id, "player")
	assert_eq(e.side_of(a), BattleSim.ATTACKER)
	assert_eq(e.side_of(d), BattleSim.DEFENDER)
	assert_eq(BattleSim.run_to_end_calls, calls0, "no instant resolve on arrival")
	assert_eq(Game.player_town().owner, "player", "walls not assaulted yet")
	_assert_live(_watch(e))
	assert_true(Game.armies.has(a) and a.order == Army.Order.ATTACK, "attacker won and keeps its order")
	assert_eq(BattleSim.run_to_end_calls, calls0, "wall step waits for the re-form")
	# After the 3 s re-form it re-arrives and assaults the walls (Phase B2
	# keeps that on the resolver for now).
	_step_until(func() -> bool: return BattleSim.run_to_end_calls > calls0, 10.0)
	assert_eq(BattleSim.run_to_end_calls, calls0 + 1, "one wall assault after the outskirts win")
	assert_true(Game.events.any(func(l: String) -> bool: return l.contains("Phase B2")), "logged as B2 scope")


func test_attack_beaten_in_outskirts_never_reaches_walls() -> void:
	_defend_outskirts("player", {"trained_footman": 30})
	var a: Army = _army("baron", {"footman": 6})
	Game.issue_order(a.id, Army.Order.ATTACK, "player")
	a.travelled = a.path_length - 0.01
	var calls0: int = BattleSim.run_to_end_calls
	Game.step(0.1)
	assert_eq(Game.engagements.size(), 1)
	_watch(Game.engagements[0])
	_step_until(func() -> bool: return not Game.armies.has(a) or a.mode == Army.Mode.RETURN, 5.0)
	Game.step(5.0)
	assert_eq(BattleSim.run_to_end_calls, calls0, "no wall assault after losing outside")


func test_attack_vs_outskirts_is_deterministic() -> void:
	var out: Array[Dictionary] = []
	for i: int in 2:
		before_each()
		_defend_outskirts("player", {"footman": 8, "bowman": 4})
		var a: Army = _army("baron", {"footman": 12})
		Game.issue_order(a.id, Army.Order.ATTACK, "player")
		a.travelled = a.path_length - 0.01
		Game.step(0.1)
		var w: Dictionary = _watch(Game.engagements[0])
		out.append({"ticks": w["ticks"], "end_alive": w["end_alive"], "units": a.units.duplicate()})
	assert_eq(out[0], out[1], "same seed, same fight")


func test_road_meeting_is_live() -> void:
	var a: Army = _army("player", {"footman": 12})
	var b: Army = _army("baron", {"footman": 12})
	Game.issue_order(a.id, Army.Order.ATTACK, "baron")
	Game.issue_order(b.id, Army.Order.ATTACK, "player")
	_step_until(func() -> bool: return not Game.engagements.is_empty(), 300.0)
	assert_eq(Game.engagements.size(), 1)
	var e: Engagement = Game.engagements[0]
	assert_eq(e.site_id, "", "on the road")
	_assert_live(_watch(e))


func test_legacy_send_army_raid_is_live() -> void:
	var d: Army = _defend_outskirts("player", {"footman": 10})
	Town.add_units(Game.town("baron").units, {"footman": 12})
	var r: Army = Game.send_army("baron", "player", {"footman": 12}, Army.Mode.RAID)
	assert_not_null(r)
	assert_eq(r.order, Army.Order.RAID, "legacy RAID -> RAID order")
	assert_true(r.disband_on_return)
	assert_true(Game.warnings.has(r.id), "target still warned")
	_step_until(func() -> bool: return not Game.engagements.is_empty(), 300.0)
	assert_eq(Game.engagements.size(), 1)
	var e: Engagement = Game.engagements[0]
	assert_true(e.has_army(r) and e.has_army(d))
	_assert_live(_watch(e))


func test_legacy_send_army_capture_is_an_attack_order() -> void:
	Town.add_units(Game.town("baron").units, {"footman": 5})
	var a: Army = Game.send_army("baron", "player", {"footman": 5}, Army.Mode.CAPTURE)
	assert_eq(a.order, Army.Order.ATTACK)
	assert_eq(a.mode, Army.Mode.CAPTURE)


func test_order_less_army_gets_an_order_on_arrival() -> void:
	# Anything still making bare armies (no order) is routed through the orders.
	var d: Army = _defend_outskirts("player", {"footman": 10})
	Town.add_units(Game.town("baron").units, {"footman": 12})
	Town.add_units(Game.town("baron").away, {"footman": 12})
	Game.town("baron").units = {}
	var a := Army.create(900, "baron", "baron", "player", Army.Mode.CAPTURE, {"footman": 12}, Game.roads)
	Game.armies.append(a)
	a.travelled = a.path_length - 0.01
	var calls0: int = BattleSim.run_to_end_calls
	Game.step(0.1)
	assert_eq(a.order, Army.Order.ATTACK)
	assert_eq(Game.engagements.size(), 1)
	assert_true(Game.engagements[0].has_army(d))
	assert_eq(BattleSim.run_to_end_calls, calls0)

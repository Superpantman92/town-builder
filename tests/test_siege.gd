extends GutTest
## Phase B2 (docs/REDESIGN_ARMIES_UI.md 1.6, 1.7): wall and garrison assaults
## are live siege Engagements on the world map: archers in wall-top slots,
## melee behind the gate, rams at the gate, a breach, then the 60 s capture
## ring on the Town Hall. Seeded and deterministic.

const Runner := preload("res://tests/sim_runner.gd")


func before_each() -> void:
	Game.new_game(41)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		t.units = {}
		t.stock["gold"] = 10000


func after_each() -> void:
	Game.paused = false


func _army(town_id: String, units: Dictionary) -> Army:
	Town.add_units(Game.town(town_id).units, units)
	return Game.create_army(town_id, units)


## Orders `units` from the player at `target` and puts them on its doorstep.
func _assault(target: String, units: Dictionary, wall: int, garrison: Dictionary) -> Army:
	var dest: Town = Game.site(target)
	dest.set_level("wall", wall)
	dest.units = garrison.duplicate()
	var a: Army = _army("player", units)
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, target))
	a.fight_to_last = true
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	return a


static func _on_wall(e: Engagement) -> Array[BattleSim.Soldier]:
	var out: Array[BattleSim.Soldier] = []
	for s: BattleSim.Soldier in e.sim.soldiers:
		if s.on_wall:
			out.append(s)
	return out


func test_alliance_formed_during_the_march_aborts_the_siege() -> void:
	var dest: Town = Game.site("baron")
	dest.set_level("wall", 2)
	dest.units = {"footman": 8, "bowman": 10}
	var a: Army = _army("player", {"trained_footman": 20})
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, "baron"))
	Game.diplomacy.make_alliance("player", "baron")
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	assert_null(Game.siege_at("baron"), "no siege on a new ally")
	assert_eq(a.mode, Army.Mode.RETURN, "the army turns home instead")


func test_retreat_is_allowed_after_the_siege_starts() -> void:
	var a: Army = _assault("baron", {"trained_footman": 40}, 2, {"footman": 8, "bowman": 10})
	var e: Engagement = Game.siege_at("baron")
	assert_not_null(e, "at the walls")
	assert_true(a.order_locked(), "the 75% lock would block a march order")
	assert_eq(Game.order_block_reason(a.id, Army.Order.RETREAT), "", "but Retreat is the way out")
	assert_true(Game.issue_order(a.id, Army.Order.RETREAT))
	assert_true(e.retreating.has(a.id), "the battle starts the retreat")


func test_attack_on_walled_town_is_a_live_siege_with_wall_slots() -> void:
	var a: Army = _assault("baron", {"trained_footman": 40}, 2, {"footman": 8, "bowman": 10})
	var e: Engagement = Game.siege_at("baron")
	assert_not_null(e, "arrival starts a siege engagement at the town")
	assert_true(e.siege)
	assert_eq(e.side_of(a), BattleSim.ATTACKER)
	assert_true(Game.town("baron").units.is_empty(), "the garrison is out on the walls")
	var wall: Array[BattleSim.Soldier] = _on_wall(e)
	assert_eq(wall.size(), 10, "every bowman in a wall-top slot")
	for s: BattleSim.Soldier in wall:
		assert_almost_eq(s.reach, 20.0 * 1.25, 0.001, "+25% range on the wall")
		assert_gt(e.soldier_world(s).y, 2.0, "drawn on the wall top")
	for s: BattleSim.Soldier in e.sim.soldiers:
		if s.team == BattleSim.DEFENDER and not s.ranged:
			assert_almost_eq(s.pos.y, float(Defs.mil("melee_gate_depth")), 0.01, "melee 6 m inside the gate")
	# The gate takes damage over time, not all at once.
	var gate_samples: Array[float] = []
	var ticks: int = 0
	while Game.engagements.has(e) and ticks < 3000:
		Game.step(0.1)
		ticks += 1
		if ticks % 50 == 0:
			gate_samples.append(e.sim.gate_hp)
	assert_gt(ticks, 100, "the siege lasts many ticks")
	assert_gt(gate_samples.size(), 3)
	var distinct: Dictionary = {}
	for i: int in gate_samples.size():
		distinct[snappedf(gate_samples[i], 0.01)] = true
		if i > 0:
			assert_lte(gate_samples[i], gate_samples[i - 1] + 0.001, "the gate only loses hp")
	assert_gte(distinct.size(), 3, "gate hp falls step by step over many seconds, not in one go")
	assert_lt(gate_samples[gate_samples.size() - 1], e.sim.gate_max_hp, "gate damaged")
	assert_false(Game.events.any(func(l: String) -> bool: return l.contains("quick-resolved")))


func test_defend_walls_army_takes_wall_slots_with_bonuses() -> void:
	var dest: Town = Game.player_town()
	dest.set_level("wall", 2)
	var d: Army = _army("player", {"bowman": 6, "footman": 6})
	assert_true(Game.issue_order(d.id, Army.Order.DEFEND_WALLS, "player"))
	assert_eq(d.state, Army.State.DEPLOYED)
	var b: Army = _army("baron", {"footman": 30})
	assert_true(Game.issue_order(b.id, Army.Order.ATTACK, "player"))
	b.travelled = b.path_length - 0.01
	Game.step(0.1)
	var e: Engagement = Game.siege_at("player")
	assert_not_null(e)
	assert_eq(e.side_of(d), BattleSim.DEFENDER, "Defend Walls army mans the walls")
	var archers: int = 0
	for s: BattleSim.Soldier in e.soldiers_of(d):
		if s.ranged:
			assert_true(s.on_wall, "ranged units in wall slots")
			archers += 1
			# Half ranged damage taken on the wall.
			var hp0: float = s.hp
			var p := BattleSim.Projectile.new()
			p.dmin = 20.0
			p.dmax = 20.0
			p.team = BattleSim.ATTACKER
			e.sim._hit_by(p, s)
			assert_almost_eq(hp0 - s.hp, maxf(20.0 - s.armour, 1.0) * 0.5, 0.01)
		else:
			assert_false(s.on_wall, "melee can't climb")
	assert_eq(archers, 6)
	# Melee attackers can't target wall archers.
	var att: BattleSim.Soldier = e.soldiers_of(b)[0]
	for s: BattleSim.Soldier in e.soldiers_of(d):
		if s.on_wall:
			assert_false(e.sim._valid_target(att, s))


func test_siege_engine_breaches_an_l3_wall() -> void:
	watch_signals(Game)
	_assault("baron", {"trained_footman": 40, "siege_engine": 2}, 3, {"footman": 4, "bowman": 6})
	var e: Engagement = Game.siege_at("baron")
	assert_not_null(e)
	var t: float = 0.0
	while Game.engagements.has(e) and not e.sim.gate_open() and t < 600.0:
		Game.step(0.1)
		t += 0.1
	assert_true(e.sim.gate_open(), "the ram breaks the L3 gate")
	assert_gt(t, 5.0, "after battering it for a while")
	assert_eq(Game.town("baron").breach, "gate", "broken gate shown on the map")
	assert_signal_emitted(Game, "walls_changed")
	assert_true(Game.events.any(func(l: String) -> bool: return l.contains("BREACH")))


func test_l3_wall_holds_without_a_siege_engine() -> void:
	var a: Army = _assault("baron", {"trained_footman": 40, "catapult": 2}, 3, {"footman": 4, "bowman": 6})
	var e: Engagement = Game.siege_at("baron")
	var t: float = 0.0
	while Game.engagements.has(e) and t < 900.0:
		Game.step(0.5)
		t += 0.5
	assert_false(e.sim.gate_open(), "catapults only chip an L3 wall")
	assert_eq(Game.town("baron").owner, "baron")
	assert_true(Game.events.any(func(l: String) -> bool: return l.contains("needs a Siege Engine")))
	assert_true(not Game.armies.has(a) or a.mode == Army.Mode.RETURN)


func test_capture_completes_after_60_seconds_of_holding_the_hall() -> void:
	var baron: Town = Game.town("baron")
	baron.stock["wood"] = 80.0
	_assault("baron", {"trained_footman": 40, "siege_engine": 1}, 1, {"footman": 3})
	var e: Engagement = Game.siege_at("baron")
	var t: float = 0.0
	while Game.engagements.has(e) and not e.sim.capture_started and t < 600.0:
		Game.step(0.1)
		t += 0.1
	assert_true(e.sim.capture_started, "breach, then the capture ring starts")
	assert_eq(baron.owner, "baron", "not captured the moment they get in")
	var started: float = Game.clock
	while baron.owner == "baron" and Game.clock - started < 200.0:
		Game.step(0.1)
	assert_eq(baron.owner, "player", "captured")
	assert_gte(Game.clock - started, float(Defs.mil("capture_time")) - 0.2, "after holding the ring 60 s")
	assert_lt(Game.clock - started, float(Defs.mil("capture_time")) + 20.0)
	assert_null(Game.siege_at("baron"))
	assert_eq(baron.breach, "", "gate repaired once it is over")


func test_capture_timer_pauses_while_a_defender_is_in_the_ring() -> void:
	var sim := BattleSim.new(BattleSim.Context.TOWN_HOLD, 1, 5)
	sim.enable_capture(Vector2(0, 20))
	sim.gate_hp = 0.0
	for i: int in int(Defs.mil("capture_min_units")):
		var s: BattleSim.Soldier = sim.add_soldier("footman", BattleSim.ATTACKER,
			Vector2(-4.5 + float(i % 5) * 1.8, 17.5 + float(i / 5) * 1.8))
		s.dmin = 0.0
		s.dmax = 0.0
		s.structures_only = true  # stay on the square instead of chasing the defender
	var def: BattleSim.Soldier = sim.add_soldier("footman", BattleSim.DEFENDER, Vector2(1, 20))
	def.hp = 1e9
	def.dmin = 0.0
	def.dmax = 0.0
	Runner.play(sim, 0.1, 30.0)
	assert_true(sim.capture_started, "10 attackers hold the square")
	assert_true(sim.capture_paused)
	assert_almost_eq(sim.capture_progress, 0.0, 0.001, "paused while a defender is in the ring")
	sim.withdraw(def)
	var t0: float = sim.time
	Runner.play(sim, 0.1, t0 + 100.0)
	assert_true(sim.finished)
	assert_true(sim.captured)
	assert_eq(sim.winner, BattleSim.ATTACKER)
	assert_almost_eq(sim.time - t0, float(Defs.mil("capture_time")), 0.25, "60 s once the ring is clear")


func test_capture_needs_ten_attackers_in_the_ring() -> void:
	var sim := BattleSim.new(BattleSim.Context.TOWN_HOLD, 1, 6)
	sim.enable_capture(Vector2(0, 20))
	sim.gate_hp = 0.0
	for i: int in int(Defs.mil("capture_min_units")) - 1:
		var s: BattleSim.Soldier = sim.add_soldier("footman", BattleSim.ATTACKER, Vector2(0, 20))
		s.dmin = 0.0
		s.dmax = 0.0
	Runner.play(sim, 0.1, 30.0)
	assert_false(sim.capture_started, "9 units cannot start the 60 s timer")
	assert_almost_eq(sim.capture_progress, 0.0, 0.001, "no progress without 10 in the ring")
	assert_false(sim.captured)


func test_started_capture_stalled_ends_at_the_siege_time_limit() -> void:
	var sim := BattleSim.new(BattleSim.Context.TOWN_HOLD, 1, 7)
	sim.enable_capture(Vector2(0, 20))
	sim.gate_hp = 0.0
	for i: int in int(Defs.mil("capture_min_units")):
		var s: BattleSim.Soldier = sim.add_soldier("footman", BattleSim.ATTACKER, Vector2(0, 20))
		s.dmin = 0.0
		s.dmax = 0.0
	Runner.play(sim, 0.1, 1.0)
	assert_true(sim.capture_started)
	# A defender in the ring pauses it until the 600 s siege limit.
	var def: BattleSim.Soldier = sim.add_soldier("footman", BattleSim.DEFENDER, Vector2(1, 20))
	def.hp = 1e9
	def.dmin = 0.0
	def.dmax = 0.0
	sim.time_limit = sim.time + 5.0
	Runner.play(sim, 0.1, sim.time_limit + 5.0)
	assert_true(sim.finished, "the siege cannot stall forever")
	assert_eq(sim.winner, BattleSim.DEFENDER, "time limit is a defender hold")
	assert_false(sim.captured)


func test_catapults_damage_segments_and_splash_wall_archers() -> void:
	var sim := BattleSim.new(BattleSim.Context.TOWN_HOLD, 3, 3)
	var cat: BattleSim.Soldier = sim.add_soldier("catapult", BattleSim.ATTACKER, Vector2(0, -25))
	cat.accuracy = 1.0
	var archer: BattleSim.Soldier = sim.place_defender("bowman", null)
	assert_true(archer.on_wall)
	var hp0: float = archer.hp
	var wall0: float = sim.wall_hp
	sim.launch(cat, archer)
	for i: int in 40:
		sim.advance_projectiles(0.1)
	assert_lt(archer.hp, hp0, "splash hits the archer on the wall")
	assert_lt(sim.wall_hp, wall0, "and chips the segment")


func test_wall_breach_opens_a_gap() -> void:
	var sim := BattleSim.new(BattleSim.Context.TOWN_HOLD, 1, 3)
	assert_false(sim.gate_open())
	sim._damage_wall(sim.wall_hp + 10.0, Vector2(4, 0))
	assert_true(sim.wall_breached)
	assert_true(sim.gate_open(), "melee can path through the gap")
	assert_true(sim.impacts.any(func(i: Dictionary) -> bool: return i["kind"] == "wall_breach"))


func test_siege_is_deterministic_for_a_seed() -> void:
	var out: Array[Dictionary] = []
	for i: int in 2:
		before_each()
		var a: Army = _assault("baron", {"trained_footman": 30, "bowman": 10, "siege_engine": 1}, 3, {"footman": 6, "bowman": 8})
		var e: Engagement = Game.siege_at("baron")
		var ticks: int = 0
		while Game.engagements.has(e) and ticks < 6000:
			Game.step(0.1)
			ticks += 1
		out.append({"ticks": ticks, "owner": Game.town("baron").owner, "units": a.units.duplicate(),
			"gate": e.sim.gate_hp, "kills": e.sim.kills.size()})
	assert_eq(out[0], out[1], "same seed, same siege")


func test_far_sim_matches_near_sim_over_200_seeds() -> void:
	var att: Dictionary = {"footman": 7, "spearman": 3, "bowman": 4}
	var def: Dictionary = {"footman": 7, "spearman": 3, "bowman": 4}
	var wins: Array[int] = [0, 0]
	var left: Array[float] = [0.0, 0.0]
	for seed_value: int in range(1, 201):
		for far: int in 2:
			var sim: BattleSim = Runner.build(att, null, def, null, {"seed": seed_value, "battle_context": BattleSim.Context.ROAD})
			sim.set_far(far == 1)
			var r: BattleResult = Runner.play(sim, 0.1)
			if r.attacker_won:
				wins[far] += 1
			left[far] += float(Town.count_units(r.attacker_survivors) + Town.count_units(r.defender_survivors))
	var near_rate: float = wins[0] / 200.0
	var far_rate: float = wins[1] / 200.0
	gut.p("near win rate %.3f, far win rate %.3f, survivors %.1f vs %.1f" % [near_rate, far_rate, left[0] / 200.0, left[1] / 200.0])
	assert_lt(absf(near_rate - far_rate), 0.10, "attacker win rate within 10%")
	assert_lt(absf(left[0] - left[1]) / maxf(left[0], 1.0), 0.10, "survivors within 10%")
	assert_gt(near_rate, 0.2, "a real contest, not a foregone result")
	assert_lt(near_rate, 0.8)


func test_far_engagements_tick_at_5hz() -> void:
	# Issue #217: the tick rate follows who fights, never the camera.
	var a: Army = _army("player", {"footman": 10})
	var b: Army = _army("baron", {"footman": 10})
	Game.issue_order(a.id, Army.Order.ATTACK, "baron")
	Game.issue_order(b.id, Army.Order.ATTACK, "player")
	var t: float = 0.0
	while Game.engagements.is_empty() and t < 300.0:
		Game.step(0.5)
		t += 0.5
	var e: Engagement = Game.engagements[0]
	Game.has_view = true
	Game.view_point = e.center + Vector3(500, 0, 0)
	Game.step(0.1)
	assert_false(e.sim.far, "player fights stay near even when the camera is away")
	assert_almost_eq(e.sim.tick, 0.1, 0.0001, "near: 10 Hz")
	assert_true(Game.view_far(e), "visuals still know the camera is far")
	Game.view_point = e.center
	Game.step(0.1)
	assert_false(e.sim.far)
	assert_false(Game.view_far(e))
	Game.has_view = false
	assert_true(Game._player_in_engagement(e))
	# The same fight without the player (an AI-vs-AI battle) runs far.
	a.owner = "merchant"
	Game.step(0.1)
	assert_true(e.sim.far, "AI-only fights run on the far tick")
	assert_almost_eq(e.sim.tick, 0.2, 0.0001, "far: 5 Hz")


func test_no_battle_scene_code_remains() -> void:
	for path: String in ["res://scenes/battle/battle.tscn", "res://scripts/battle/battle_view.gd",
			"res://scripts/battle/soldier_layer.gd", "res://scripts/sim/battle_resolver.gd",
			"res://scenes/art/battle_wall.tscn", "res://scenes/art/siege.tscn"]:
		assert_false(FileAccess.file_exists(path), "%s is gone" % path)
	assert_false(DirAccess.dir_exists_absolute("res://scenes/battle"))
	for m: String in ["finish_battle", "open_skirmish"]:
		assert_false(Game.has_method(m), "Game.%s is gone" % m)
	assert_false(Game.has_signal("battle_started"))
	assert_null(Game.get("pending_battle"))
	assert_false(BattleSim.new().has_method("run_to_end"), "no instant resolver")

extends GutTest
## Issue #212: siege camps, engines built on site, sallies, breaches that stay
## until repaired, starvation and relief armies (data/siege.json, GDD 46).


func before_each() -> void:
	Game.new_game(41)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		t.units = {}
		t.stock["gold"] = 10000
		t.stock["wood"] = 1000
		t.stock["stone"] = 1000


func after_each() -> void:
	Game.paused = false


func _army(town_id: String, units: Dictionary) -> Army:
	Town.add_units(Game.town(town_id).units, units)
	return Game.create_army(town_id, units)


## The player's army invests `target` (wall `wall`, garrison `garrison`).
func _invest(target: String, units: Dictionary, wall: int, garrison: Dictionary) -> Army:
	var dest: Town = Game.site(target)
	dest.set_level("wall", wall)
	dest.units = garrison.duplicate()
	var a: Army = _army("player", units)
	assert_true(Game.set_siege_plan(a.id, "invest"))
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, target))
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	return a


func _run(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		Game.step(0.5)
		left -= 0.5


# --- pure rules ---------------------------------------------------------------

func test_wall_level_decides_the_engines_needed() -> void:
	assert_true(SiegeWarfare.is_ready(0, {}, false), "no wall needs nothing")
	assert_false(SiegeWarfare.is_ready(1, {}, false))
	assert_true(SiegeWarfare.is_ready(1, {"ladders": 1}, false), "ladders take an L1 wall")
	assert_false(SiegeWarfare.is_ready(3, {"ladders": 1}, false), "not an L3 wall")
	assert_true(SiegeWarfare.is_ready(3, {"ram": 1, "tower": 1}, false))
	assert_false(SiegeWarfare.is_ready(5, {"ram": 1, "tower": 1}, false), "L5 needs all three")
	assert_true(SiegeWarfare.is_ready(5, {}, true), "a breach opens any wall")
	assert_eq(SiegeWarfare.missing(1, {}, false), ["ladders"] as Array[String], "cheapest set first")
	var have: Dictionary = SiegeWarfare.engines_with_units({}, {"siege_engine": 1, "catapult": 2})
	assert_eq(int(have["ram"]), 1, "a Siege Engine unit is a ram")
	assert_eq(int(have["catapult"]), 1)


func test_wall_sections_breach_and_repair() -> void:
	var t: Town = Game.town("baron")
	t.set_level("wall", 2)
	var mx: float = SiegeWarfare.section_max(t)
	assert_gt(mx, 0.0)
	assert_eq(SiegeWarfare.section_hp(t).size(), SiegeWarfare.section_count())
	assert_false(SiegeWarfare.bombard(t, mx * 0.5))
	assert_false(SiegeWarfare.breached(t))
	assert_true(SiegeWarfare.bombard(t, mx * 0.6), "the same section breaks")
	assert_eq(SiegeWarfare.broken_sections(t), 1)
	SiegeWarfare.repair(t, mx)
	assert_false(SiegeWarfare.breached(t))


func test_food_drain_outpaces_income_and_morale_falls_only_when_starving() -> void:
	var d: float = SiegeWarfare.food_drain(300.0, 10, 2.0, false)
	assert_gt(d, 2.0, "drain covers the cut-off fields and more")
	assert_gt(SiegeWarfare.food_drain(300.0, 10, 2.0, true), d, "archers on walls eat more")
	assert_eq(SiegeWarfare.step_morale(1.0, false, 10.0), 1.0, "fed: morale holds")
	assert_lt(SiegeWarfare.step_morale(1.0, true, 10.0), 1.0, "starving: morale drops")
	assert_lt(SiegeWarfare.morale_damage(0.0), SiegeWarfare.morale_damage(1.0))


func test_ai_plan_follows_personality_and_strength() -> void:
	assert_eq(SiegeWarfare.choose_plan("warlord", 3.0, true, 0.9), "assault", "overwhelming and ready")
	assert_eq(SiegeWarfare.choose_plan("warlord", 0.8, true, 0.0), "invest", "too weak to storm")
	assert_eq(SiegeWarfare.choose_plan("merchant", 1.8, false, 0.5), "invest", "patient merchant")
	assert_eq(SiegeWarfare.choose_plan("warlord", 1.8, false, 0.5), "assault", "impatient warlord")


# --- camps in the match ---------------------------------------------------------

func test_invest_sets_up_a_camp_instead_of_a_battle() -> void:
	var a: Army = _invest("baron", {"trained_footman": 30}, 2, {"footman": 8})
	assert_null(Game.siege_at("baron"), "no assault yet")
	assert_true(Game.invested("baron"))
	var c: Dictionary = Game.siege_camp("baron")
	assert_eq(String(c["owner"]), "player")
	assert_true((c["armies"] as Array).has(a.id))
	assert_eq(a.state, Army.State.DEPLOYED)
	assert_eq(Game.camp_of_army(a.id)["site"], "baron")
	var info: Dictionary = Game.siege_info("baron")
	assert_false(bool(info["ready"]), "an L2 wall needs engines")
	assert_eq(int(Game.sieges.counts.get("camps", 0)), 1)


func test_default_player_arrival_still_assaults() -> void:
	var dest: Town = Game.site("baron")
	dest.set_level("wall", 1)
	dest.units = {"footman": 4}
	var a: Army = _army("player", {"trained_footman": 20})
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, "baron"))
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	assert_not_null(Game.siege_at("baron"))
	assert_false(Game.invested("baron"))


func test_caravans_and_grain_aid_are_cut_off() -> void:
	_invest("baron", {"trained_footman": 30}, 1, {"footman": 8})
	assert_ne(Game.trade_roads.ship_block_reason("player", "baron"), "", "no caravans into the town")
	assert_ne(Game.trade_roads.ship_block_reason("baron", "player"), "", "nor out")
	Game.diplomacy.make_alliance("merchant", "baron")
	assert_false(Game._send_aid("merchant", "baron", "baron", "grain"), "grain aid is cut off")
	assert_false(Game._send_aid("merchant", "baron", "baron", "gold"), "gold aid too")


func test_engines_cost_wood_take_time_and_make_the_camp_ready() -> void:
	_invest("baron", {"trained_footman": 30}, 2, {"footman": 8})
	var home: Town = Game.town("player")
	var wood: float = float(home.stock["wood"])
	assert_true(Game.build_engine("baron", "ram"))
	assert_lt(float(home.stock["wood"]), wood, "paid in wood")
	assert_ne(Game.engine_block_reason("baron", "ram"), "", "one at a time per engine")
	assert_false(Game.camp_ready("baron"))
	_run(SiegeWarfare.engine_time("ram") + 1.0)
	assert_eq(int(Game.siege_camp("baron")["engines"].get("ram", 0)), 1)
	assert_true(Game.camp_ready("baron"), "a ram takes an L2 wall")


func test_starvation_drains_food_lowers_morale_and_the_town_surrenders() -> void:
	var t: Town = Game.town("baron")
	t.stock["grain"] = 40.0
	_invest("baron", {"trained_footman": 30}, 1, {"footman": 6})
	_run(60.0)
	var c: Dictionary = Game.siege_camp("baron")
	assert_false(c.is_empty())
	assert_true(bool(c["starving"]), "the granary is empty")
	assert_lt(float(c["morale"]), 1.0, "morale falls")
	_run(150.0)
	assert_false(Game.invested("baron"), "the camp is over")
	assert_eq(t.owner, "player", "starved into surrender")
	assert_eq(int(Game.sieges.counts.get("starvations", 0)), 1)
	assert_eq(Game.sieges.lengths.size(), 1)
	assert_gt(Game.sieges.lengths[0], 100.0)


func test_catapults_breach_a_section_and_the_breach_stays_until_repaired() -> void:
	var t: Town = Game.town("baron")
	t.stock["grain"] = 5000.0
	_invest("baron", {"trained_footman": 20, "catapult": 4}, 1, {"footman": 6})
	_run(30.0)
	assert_true(SiegeWarfare.breached(t), "four catapults bring an L1 section down")
	assert_eq(t.breach, "wall")
	assert_true(Game.camp_ready("baron"), "a breach opens the wall")
	Game.lift_siege("baron")
	_run(5.0)
	assert_true(SiegeWarfare.breached(t), "the breach outlives the siege")
	assert_true(Game.repair_breach("baron", "baron"))
	var stone: float = float(t.stock["stone"])
	_run(60.0)
	assert_false(SiegeWarfare.breached(t), "masons close it")
	assert_lt(float(t.stock["stone"]), stone, "for stone")
	assert_eq(t.breach, "")


func test_assault_from_camp_applies_engines_breach_and_morale() -> void:
	var t: Town = Game.town("baron")
	t.stock["grain"] = 5000.0
	_invest("baron", {"trained_footman": 30}, 2, {"footman": 6, "bowman": 6})
	var c: Dictionary = Game.siege_camp("baron")
	c["engines"] = {"ram": 1, "tower": 1, "ladders": 1}
	c["morale"] = 0.2
	assert_true(Game.siege_assault("baron"))
	assert_false(Game.invested("baron"), "the camp storms")
	var e: Engagement = Game.siege_at("baron")
	assert_not_null(e)
	assert_true(e.sim.ram_engine)
	assert_lt(e.sim.gate_hp, e.sim.gate_max_hp, "the ram already hit the gate")
	var inside: int = 0
	for s: BattleSim.Soldier in e.sim.soldiers:
		if s.team == BattleSim.ATTACKER and s.pos.y > 0.0:
			inside += 1
	assert_gt(inside, 0, "ladder climbers are over the wall")
	assert_eq(int(Game.sieges.counts.get("camp_assaults", 0)), 1)


func test_breach_opens_the_wall_in_the_assault() -> void:
	var t: Town = Game.town("baron")
	t.stock["grain"] = 5000.0
	_invest("baron", {"trained_footman": 30}, 3, {"footman": 6})
	SiegeWarfare.break_section(t)
	assert_true(Game.siege_assault("baron"))
	var e: Engagement = Game.siege_at("baron")
	assert_true(e.sim.gate_open(), "the gap is open from the start")


func test_sally_fights_the_camp_and_a_win_burns_the_engines() -> void:
	var t: Town = Game.town("baron")
	t.stock["grain"] = 5000.0
	_invest("baron", {"footman": 6}, 1, {"trained_footman": 40})
	var c: Dictionary = Game.siege_camp("baron")
	c["engines"] = {"ladders": 1}
	assert_eq(Game.sally_block_reason("baron", "baron"), "")
	assert_true(Game.siege_sally("baron", "baron"))
	assert_eq(int(Game.sieges.counts.get("sallies", 0)), 1)
	assert_eq(Game.sally_block_reason("baron", "baron"), "The garrison is still recovering")
	_run(90.0)
	assert_eq(int(Game.sieges.counts.get("sally_wins", 0)), 1, "40 against 6")
	assert_false(Game.invested("baron"), "the camp is broken")


func test_relief_army_attacks_the_camp() -> void:
	var t: Town = Game.town("baron")
	t.stock["grain"] = 5000.0
	_invest("baron", {"footman": 6}, 1, {"footman": 2})
	Game.diplomacy.make_alliance("merchant", "baron")
	var r: Army = _army("merchant", {"trained_footman": 30})
	r.station("baron", Army.State.DEPLOYED)
	r.order = Army.Order.DEFEND_WALLS
	r.order_target = "baron"
	_run(2.0)
	assert_eq(int(Game.sieges.counts.get("reliefs", 0)), 1, "relief arrives")
	assert_true(r.engagement_id >= 0)
	_run(90.0)
	assert_eq(int(Game.sieges.counts.get("relief_wins", 0)), 1)
	assert_false(Game.invested("baron"), "siege broken")


func test_oil_and_wall_archers_for_the_defender() -> void:
	var t: Town = Game.town("baron")
	t.stock["grain"] = 5000.0
	_invest("baron", {"trained_footman": 40}, 2, {"bowman": 20})
	assert_true(Game.prepare_oil("baron", "baron"))
	assert_ne(Game.oil_block_reason("baron", "baron"), "", "once")
	assert_true(Game.set_wall_archers("baron", true, "baron"))
	var before: int = Game.army(int(Game.siege_camp("baron")["armies"][0])).size()
	_run(60.0)
	var a: Army = Game.army(int(Game.siege_camp("baron")["armies"][0]))
	assert_lt(a.size(), before, "archers pick off camp soldiers")
	Game.siege_camp("baron")["engines"] = {"ram": 1}
	assert_true(Game.siege_assault("baron"))
	assert_eq(int(Game.sieges.counts.get("oil_used", 0)), 1)


func test_ai_attacker_builds_engines_and_storms() -> void:
	Game.ai_enabled = true
	Game.ai.clear()
	var t: Town = Game.town("player")
	t.stock["grain"] = 5000.0
	t.set_level("wall", 1)
	t.units = {"footman": 2}
	var a: Army = _army("warlord", {"trained_footman": 40})
	a.siege_plan = "invest"
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, "player"))
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	assert_true(Game.invested("player"))
	_run(SiegeWarfare.engine_time("ladders") + 3.0)
	assert_false(Game.invested("player"), "ladders built, the warlord storms")
	assert_not_null(Game.siege_at("player"))


func test_save_load_keeps_the_camp_and_wall_damage() -> void:
	var t: Town = Game.town("baron")
	t.stock["grain"] = 5000.0
	_invest("baron", {"trained_footman": 30}, 2, {"footman": 6})
	Game.build_engine("baron", "ram")
	SiegeWarfare.bombard(t, 100.0)
	var snap: Dictionary = SaveGame.snapshot(Game)
	Game.new_game(5)
	assert_false(Game.invested("baron"))
	assert_eq(SaveGame.restore(Game, snap), "")
	assert_true(Game.invested("baron"))
	assert_eq((Game.siege_camp("baron")["queue"] as Array).size(), 1)
	assert_almost_eq(float(SiegeWarfare.damage_of(Game.town("baron"))[0]), 100.0, 0.01)


func test_old_save_gets_fresh_sieges() -> void:
	var snap: Dictionary = SaveGame.snapshot(Game)
	(snap["root"] as Dictionary).erase("sieges")
	Game.sieges.camps["x"] = {}
	assert_eq(SaveGame.restore(Game, snap, 7), "")
	assert_true(Game.sieges.camps.is_empty())
	assert_eq(SaveGame.VERSION, 10)


func test_siege_panel_shows_camp_and_plan() -> void:
	_invest("baron", {"trained_footman": 30}, 2, {"footman": 6})
	var p := SiegePanel.new()
	add_child_autofree(p)
	p.refresh()
	assert_true(p.visible)
	assert_eq(p.site_id, "baron")
	assert_true(p.title.text.begins_with("Siege of"))
	assert_true(p._btn.has("assault") and p._btn.has("build_ram"))
	assert_string_contains(SiegePanel.engines_text(p.last_info), "Needs")


func test_camp_layer_draws_the_camp() -> void:
	_invest("baron", {"trained_footman": 30}, 2, {"footman": 6})
	var layer := SiegeCampLayer.new()
	add_child_autofree(layer)
	layer.sync()
	assert_eq(layer.camp_count(), 1)


func test_own_army_coming_home_fights_through_the_camp() -> void:
	var t: Town = Game.town("baron")
	t.stock["grain"] = 5000.0
	_invest("baron", {"footman": 6}, 1, {"footman": 2})
	var r: Army = _army("baron", {"trained_footman": 30})
	assert_true(Game.issue_order(r.id, Army.Order.ATTACK, "merchant"))
	r.travelled = 1.0
	r.turn_home()
	r.travelled = r.path_length - 0.01
	Game.step(0.1)
	assert_eq(int(Game.sieges.counts.get("reliefs", 0)), 1, "the field army relieves its town")
	assert_true(r.engagement_id >= 0)

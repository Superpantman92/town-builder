extends GutTest
## Redesign Phase B1 (docs/REDESIGN_ARMIES_UI.md 1.3-1.5, 1.9): real-time
## battles on the world map, outskirts raids, morale and the incoming-attack
## banner's one-click answers.


func before_each() -> void:
	Game.new_game(21)
	Game.paused = true
	Game.ai_enabled = false
	# Multi-army rules: Military Intelligence unlocks more than one army (#144).
	Game.player_town().research[Game.MILITARY_INTEL] = 1
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		t.units = {}
		# A small economy outside the walls so raids have buildings to hit.
		for b: String in ["woodcutter", "quarry", "iron_mine", "farm"]:
			t.set_level(b, 1)


func after_each() -> void:
	Game.paused = false


func _army(town_id: String, units: Dictionary) -> Army:
	var t: Town = Game.town(town_id)
	Town.add_units(t.units, units)
	return Game.create_army(town_id, units)


func _step_until(cond: Callable, max_seconds: float, dt: float = 0.1) -> float:
	var t: float = 0.0
	while not bool(cond.call()) and t < max_seconds:
		Game.step(dt)
		t += dt
	return t


## Player raid on Redmoor meets a Redmoor raid on Ashford on the road.
func _road_fight(seed_value: int, mine: Dictionary, theirs: Dictionary) -> Dictionary:
	Game.new_game(seed_value)
	Game.paused = true
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		t.units = {}
		# A small economy outside the walls so raids have buildings to hit.
		for b: String in ["woodcutter", "quarry", "iron_mine", "farm"]:
			t.set_level(b, 1)
	var a: Army = _army("player", mine)
	var b: Army = _army("baron", theirs)
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	Game.issue_order(b.id, Army.Order.RAID, "player")
	_step_until(func() -> bool: return not Game.engagements.is_empty(), 300.0)
	var e: Engagement = Game.engagements[0] if not Game.engagements.is_empty() else null
	var met_at: float = a.position(Game.roads).distance_to(b.position(Game.roads))
	_step_until(func() -> bool: return Game.engagements.is_empty(), 300.0)
	return {"a": a, "b": b, "e": e, "met_at": met_at,
		"a_units": a.units.duplicate(), "b_units": b.units.duplicate(),
		"a_alive": Game.armies.has(a), "b_alive": Game.armies.has(b),
		"time": e.sim.time if e != null else -1.0}


func test_armies_meeting_on_a_road_fight_in_place_in_real_time() -> void:
	var a: Army = _army("player", {"trained_footman": 30})
	var b: Army = _army("baron", {"footman": 12})
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	Game.issue_order(b.id, Army.Order.RAID, "player")
	_step_until(func() -> bool: return not Game.engagements.is_empty(), 300.0)
	assert_eq(Game.engagements.size(), 1, "they met on the road")
	var e: Engagement = Game.engagements[0]
	assert_eq(a.engagement_id, e.id)
	assert_eq(b.engagement_id, e.id)
	assert_lte(a.position(Game.roads).distance_to(b.position(Game.roads)), float(Defs.mil("road_meet_distance")) + 1.0)
	assert_true(e.deploying(), "2 s deploy first")
	var pa: Vector3 = a.position(Game.roads)
	Game.step(3.0)
	assert_false(e.deploying())
	assert_eq(a.position(Game.roads), pa, "both stop and fight in place")
	assert_gt(e.sim.time, 0.0, "the battle runs in real time, not instantly")
	assert_false(e.sim.finished)
	assert_true(Game.has_latest_battle)
	assert_eq(Game.latest_battle_pos, e.center)
	_step_until(func() -> bool: return Game.engagements.is_empty(), 300.0)
	assert_eq(a.order, Army.Order.RAID, "the winner keeps its order")
	assert_gt(a.reform_left, 0.0, "and re-forms before marching on")
	assert_false(Game.armies.has(b) and b.order != Army.Order.RETREAT, "the loser is gone or retreating")
	assert_eq(int(Game.town("player").away.get("trained_footman", 0)), a.size(), "losses leave the books")


func test_engagement_line_puts_ranged_behind_melee() -> void:
	var a: Army = _army("player", {"footman": 4, "bowman": 4})
	var b: Army = _army("warlord", {"footman": 4})
	var e := Engagement.create(1, a, Vector3(0, 0, -12), null, b, Vector3(0, 0, 12), null, 3)
	var melee_y: float = 0.0
	var ranged_y: float = 0.0
	for s: BattleSim.Soldier in e.soldiers_of(a):
		if s.ranged:
			ranged_y = s.pos.y
		else:
			melee_y = s.pos.y
	assert_almost_eq(melee_y - ranged_y, float(Defs.mil("ranged_line_offset")), 0.01, "ranged 8 m behind the melee front")


func test_road_combat_is_deterministic_for_a_seed() -> void:
	var r1: Dictionary = _road_fight(77, {"footman": 14, "bowman": 6}, {"footman": 12, "spearman": 6})
	var r2: Dictionary = _road_fight(77, {"footman": 14, "bowman": 6}, {"footman": 12, "spearman": 6})
	assert_not_null(r1["e"])
	assert_eq(r1["a_units"], r2["a_units"])
	assert_eq(r1["b_units"], r2["b_units"])
	assert_eq(r1["time"], r2["time"])
	assert_eq(r1["a_alive"], r2["a_alive"])


func test_halted_army_is_a_roadblock() -> void:
	var raider: Army = _army("warlord", {"footman": 6})
	Game.issue_order(raider.id, Army.Order.RAID, "player")
	var node: String = raider.nodes_ahead()[raider.nodes_ahead().size() - 1]
	var guard: Army = _army("player", {"trained_footman": 25})
	assert_true(Game.issue_order(guard.id, Army.Order.HALT, node))
	_step_until(func() -> bool: return not Game.engagements.is_empty() or raider.state == Army.State.RAIDING, 400.0)
	assert_eq(Game.engagements.size(), 1, "the raider can't pass the halted army")
	_step_until(func() -> bool: return Game.engagements.is_empty(), 300.0)
	assert_eq(guard.state, Army.State.HALTED, "the roadblock holds")
	assert_false(Game.armies.has(raider) and raider.order == Army.Order.RAID)


func test_undefended_raid_loots_burns_and_carries_home() -> void:
	var t: Town = Game.town("baron")
	t.stock = {"wood": 60.0, "stone": 60.0, "iron": 60.0, "grain": 60.0, "gold": 300.0}
	var a: Army = _army("player", {"footman": 20})
	Game.set_burn_fields(a.id, true)
	var wood_before: float = float(Game.player_town().stock["wood"])
	var gold_before: float = float(Game.player_town().stock["gold"])
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	_step_until(func() -> bool: return a.state == Army.State.RAIDING, 400.0)
	assert_eq(a.state, Army.State.RAIDING, "raiders leave the road at the outskirts")
	assert_true(Outskirts.in_ring(Game.roads.position_of("baron"), a.position(Game.roads)))
	Game.step(float(Defs.econ("raid_burn_time_s")) * 0.5)
	_step_until(func() -> bool: return Game.raid_progress(a) > 0.0, 60.0)
	assert_gt(Game.raid_progress(a), 0.0, "progress ring fills on a field")
	_step_until(func() -> bool: return bool(a.raid.get("leaving", false)), 300.0)
	assert_true(bool(a.raid.get("leaving", false)), "raid looted all its fields")
	assert_eq(int(a.raid.get("i", 0)), Outskirts.raidable_plots(t).size(), "loot visits every unburned field")
	var burned: int = 0
	for f: Dictionary in t.plots:
		if bool(f["burned"]):
			burned += 1
	assert_eq(burned, Outskirts.raidable_plots(t).size(), "every outside building raided and burned")
	assert_eq(float(Economy.production(t)["wood"]) + float(Economy.production(t)["stone"]) + float(Economy.production(t)["iron"]) + float(Economy.production(t)["grain"]),
		[12.5, 12.5, 8.75, 13.75].reduce(func(a: float, b: float) -> float: return a + b) - _burned_output(t), "burned buildings stop producing")
	_step_until(func() -> bool: return a.state != Army.State.RAIDING, 200.0)
	assert_false(a.loot.is_empty(), "carrying loot")
	assert_lt(float(t.stock["wood"]) + float(t.stock["grain"]), 120.0)
	assert_eq(a.order, Army.Order.RETURN, "raiders return on their own")
	_step_until(func() -> bool: return a.order == Army.Order.NONE, 400.0)
	assert_gt(float(Game.player_town().stock["gold"]), gold_before - float(Game.send_cost_gold(a.units, Army.Mode.RAID)),
		"stolen silver and loot banked at home, net of the send cost")
	assert_true(float(Game.player_town().stock["wood"]) >= wood_before)


func _burned_output(t: Town) -> float:
	var n: float = 0.0
	for i: int in t.plots.size():
		if bool(t.plots[i]["burned"]):
			for r: String in Economy.base_output(t.plots[i]["building"], 1):
				n += float(Economy.base_output(t.plots[i]["building"], 1)[r]) * 1.25
	return n


func test_every_raided_tile_burns_even_with_the_deprecated_toggle_off() -> void:
	var t: Town = Game.town("baron")
	var a: Army = _army("player", {"footman": 20})
	assert_false(a.burn_fields, "no toggle is needed")
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	_step_until(func() -> bool: return a.order == Army.Order.RETURN, 600.0)
	var burned: int = 0
	for f: Dictionary in t.plots:
		if bool(f["burned"]):
			burned += 1
	assert_eq(burned, mini(int(Defs.mil("raid_max_fields")), Outskirts.raidable_plots(t).size()),
		"every successfully raided tile is burned")


func test_raid_takes_field_share_and_respects_hideout() -> void:
	var t: Town = Game.town("baron")
	t.stock = {"wood": 100.0, "stone": 0.0, "iron": 0.0, "grain": 0.0, "gold": 0.0}
	var wood_field: int = t.plots_of("woodcutter")[0]
	assert_eq(Outskirts.field_resource(t, wood_field), "wood")
	var n: int = 1
	var share: Dictionary = Outskirts.field_share(t, wood_field)
	assert_almost_eq(float(share["wood"]), floorf(100.0 / n), 1.0)
	t.set_level("storehouse", 2)
	share = Outskirts.field_share(t, wood_field)
	assert_almost_eq(float(share["wood"]), floorf(100.0 * (1.0 - float(Defs.econ("hideout_share"))) / n), 1.0)
	var got: Dictionary = Outskirts.loot_field(t, wood_field, 10.0)
	assert_eq(float(got["wood"]), 10.0, "within carry")
	assert_eq(Outskirts.richest_fields(t, 1), [wood_field] as Array[int])


func test_defended_outskirts_stop_looting() -> void:
	var t: Town = Game.town("baron")
	t.stock = {"wood": 60.0, "stone": 60.0, "iron": 60.0, "grain": 60.0, "gold": 300.0}
	var before: Dictionary = t.stock.duplicate()
	var d: Army = _army("baron", {"trained_footman": 40})
	assert_true(Game.issue_order(d.id, Army.Order.DEFEND_OUTSKIRTS, "baron"))
	assert_eq(d.state, Army.State.DEPLOYED)
	assert_true(Game.outskirts_defended("baron", "player"))
	var a: Army = _army("player", {"footman": 10})
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	_step_until(func() -> bool: return not Game.engagements.is_empty(), 400.0)
	assert_eq(Game.engagements.size(), 1, "defenders engage raiders in the ring")
	assert_eq(Game.engagements[0].site_id, "baron")
	_step_until(func() -> bool: return Game.engagements.is_empty(), 300.0)
	Game.step(20.0)
	assert_gte(float(t.stock["wood"]), float(before["wood"]), "no looting while defenders live")
	assert_false(Game.armies.has(a) and a.order == Army.Order.RAID)


func test_raid_outskirts_combat_is_deterministic() -> void:
	var out: Array = []
	for k: int in 2:
		Game.new_game(5)
		for id: String in Game.town_order:
			(Game.towns[id] as Town).units = {}
		var d: Army = _army("baron", {"footman": 10, "bowman": 6})
		Game.issue_order(d.id, Army.Order.DEFEND_OUTSKIRTS, "baron")
		var a: Army = _army("player", {"footman": 14, "spearman": 4})
		Game.issue_order(a.id, Army.Order.RAID, "baron")
		_step_until(func() -> bool: return not Game.engagements.is_empty(), 400.0)
		_step_until(func() -> bool: return Game.engagements.is_empty(), 300.0)
		out.append([a.units.duplicate(), d.units.duplicate(), Game.armies.has(a), Game.armies.has(d), Game.clock])
	assert_eq(out[0], out[1])


func test_intercepting_a_raider_recovers_its_loot() -> void:
	var raider: Army = _army("warlord", {"footman": 8})
	Game.issue_order(raider.id, Army.Order.RAID, "player")
	raider.loot = {"wood": 120.0, "gold": 300.0}
	Game.player_town().units = {"trained_footman": 30}
	var guard: Army = Game.respond_to_warning(raider.id, "road")
	assert_not_null(guard)
	assert_eq(guard.order, Army.Order.HALT)
	_step_until(func() -> bool: return not Game.engagements.is_empty(), 400.0)
	assert_eq(Game.engagements.size(), 1)
	_step_until(func() -> bool: return Game.engagements.is_empty(), 300.0)
	assert_true(Game.armies.has(guard))
	assert_almost_eq(float(guard.loot.get("wood", 0.0)), 120.0, 0.01, "victor recovers the loot")
	assert_true(raider.loot.is_empty() or not Game.armies.has(raider))


func test_morale_retreat_at_quarter_strength() -> void:
	var weak: Army = _army("player", {"footman": 24})
	var strong: Army = _army("baron", {"footman": 36})
	Game.issue_order(weak.id, Army.Order.RAID, "baron")
	Game.issue_order(strong.id, Army.Order.RAID, "player")
	_step_until(func() -> bool: return weak.order == Army.Order.RETREAT or not Game.armies.has(weak), 400.0)
	assert_true(Game.armies.has(weak), "survivors escape")
	assert_eq(weak.order, Army.Order.RETREAT)
	assert_eq(weak.engagement_id, -1)
	assert_lte(weak.strength(), 0.3)
	assert_almost_eq(weak.speed_mult, float(Defs.mil("retreat_speed_mult")), 0.001, "+20% speed")


func test_fight_to_the_last_disables_retreat() -> void:
	var weak: Army = _army("player", {"footman": 24})
	Game.set_fight_to_last(weak.id, true)
	var strong: Army = _army("baron", {"footman": 36})
	Game.issue_order(weak.id, Army.Order.RAID, "baron")
	Game.issue_order(strong.id, Army.Order.RAID, "player")
	_step_until(func() -> bool: return weak.order == Army.Order.RETREAT or not Game.armies.has(weak), 400.0)
	assert_false(Game.armies.has(weak), "fought to the last man")


func test_retreating_units_take_free_hits() -> void:
	var a: Army = _army("player", {"footman": 6})
	var b: Army = _army("warlord", {"trained_footman": 6})
	var e := Engagement.create(1, a, Vector3(0, 0, -3), null, b, Vector3(0, 0, 3), null, 9)
	e.deploy_left = 0.0
	# Locked in melee when the line breaks.
	var mine: Array[BattleSim.Soldier] = e.soldiers_of(a)
	var foes: Array[BattleSim.Soldier] = e.soldiers_of(b)
	for i: int in foes.size():
		foes[i].pos = mine[i].pos + Vector2(0, 1.0)
	e.start_retreat(a)
	for s: BattleSim.Soldier in e.soldiers_of(a):
		assert_true(s.retreating)
	e.step(float(Defs.mil("retreat_free_hit_time")) - 0.1)
	var hurt: bool = false
	for s: BattleSim.Soldier in e.soldiers_of(a):
		if s.hp < s.max_hp:
			hurt = true
	assert_true(hurt, "enemies hit the fleeing soldiers")
	var hits_back: bool = false
	for s: BattleSim.Soldier in e.soldiers_of(b):
		if s.hp < s.max_hp:
			hits_back = true
	assert_false(hits_back, "fleeing soldiers don't strike back")


func test_army_entering_the_ring_joins_its_allys_side() -> void:
	var a: Army = _army("player", {"footman": 10})
	var b: Army = _army("baron", {"footman": 10})
	var c: Army = _army("player", {"footman": 5})
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	Game.issue_order(b.id, Army.Order.RAID, "player")
	_step_until(func() -> bool: return not Game.engagements.is_empty(), 300.0)
	var e: Engagement = Game.engagements[0]
	assert_eq(Game.join_side(e, c), e.side_of(a), "joins its own side")
	Game.issue_order(c.id, Army.Order.HALT, "wp_sw")
	c.off_road = true
	c.world_pos = e.center + Vector3(5, 0, 5)
	Game.step(0.2)
	assert_eq(c.engagement_id, e.id)
	assert_eq(e.side_of(c), e.side_of(a))


func test_banner_buttons_issue_the_right_orders() -> void:
	var raider: Army = _army("warlord", {"footman": 8})
	Game.issue_order(raider.id, Army.Order.RAID, "player")
	Game.player_town().units = {"footman": 9}
	var o: Army = Game.respond_to_warning(raider.id, "outskirts")
	assert_not_null(o)
	assert_eq(o.order, Army.Order.DEFEND_OUTSKIRTS)
	assert_eq(o.order_target, "player")
	assert_eq(o.state, Army.State.DEPLOYED, "the garrison deploys at once")
	var w: Army = Game.respond_to_warning(raider.id, "walls")
	assert_eq(w, o, "the nearest home army answers when the garrison is empty")
	assert_eq(w.order, Army.Order.DEFEND_WALLS)
	var r: Army = Game.respond_to_warning(raider.id, "road")
	assert_eq(r.order, Army.Order.HALT)
	assert_true(raider.nodes_ahead().has(r.order_target) or r.order_target == "player", "an intercept node on the raider's road")


func test_wall_archers_shoot_raiders_in_the_inner_outskirts() -> void:
	var t: Town = Game.town("baron")
	t.set_level("wall", 2)
	t.units = {"bowman": 20}
	assert_gt(Outskirts.wall_archer_dps(t, "footman"), 0.0)
	var a: Army = _army("player", {"footman": 10})
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	_step_until(func() -> bool: return a.order == Army.Order.RETURN or not Game.armies.has(a), 600.0)
	assert_true(not Game.armies.has(a) or a.size() < 10, "archers on the walls cost the raiders men")
	var p: Vector3 = Game.roads.position_of("baron")
	assert_true(Outskirts.in_archer_reach(p, Outskirts.field_position(p, t, t.outside_plots()[0])), "all outer fields lie in the archers' reach")
	assert_false(Outskirts.in_archer_reach(p, p + Vector3(60, 0, 0)), "beyond the ring is out of reach")


func test_wall_archer_dps_uses_the_raiders_armour_research() -> void:
	var t: Town = Game.town("baron")
	t.set_level("wall", 2)
	t.units = {"bowman": 20}
	var home: Town = Game.player_town()
	var base: float = Outskirts.wall_archer_dps(t, "footman", {}, home)
	home.research["armour"] = 3
	var armoured: float = Outskirts.wall_archer_dps(t, "footman", {}, home)
	assert_lt(armoured, base, "Blacksmith armour reduces incoming wall-archer damage")


func test_wall_army_bowmen_shoot_raiders_even_with_an_empty_garrison() -> void:
	var t: Town = Game.player_town()
	t.levels["wall"] = 2
	t.units = {}
	var wall_army: Army = _army("player", {"bowman": 6})
	assert_true(Game.issue_order(wall_army.id, Army.Order.DEFEND_WALLS, "player"))
	assert_gt(Outskirts.wall_archer_dps(t, "footman", wall_army.units), 0.0, "wall-army bows count")
	assert_almost_eq(Outskirts.wall_archer_dps(t, "footman"), 0.0, 0.001, "empty garrison alone deals none")
	var raider: Army = _army("baron", {"footman": 10})
	Game._wall_archers_fire(raider, t, 1.0)
	assert_gt(raider.wounds, 0.0, "raider takes wall-archer wounds from the wall army")
	# Same town, no wall army and no garrison bowmen: no arrows.
	Game._remove_army(wall_army)
	t.units = {}
	var raider2: Army = _army("baron", {"footman": 10})
	Game._wall_archers_fire(raider2, t, 1.0)
	assert_almost_eq(raider2.wounds, 0.0, 0.001, "no wall bowmen, no DPS")
	assert_eq(raider2.size(), 10)


func test_speeds_are_1_2_4() -> void:
	assert_eq(Game.SPEEDS, [1.0, 2.0, 4.0] as Array[float])


func test_main_scene_draws_battles_and_banner_buttons_order() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(1)
	Game.ai_enabled = false
	Game.paused = true
	var layer: Node3D = main.find_child("EngagementLayer", true, false)
	assert_not_null(layer)
	var a: Army = _army("player", {"footman": 10, "bowman": 4})
	var b: Army = _army("baron", {"footman": 10})
	var e: Engagement = Game._start_engagement(a, Vector3(-60, 0, 20), b, Vector3(-60, 0, 0))
	Game.step(4.0)
	await wait_process_frames(2)
	assert_not_null(layer.find_child("Engagement%d" % e.id, true, false), "battle ring, marker and soldiers drawn")
	main.focus_latest_battle()
	var rig: Node3D = main.get_node("CameraRig")
	assert_almost_eq(rig.position.x, e.center.x, 0.01, "Space jumps to the latest battle")
	main.ui.select(ActionCatalog.sel_army(a.id))
	var before: Vector3 = rig.position
	assert_true(main.ui.handle_key(KEY_W), "W is Defend Walls while an army is selected")
	assert_eq(rig.position, before, "W never pans the camera")
	var raider: Army = _army("warlord", {"footman": 6})
	Game.issue_order(raider.id, Army.Order.RAID, "player")
	Game.player_town().units = {"footman": 5}
	var banner: PanelContainer = main.find_child("WarningBanner", true, false)
	banner.refresh()
	assert_true(banner.visible)
	assert_true(banner.respond("outskirts"))
	var sent: Army = null
	for x: Army in Game.armies_of(Game.PLAYER_TOWN):
		if x.order == Army.Order.DEFEND_OUTSKIRTS:
			sent = x
	assert_not_null(sent, "one click sends the garrison to defend the outskirts")
	Game.paused = true

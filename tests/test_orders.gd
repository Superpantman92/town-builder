extends GutTest
## Redesign Phase A: armies, garrison, cap, split / merge, the order state
## machine, recall lock and ETA maths (docs/REDESIGN_ARMIES_UI.md 1.1-1.2).


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	Game.new_game(7)
	Game.paused = true
	Game.ai_enabled = false
	# Multi-army rules: Military Intelligence unlocks more than one army (#144).
	Game.player_town().research[Game.MILITARY_INTEL] = 1
	Game.town("player").units = {"footman": 20, "bowman": 10}



func after_each() -> void:
	MapGen.set_forts_enabled(false)

func after_all() -> void:
	Game.paused = false


func _p() -> Town:
	return Game.town("player")


func test_create_army_forms_up_in_the_square() -> void:
	var a: Army = Game.create_army("player", {"footman": 6})
	assert_not_null(a)
	assert_eq(a.name, "1st Army")
	assert_eq(a.state, Army.State.IDLE)
	assert_eq(a.order, Army.Order.NONE)
	assert_eq(a.location(), "player")
	assert_eq(int(_p().units["footman"]), 14, "taken from the garrison")
	assert_eq(int(_p().away["footman"]), 6)
	var b: Army = Game.create_army("player", {"bowman": 2})
	assert_eq(b.name, "2nd Army")


func test_create_refuses_more_than_the_garrison() -> void:
	assert_null(Game.create_army("player", {"footman": 99}))
	assert_null(Game.create_army("player", {}))


func test_army_cap_by_military_level() -> void:
	var expect := {0: 2, 1: 2, 2: 2, 3: 3, 4: 4, 5: 4, 8: 4}
	for lv: int in expect:
		_p().set_level("military", lv)
		assert_eq(Game.army_cap("player"), int(expect[lv]), "military L%d" % lv)


func test_cap_blocks_a_third_army() -> void:
	_p().set_level("military", 1)
	assert_not_null(Game.create_army("player", {"footman": 1}))
	assert_not_null(Game.create_army("player", {"footman": 1}))
	assert_null(Game.create_army("player", {"footman": 1}))
	assert_string_contains(Game.create_block_reason("player", {"footman": 1}), "cap")
	_p().set_level("military", 3)
	assert_not_null(Game.create_army("player", {"footman": 1}))


func test_names_reuse_the_lowest_free_ordinal() -> void:
	var a: Army = Game.create_army("player", {"footman": 2})
	Game.create_army("player", {"footman": 2})
	Game.disband_army(a.id)
	assert_eq(Game.create_army("player", {"footman": 2}).name, "1st Army")


func test_split_and_merge() -> void:
	var a: Army = Game.create_army("player", {"footman": 6, "bowman": 4})
	var b: Army = Game.split_army(a.id, {"bowman": 4})
	assert_not_null(b)
	assert_eq(a.units, {"footman": 6})
	assert_eq(b.units, {"bowman": 4})
	assert_eq(b.location(), "player")
	assert_null(Game.split_army(a.id, {"footman": 6}), "can't split off every unit")
	assert_true(Game.merge_armies(b.id, a.id))
	assert_eq(a.units, {"footman": 6, "bowman": 4})
	assert_null(Game.army(b.id))


func test_merge_needs_co_location() -> void:
	var a: Army = Game.create_army("player", {"footman": 6})
	var b: Army = Game.create_army("player", {"footman": 6})
	Game.issue_order(b.id, Army.Order.RAID, "baron")
	Game.step(5.0)
	assert_false(Game.merge_armies(b.id, a.id))


func test_split_is_refused_while_raiding() -> void:
	var a: Army = Game.create_army("player", {"footman": 6})
	a.state = Army.State.RAIDING
	assert_null(Game.split_army(a.id, {"footman": 2}))
	assert_eq(ActionCatalog.disabled_reason(ActionCatalog.sel_army(a.id), "split"), "Can't split while raiding")


func test_captured_town_cap_ignores_the_old_owners_armies() -> void:
	var baron: Town = Game.town("baron")
	baron.units = {"footman": 10}
	var old_army: Army = Game.create_army("baron", {"footman": 5})
	assert_eq(old_army.name, "1st Army")
	baron.owner = "player"
	baron.color = Color(0.2, 0.4, 0.85)
	assert_eq(Game.armies_of_town("baron").size(), 0, "the dead owner's army no longer counts")
	var mine: Army = Game.create_army("baron", {"footman": 5})
	assert_eq(mine.name, "1st Army", "names restart for the new owner")
	assert_eq(Game.armies_of_town("baron").size(), 1)


func test_split_at_cap_is_refused() -> void:
	var a: Army = Game.create_army("player", {"footman": 6})
	Game.create_army("player", {"footman": 6})
	assert_null(Game.split_army(a.id, {"footman": 2}))


func test_disband_returns_units_to_the_garrison() -> void:
	var a: Army = Game.create_army("player", {"footman": 6})
	assert_true(Game.disband_army(a.id))
	assert_eq(int(_p().units["footman"]), 20)
	assert_false(_p().away.has("footman"))


func test_eta_maths() -> void:
	var a: Army = Game.create_army("player", {"footman": 6, "bowman": 2})
	var pv: Dictionary = Game.preview_order(a.id, Army.Order.RAID, "baron")
	var path: Array[String] = Game.roads.shortest_path("player", "baron")
	var dist: float = Game.roads.path_length(path)
	var speed: float = Army.march_speed({"footman": 6, "bowman": 2})
	assert_almost_eq(float(pv["length"]), dist, 0.01)
	assert_almost_eq(float(pv["eta"]), dist / speed, 0.01)
	assert_eq(pv["path"], path)
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	assert_almost_eq(a.eta(), dist / speed, 0.01, "ETA after the order matches the preview")
	Game.step(10.0)
	assert_almost_eq(a.eta(), dist / speed - 10.0, 0.01)
	var r: Dictionary = Game.preview_order(a.id, Army.Order.RETREAT)
	assert_almost_eq(float(r["eta"]), speed * 10.0 / (speed * float(Defs.mil("retreat_speed_mult"))), 0.05, "retreat runs faster")


func test_eta_uses_slowest_unit() -> void:
	_p().units["catapult"] = 1
	var a: Army = Game.create_army("player", {"footman": 2, "catapult": 1})
	var pv: Dictionary = Game.preview_order(a.id, Army.Order.ATTACK, "baron")
	assert_almost_eq(float(pv["eta"]), float(pv["length"]) / Army.march_speed({"catapult": 1}), 0.01)


func test_raid_marches_fights_and_returns_with_loot() -> void:
	Game.town("baron").units = {}
	Game.town("baron").set_level("woodcutter", 1)
	var a: Army = Game.create_army("player", {"footman": 10})
	assert_true(Game.issue_order(a.id, Army.Order.RAID, "baron"))
	assert_eq(a.state, Army.State.MARCHING)
	assert_eq(a.mode, Army.Mode.RAID)
	assert_true(Game.warnings.has(a.id), "warning unchanged")
	var stock_before: float = float(_p().stock["wood"])
	_p().stock["wood"] = 0.0
	for i: int in 400:
		Game.step(1.0)
		if a.order == Army.Order.NONE:
			break
	assert_eq(a.order, Army.Order.NONE, "auto RETURN after the raid, then idle at home")
	assert_eq(a.state, Army.State.IDLE)
	assert_eq(a.location(), "player")
	assert_not_null(Game.army(a.id), "formed armies stay formed in the square")
	assert_gt(float(_p().stock["wood"]), 0.0, "loot banked")
	assert_true(a.loot.is_empty())
	gut.p("stock before %d" % int(stock_before))


func test_raid_auto_return_order_transition() -> void:
	Game.town("baron").units = {}
	var a: Army = Game.create_army("player", {"footman": 10})
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	var seen_return: bool = false
	for i: int in 400:
		Game.step(1.0)
		if a.order == Army.Order.RETURN:
			seen_return = true
			assert_eq(a.state, Army.State.MARCHING)
			break
	assert_true(seen_return)


func test_defend_outskirts_deploys_at_target() -> void:
	var a: Army = Game.create_army("player", {"footman": 4})
	assert_true(Game.issue_order(a.id, Army.Order.DEFEND_OUTSKIRTS))
	assert_eq(a.order_target, "player", "defaults to the town it is in")
	assert_eq(a.state, Army.State.DEPLOYED)
	assert_ne(Game.order_block_reason(a.id, Army.Order.DEFEND_OUTSKIRTS, "baron"), "", "can't defend an enemy town")


func test_defend_walls_marches_to_an_owned_fort() -> void:
	Game.forts["fort_west"].owner = "player"
	var a: Army = Game.create_army("player", {"bowman": 4})
	assert_true(Game.issue_order(a.id, Army.Order.DEFEND_WALLS, "fort_west"))
	assert_eq(a.state, Army.State.MARCHING)
	for i: int in 300:
		Game.step(1.0)
	assert_eq(a.state, Army.State.DEPLOYED)
	assert_eq(a.location(), "fort_west")


func test_halt_holds_on_the_road_and_return_comes_back() -> void:
	var a: Army = Game.create_army("player", {"footman": 4})
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	Game.step(20.0)
	assert_true(Game.issue_order(a.id, Army.Order.HALT))
	assert_eq(a.state, Army.State.HALTED)
	assert_false(Game.warnings.has(a.id), "halting drops the warning")
	var here: Vector3 = a.position(Game.roads)
	Game.step(10.0)
	assert_eq(a.position(Game.roads), here, "halted armies stay put")
	assert_true(Game.issue_order(a.id, Army.Order.RETURN))
	assert_eq(a.state, Army.State.MARCHING)
	assert_almost_eq(a.eta(), 20.0, 0.1, "walks back what it travelled")
	Game.step(25.0)
	assert_eq(a.state, Army.State.IDLE)
	assert_eq(a.location(), "player")


func test_recall_refused_past_75_percent() -> void:
	var a: Army = Game.create_army("player", {"footman": 4})
	Game.issue_order(a.id, Army.Order.ATTACK, "baron")
	a.travelled = a.path_length * 0.74
	assert_eq(Game.order_block_reason(a.id, Army.Order.RETURN), "")
	a.travelled = a.path_length * 0.76
	assert_true(a.order_locked())
	assert_ne(Game.order_block_reason(a.id, Army.Order.RETURN), "")
	assert_false(Game.issue_order(a.id, Army.Order.RETURN))
	assert_false(Game.issue_order(a.id, Army.Order.RETREAT))
	assert_false(Game.issue_order(a.id, Army.Order.HALT))
	assert_eq(a.order, Army.Order.ATTACK)


func test_retreat_runs_faster() -> void:
	var a: Army = Game.create_army("player", {"footman": 4})
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	Game.step(20.0)
	Game.issue_order(a.id, Army.Order.RETREAT)
	assert_almost_eq(a.eta(), 20.0 / float(Defs.mil("retreat_speed_mult")), 0.1)


func test_attack_and_raid_refuse_own_and_allied() -> void:
	var a: Army = Game.create_army("player", {"footman": 4})
	assert_ne(Game.order_block_reason(a.id, Army.Order.ATTACK, "player"), "")
	Game.diplomacy.make_alliance("player", "baron")
	assert_ne(Game.order_block_reason(a.id, Army.Order.RAID, "baron"), "")
	assert_eq(Game.order_block_reason(a.id, Army.Order.RAID, "warlord"), "")


func test_two_armies_raid_and_defend_outskirts() -> void:
	# Acceptance (1): two armies from the garrison, one raids, one defends.
	Game.forts["fort_west"].owner = "player"
	var r: Army = Game.create_army("player", {"footman": 10})
	var d: Army = Game.create_army("player", {"bowman": 6})
	assert_true(Game.issue_order(r.id, Army.Order.RAID, "baron"))
	assert_true(Game.issue_order(d.id, Army.Order.DEFEND_OUTSKIRTS, "fort_west"))
	var eta_d: float = d.eta()
	var expect: float = Game.roads.path_length(Game.roads.shortest_path("player", "fort_west")) / Army.march_speed({"bowman": 6})
	assert_almost_eq(eta_d, expect, 0.01)
	Game.step(eta_d + 0.5)
	assert_eq(d.state, Army.State.DEPLOYED)


func test_outskirts_defenders_fight_raiders_first() -> void:
	var d: Army = Game.create_army("player", {"footman": 20, "bowman": 10})
	Game.issue_order(d.id, Army.Order.DEFEND_OUTSKIRTS)
	Game.town("warlord").units = {"footman": 3}
	var raid: Army = Game.create_army("warlord", {"footman": 3})
	Game.issue_order(raid.id, Army.Order.RAID, "player")
	for i: int in 400:
		Game.step(1.0)
		if Game.army(raid.id) == null or raid.mode == Army.Mode.RETURN:
			break
	assert_true(Game.army(raid.id) == null or raid.mode == Army.Mode.RETURN, "raid beaten off")
	assert_not_null(Game.army(d.id), "defenders survive")
	assert_eq(d.state, Army.State.DEPLOYED, "winner keeps holding the outskirts")


func test_wall_defenders_join_the_garrison() -> void:
	var w: Army = Game.create_army("player", {"footman": 20, "bowman": 10})
	Game.issue_order(w.id, Army.Order.DEFEND_WALLS)
	assert_eq(Game.stationed_defenders("player", "warlord", false), [w] as Array[Army])
	Game.town("warlord").units = {"footman": 4}
	var att: Army = Game.create_army("warlord", {"footman": 4})
	Game.issue_order(att.id, Army.Order.ATTACK, "player")
	for i: int in 400:
		Game.step(1.0)
		if Game.army(att.id) == null or att.mode == Army.Mode.RETURN:
			break
	assert_eq(Game.town("player").owner, "player")
	assert_not_null(Game.army(w.id))
	assert_gt(w.size(), 0)


func test_previewed_detour_stays_continuous_when_reordering_on_the_road() -> void:
	var a: Army = Game.create_army("player", {"footman": 8})
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, "baron"))
	a.travelled = 8.0
	var start: Vector3 = a.position(Game.roads)
	var fastest: Dictionary = Game.preview_order(a.id, Army.Order.ATTACK, "baron")
	var detour: Dictionary = Game.preview_order(a.id, Army.Order.ATTACK, "baron", "north_cross")
	assert_false(detour.is_empty())
	assert_ne(detour["path"], fastest["path"])
	assert_true((detour["path"] as Array).has("north_cross"))
	assert_false(Game.issue_order(a.id, Army.Order.ATTACK, "baron", "not_a_waypoint"))
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, "baron", "north_cross"))
	assert_eq(a.path, detour["path"])
	assert_almost_eq(a.position(Game.roads).distance_to(start), 0.0, 0.001)
	assert_almost_eq(Game.army_eta(a), float(detour["eta"]), 0.001)

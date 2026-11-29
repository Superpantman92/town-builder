extends GutTest
## Road meetings (phase 3 milestone 3): hostile armies on the same edge
## fight a ROAD battle where they meet; Game.intercept waits at a node.

var _fights: Array = []


func before_each() -> void:
	Game.new_game(9)
	# These tests were written for a 6-footman garrison (E1 starts with 4).
	for id: String in Game.town_order:
		(Game.towns[id] as Town).units = {"footman": 6}
	Game.paused = true
	_fights.clear()
	Game.road_battle_resolved.connect(_on_fight)


func after_each() -> void:
	Game.road_battle_resolved.disconnect(_on_fight)
	Game.paused = false


func _on_fight(att: Army, def: Army, result: BattleResult) -> void:
	_fights.append([att, def, result, att.position(Game.roads).distance_to(def.position(Game.roads))])


func _step_until_fight(max_seconds: float) -> void:
	var t: float = 0.0
	while _fights.is_empty() and t < max_seconds:
		Game.step(0.1)
		t += 0.1


func test_hostile_armies_meet_and_survivors_continue_or_go_home() -> void:
	Game.player_town().units = {"trained_footman": 30}
	var mine: Army = Game.send_army("player", "baron", {"trained_footman": 30}, Army.Mode.RAID)
	var theirs: Army = Game.send_army("baron", "player", {"footman": 4}, Army.Mode.RAID)
	_step_until_fight(200.0)
	assert_eq(_fights.size(), 1, "they met on the road")
	assert_lte(float(_fights[0][3]), float(Defs.mil("road_meet_distance")) + 0.5)
	var r: BattleResult = _fights[0][2]
	assert_eq(r.context, BattleSim.Context.ROAD)
	var winner: Army = mine if (r.attacker_won == (_fights[0][0] == mine)) else theirs
	assert_eq(winner, mine)
	assert_eq(mine.mode, Army.Mode.RAID, "winner keeps its mission")
	assert_false(Game.armies.has(theirs) and theirs.mode != Army.Mode.RETURN, "loser goes home or is wiped out")
	assert_lt(mine.progress(), 1.0, "met before arriving")
	assert_eq(int(Game.town("baron").away.get("footman", 0)), Town.count_units(theirs.units) if Game.armies.has(theirs) else 0, "losses leave the books")


func test_same_owner_armies_do_not_fight() -> void:
	Game.player_town().units = {"footman": 6}
	Game.send_army("player", "baron", {"footman": 3}, Army.Mode.RAID)
	Game.step(5.0)
	Game.send_army("player", "baron", {"footman": 3}, Army.Mode.RAID)
	_step_until_fight(30.0)
	assert_eq(_fights.size(), 0)


func test_intercept_waits_at_node_and_stops_the_raid() -> void:
	var incoming: Army = Game.send_army("warlord", "player", {"footman": 5}, Army.Mode.RAID)
	var node: String = incoming.path[incoming.path.size() - 2]
	Game.player_town().units = {"trained_footman": 20, "footman": 6}
	var guard: Army = Game.intercept(incoming.id, "player", node, {"trained_footman": 20})
	assert_not_null(guard)
	assert_eq(guard.mode, Army.Mode.INTERCEPT)
	assert_eq(int(Game.player_town().away["trained_footman"]), 20)
	_step_until_fight(incoming.eta() + 5.0)
	assert_eq(_fights.size(), 1, "the raid ran into the interceptor")
	assert_eq(_fights[0][1], guard, "the waiting army defends")
	assert_true(Game.player_town().stock["wood"] > 0.0)
	assert_false(Game.armies.has(incoming) and incoming.mode != Army.Mode.RETURN, "raid stopped")
	assert_eq(guard.mode, Army.Mode.RETURN, "interceptor walks home after winning")
	Game.step(guard.eta() + 0.5)
	assert_false(Game.armies.has(guard))
	assert_gt(int(Game.player_town().units.get("trained_footman", 0)), 10, "survivors back in the garrison")


func test_intercept_goes_home_when_the_target_turns_back() -> void:
	var incoming: Army = Game.send_army("warlord", "player", {"footman": 5}, Army.Mode.RAID)
	var guard: Army = Game.intercept(incoming.id, "player", "player", {"footman": 2})
	assert_not_null(guard)
	Game.recall_army(incoming.id)
	Game.step(0.5)
	assert_eq(guard.mode, Army.Mode.RETURN)


func test_share_edge() -> void:
	var a: Army = Army.create(1, "player", "player", "baron", Army.Mode.RAID, {"footman": 1}, Game.roads)
	var b: Army = Army.create(2, "baron", "baron", "player", Army.Mode.RAID, {"footman": 1}, Game.roads)
	assert_false(Army.share_edge(a, b), "start of opposite ends")
	b.travelled = b.path_length - 1.0
	assert_true(Army.share_edge(a, b), "both on the edge next to the player town")

extends GutTest
## Issue #221 leak hunt: RefCounted cycles (soldiers targeting each other,
## lambdas capturing their owner, ...) are never freed. These tests count live
## objects around a battle and around a whole match; tools/run_tests.sh also
## fails when the "ObjectDB instances were leaked at exit" count goes over
## tools/leak_budget.txt.


func after_each() -> void:
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.ai.erase("player")
	Game.paused = false


func _objects() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_COUNT))


func _battle() -> void:
	var sim := BattleSim.new(BattleSim.Context.ROAD, 0, 5)
	sim.deploy({"footman": 20, "bowman": 10}, null, BattleSim.ATTACKER)
	sim.deploy({"footman": 20, "bowman": 10}, null, BattleSim.DEFENDER)
	var guard: int = 0
	while not sim.finished and guard < 6000:
		sim.step()
		guard += 1
	assert_true(sim.finished, "the battle ends")


func test_a_finished_battle_frees_its_soldiers() -> void:
	_battle()  # warm up caches
	var before: int = _objects()
	_battle()
	assert_eq(_objects(), before, "a freed BattleSim leaves no soldiers / projectiles behind")


func test_a_whole_match_frees_its_objects() -> void:
	Game.new_game(4321, "normal", 3, MapGen.CLASSIC)
	Game.paused = true
	var before: int = _objects()
	Game.ai_enabled = true
	Game.arc_enabled = true
	Game.ai["player"] = AiController.new("player", "player")
	Game.advance_ticks(int(15.0 * 600.0))
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.new_game(4321, "normal", 3, MapGen.CLASSIC)
	Game.paused = true
	assert_lte(_objects(), before, "15 AI minutes then a new match: nothing of the old match lingers")

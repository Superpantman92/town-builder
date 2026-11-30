extends GutTest
## Challenge 1: the utility AI planner (scripts/ai/planner/).
## Covers goal score ranges, deterministic scoring, hysteresis and a
## 10-minute headless smoke run for both the legacy and utility controllers.


func before_each() -> void:
	Game.planner_mode_override = ""
	Game.ai_trace = false
	Game.arc_enabled = false
	Game.paused = true
	Game.new_game(42)


func after_each() -> void:
	Game.planner_mode_override = ""
	Game.ai_trace = false
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.paused = false
	Game.match_over = false


func _controller(id: String) -> AiController:
	var c := AiController.new(id, id)
	return c


func _planner(id: String) -> AiPlanner:
	var c := _controller(id)
	return AiPlanner.new(c.owner, c.personality)


func test_planner_config_lists_every_goal() -> void:
	var cfg: Dictionary = Defs.ai.get("planner", {}) as Dictionary
	assert_false(cfg.is_empty(), "data/ai.json has a planner block")
	assert_true(String(cfg.get("mode", "")) in ["legacy", "utility"], "mode is legacy or utility")
	var weights: Dictionary = cfg.get("weights", {}) as Dictionary
	for id: String in [
			"grow_economy", "trade_surplus", "build_military", "raid", "attack", "defend",
			"seek_alliance", "joint_attack", "answer_aid", "pursue_wonder", "claim_title"]:
		assert_true(weights.has(id), "planner weight for " + id)
		assert_gt(float(weights[id]), 0.0, "planner weight for " + id + " is positive")
	var p := _planner("warlord")
	assert_eq(p.goals.size(), 11, "every goal is registered")
	var ids: Array[String] = []
	for g: AiGoal in p.goals:
		ids.append(g.id)
	for id: String in weights:
		assert_has(ids, id, "registered goal " + id)


func test_every_goal_scores_between_zero_and_one() -> void:
	Game.arc_enabled = true
	var c := _controller("warlord")
	var p := AiPlanner.new(c.owner, c.personality)
	var t: Town = Game.town("warlord")
	var states: Array[Dictionary] = []
	states.append(p.build_state(c, t))
	# A developed town: high score paths for economy / military / trade.
	for b: String in ["town_hall", "military", "wall", "market", "embassy", "siege_workshop"]:
		t.set_level(b, maxi(t.level(b), 1))
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = 500.0
	t.units = {"footman": 30, "bowman": 10, "catapult": 1}
	states.append(p.build_state(c, t))
	# A threatened state (fabricated alarm; goals only read the fields).
	var threat: Dictionary = p.build_state(c, t).duplicate(true)
	threat["own_threatened"] = true
	threat["warnings"] = [1, 2]
	threat["ally_threats"] = [{"ally": "merchant", "town": "merchant", "army": 3}]
	states.append(threat)
	for g: AiGoal in p.goals:
		for st: Dictionary in states:
			var value: float = g.score(st)
			assert_between(value, 0.0, 1.0, "%s score in [0,1] (got %.3f)" % [g.id, value])
	for st: Dictionary in states:
		var all: Dictionary = p.score_state(st)
		for id: String in all:
			assert_between(float(all[id]), 0.0, 1.0, id)


func test_planner_scoring_and_choice_are_deterministic() -> void:
	var c := _controller("merchant")
	var p1 := AiPlanner.new(c.owner, c.personality)
	var p2 := AiPlanner.new(c.owner, c.personality)
	var state: Dictionary = p1.build_state(c, Game.town("merchant"))
	var a: Dictionary = p1.score_state(state)
	var b: Dictionary = p2.score_state(state)
	assert_eq(a, b, "same state -> same goal scores")
	assert_eq(p1.decide(a, 0.0), p2.decide(b, 0.0), "same scores -> same first goal")
	assert_eq(p1.decide(a, 15.0), p2.decide(b, 15.0), "same hold clock -> same goal")
	assert_eq(p1.goal_by_id("raid").id, p2.goal_by_id("raid").id)


func test_hysteresis_holds_a_goal_until_margin_and_hold_pass() -> void:
	var p := _planner("baron")
	p.current_id = ""
	# First decision picks the best goal and starts the hold.
	assert_eq(p.decide({"grow_economy": 0.60, "raid": 0.50}, 0.0), "grow_economy")
	# A challenger inside the 0.06 margin does not flip it.
	assert_eq(p.decide({"grow_economy": 0.55, "raid": 0.59}, 5.0), "grow_economy")
	# A clearly better challenger is still held for the minimum hold time.
	assert_eq(p.decide({"grow_economy": 0.10, "raid": 0.90}, 10.0), "grow_economy")
	# After the hold, the better goal takes over.
	assert_eq(p.decide({"grow_economy": 0.10, "raid": 0.90}, 40.0), "raid")
	# A dead current goal is dropped at once even inside the hold.
	p2_check_dead_goal()


func p2_check_dead_goal() -> void:
	var p := _planner("baron")
	p.current_id = ""
	assert_eq(p.decide({"grow_economy": 0.80, "raid": 0.10}, 0.0), "grow_economy")
	assert_eq(p.decide({"grow_economy": 0.0, "raid": 0.10}, 1.0), "raid")


func test_planner_think_records_a_trace() -> void:
	Game.planner_mode_override = "utility"
	Game.new_game(9)
	Game.ai_enabled = true
	var ai: AiController = Game.ai["warlord"]
	assert_not_null(ai._planner, "utility controller has a planner")
	ai.think()
	var trace: Dictionary = ai.planner_trace()
	assert_false(trace.is_empty(), "think records the trace")
	assert_true(trace.has("goal") and trace.has("score"), "trace has goal and score")
	assert_between(float(trace["score"]), 0.0, 1.0)
	assert_ne(ai.planner_goal(), "", "a goal is active")
	assert_string_contains(ai._planner.trace_line(ai), "goal=")
	assert_string_contains(ai._planner.trace_line(ai), "score=")


func test_legacy_and_utility_run_ten_sim_minutes_headless() -> void:
	for mode: String in ["legacy", "utility"]:
		Game.planner_mode_override = mode
		Game.new_game(7, "normal", 3)
		Game.ai_enabled = true
		Game.paused = true
		Game.arc_enabled = true
		for i: int in 600:
			Game.step(1.0)
		assert_gte(float(Game.clock), 599.0, "%s ran 10 sim minutes" % mode)
		assert_eq(Game.ai.size(), 3, "%s has three rival controllers" % mode)
		for id: String in Game.ai:
			var ai: AiController = Game.ai[id]
			assert_eq(ai.planner_mode, mode, "%s controller mode" % mode)
			if mode == "utility":
				assert_not_null(ai._planner, "utility planner attached")
		Game.ai_enabled = false
		Game.arc_enabled = false


func test_utility_planner_state_survives_save_load() -> void:
	Game.planner_mode_override = "utility"
	Game.new_game(11, "normal", 3)
	Game.ai_enabled = true
	Game.arc_enabled = true
	Game.paused = true
	for i: int in 180:
		Game.step(1.0)
	var ai: AiController = Game.ai["warlord"]
	var goal: String = ai.planner_goal()
	var snap: Dictionary = SaveGame.snapshot(Game)
	for i: int in 180:
		Game.step(1.0)
	var after: int = SaveGame.state_hash(Game)
	assert_eq(SaveGame.restore(Game, snap), "", "utility match restores")
	var restored: AiController = Game.ai["warlord"]
	assert_not_null(restored._planner, "the planner object is back")
	assert_eq(restored.planner_goal(), goal, "the active goal survives the save")
	for i: int in 180:
		Game.step(1.0)
	assert_eq(SaveGame.state_hash(Game), after, "utility sim replays identically after a load")
	Game.ai_enabled = false
	Game.arc_enabled = false

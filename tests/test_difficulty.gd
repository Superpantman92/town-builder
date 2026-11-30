extends GutTest
## Issue #167: difficulty levels from data/difficulty.json.


func after_each() -> void:
	Game.ai_enabled = false
	Game.new_game(1, "normal", 3)


func test_levels_load_in_order() -> void:
	assert_eq(Difficulty.levels(), ["easy", "normal", "hard"] as Array[String])
	for d: String in Difficulty.levels():
		assert_false(Difficulty.blurb(d).is_empty(), d)
	assert_eq(Difficulty.display_name("hard"), "Hard")


func test_normal_is_neutral() -> void:
	for k: String in ["ai_attack_ratio", "ai_min_army", "ai_think_interval", "ai_start_units", "event_harshness"]:
		assert_almost_eq(Difficulty.mult(k, "normal"), 1.0, 0.0001, k)
	assert_almost_eq(Difficulty.player_grace_s("normal"), float(Defs.ai["player_grace_period"]), 0.01)


func test_income_scales_ai_only() -> void:
	Game.new_game(1, "easy")
	assert_almost_eq(Game.town("baron").production_mult, 0.75, 0.001)
	assert_almost_eq(Game.player_town().production_mult, 1.0, 0.001)
	Game.new_game(1, "hard")
	assert_almost_eq(Game.town("baron").production_mult, 1.15, 0.001)


func test_start_units_scale_for_ai() -> void:
	Game.new_game(1, "normal")
	var base: int = Town.count_units(Game.town("baron").units)
	var player_base: int = Town.count_units(Game.player_town().units)
	Game.new_game(1, "easy")
	assert_lt(Town.count_units(Game.town("baron").units), base + 1)
	assert_eq(Town.count_units(Game.player_town().units), player_base)
	Game.new_game(1, "hard")
	assert_gte(Town.count_units(Game.town("baron").units), base)


## Balance round 6 (issue #182): Easy's grace is 10 minutes.
func test_easy_grace_covers_ten_minutes() -> void:
	assert_gte(Difficulty.player_grace_s("easy"), 600.0)
	assert_true(Difficulty.in_grace(599.0, "easy"))
	assert_false(Difficulty.in_grace(601.0, "easy"))
	assert_lt(Difficulty.player_grace_s("hard"), Difficulty.player_grace_s("easy"))


func test_easy_ai_skips_player_during_grace() -> void:
	Game.new_game(1, "easy")
	Game.clock = 540.0
	var ai: AiController = Game.ai["baron"]
	var force: Dictionary = {"footman": 50}
	for c: Dictionary in ai.rank_targets(Game.town("baron"), force):
		assert_ne(Game.site(String(c["id"])).owner, Game.PLAYER_TOWN)
	Game.clock = 640.0
	var found: bool = false
	for c: Dictionary in ai.rank_targets(Game.town("baron"), force):
		if Game.site(String(c["id"])).owner == Game.PLAYER_TOWN:
			found = true
	assert_true(found)


func test_attack_ratio_scales_with_difficulty() -> void:
	Game.new_game(1, "normal")
	var ai: AiController = Game.ai["baron"]
	var need: float = maxf(float(ai.personality.get("attack_ratio", 1.2)), float(Defs.ai["raid_ratio"]))
	var r: float = need * 1.1
	assert_eq(ai.choose_mode(r, false, false, false), Army.Mode.RAID)
	Game.difficulty = "easy"
	assert_eq(ai.choose_mode(r, false, false, false), -1)


func test_player_ai_ignores_difficulty() -> void:
	Game.new_game(1, "easy")
	var p := AiController.new("player", "player")
	assert_almost_eq(p._diff("ai_attack_ratio"), 1.0, 0.0001)


func test_end_screen_and_summary_show_difficulty() -> void:
	Game.new_game(1, "hard", 2)
	var s: Dictionary = MatchSummary.build(Game)
	assert_eq(s["difficulty"], "hard")
	var EndScreen: GDScript = load("res://scripts/ui/end_screen.gd")
	assert_string_contains(EndScreen.stats_text(s), "Difficulty: Hard")


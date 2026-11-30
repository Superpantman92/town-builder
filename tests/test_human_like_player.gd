extends GutTest
## Issue #182: the harness's human-like player bot. A short deterministic
## run: same seed, same result; the action budget holds; warnings are answered
## only after a human delay; the report carries the player metrics.


func _run_once(minutes: float) -> Dictionary:
	var runner := PlaytestRunner.new()
	runner.seed_base = 4321
	runner.player_mode = "human_like"
	runner.difficulty = "normal"
	var report: Dictionary = runner.run(1, minutes)
	runner.shutdown()
	Game.ai_enabled = false
	Game.paused = false
	Game.match_over = false
	return report


func after_all() -> void:
	Game.difficulty = "normal"
	Game.ai.erase("player")


func test_human_like_run_is_deterministic_and_reports_player_metrics() -> void:
	var a: Dictionary = _run_once(8.0)
	var b: Dictionary = _run_once(8.0)
	var ha: Dictionary = (a["runs"] as Array)[0]["human"]
	var hb: Dictionary = (b["runs"] as Array)[0]["human"]
	assert_eq(a["meta"]["player_mode"], "human_like")
	for key: String in ["result", "won", "final_crowns", "crowns_curve", "first_raid_on_s", "times_attacked",
			"units_lost", "grain_desertions", "longest_quiet_s", "boring_stretches", "actions", "apm", "bot"]:
		assert_true(ha.has(key), "human summary has %s" % key)
	assert_eq(ha["actions"], hb["actions"], "same seed, same number of actions")
	assert_eq(ha["actions_by_kind"], hb["actions_by_kind"], "same seed, same actions")
	assert_eq(ha["crowns_curve"], hb["crowns_curve"], "same seed, same crowns curve")
	assert_gt(int(ha["actions"]), 0, "the bot played")
	assert_true(ha["bot"]["goals"].has("producer"), "met the first guided goal")
	assert_true(ha["bot"]["goals"].has("military"), "built a Military in 8 minutes")
	assert_true((a["human"] as Dictionary).has("wins"), "report has the human aggregate")
	assert_string_contains(PlaytestRunner.markdown(a), "## Human-like player")


func test_action_budget_caps_apm() -> void:
	var bot := HumanLikePlayer.new(Game.PLAYER_TOWN, Game.PLAYER_TOWN)
	bot.tokens = 0.0
	var done: int = 0
	# One simulated minute of 0.1 s frames trying to act every frame.
	for i: int in 600:
		bot.tokens = minf(bot._num("action_bank", 6.0), bot.tokens + 0.1 * bot._num("apm", 20.0) / 60.0)
		if bot._act("spam"):
			done += 1
	assert_between(done, 19, 21, "about 20 actions per minute, however hard it tries")


func test_reaction_delay_is_human() -> void:
	var bot := HumanLikePlayer.new(Game.PLAYER_TOWN, Game.PLAYER_TOWN)
	for i: int in 50:
		var d: float = bot._delay()
		assert_between(d, 5.0, 15.0, "reaction delay within 5-15 s")

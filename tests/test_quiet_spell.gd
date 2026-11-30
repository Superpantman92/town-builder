extends GutTest
## Issue #187 quiet spells: after a quiet stretch the player gets one
## happening (advisor goal, caravan, envoy, bandit probe). QuietSpell keeps
## the timers and the goal; Game applies the effects. data/events.json "quiet".

const ARC_HUD := preload("res://scripts/ui/arc_hud.gd")


func before_each() -> void:
	Game.time_limit_min = 0
	Game.new_game(187, "normal")
	Game.paused = true
	Game.ai_enabled = false
	Game.arc_enabled = true
	Game.ai.clear()


func after_each() -> void:
	Game.arc_enabled = false
	Game.ai_enabled = false
	Game.paused = false
	Game.match_over = false
	Game.time_limit_min = int(Crowns.cfg().get("default_time_limit_min", 45))


func _quiet_time() -> float:
	return maxf(QuietSpell.num("first_at_s", 120.0), QuietSpell.num("after_s", 150.0)) + 1.0


func test_due_after_quiet_stretch_and_note_resets() -> void:
	var q := QuietSpell.new()
	q.reset(1)
	var after: float = QuietSpell.num("after_s", 150.0)
	assert_false(q.due(after - 1.0), "not before after_s")
	assert_true(q.due(_quiet_time()))
	q.note(_quiet_time())
	assert_false(q.due(_quiet_time() + after - 1.0), "a meaningful event restarts the timer")
	assert_true(q.due(_quiet_time() + after + 1.0))


func test_fire_starts_cooldown_and_pick_never_repeats() -> void:
	var q := QuietSpell.new()
	q.reset(7)
	var all_ok: Callable = func(_k: String) -> bool: return true
	var prev: String = ""
	for i: int in 20:
		var k: String = q.pick(all_ok)
		assert_ne(k, "")
		assert_ne(k, prev, "never the same kind twice in a row")
		q.fire(k, 1000.0 * (i + 1), k)
		prev = k
	assert_almost_eq(q.next_allowed, 20000.0 + QuietSpell.num("cooldown_s", 90.0), 0.001)
	var only_goal: Callable = func(k: String) -> bool: return k == "goal"
	q.last_kind = "goal"
	assert_eq(q.pick(only_goal), "", "nothing allowed but the last kind: no pick")


func test_pick_is_deterministic_per_seed() -> void:
	var a := QuietSpell.new()
	var b := QuietSpell.new()
	a.reset(42)
	b.reset(42)
	var all_ok: Callable = func(_k: String) -> bool: return true
	for i: int in 10:
		var ka: String = a.pick(all_ok)
		assert_eq(ka, b.pick(all_ok))
		a.fire(ka, float(i), "")
		b.fire(ka, float(i), "")


func test_goal_progress_reward_and_expiry() -> void:
	var q := QuietSpell.new()
	q.reset(1)
	var g: Dictionary = q.open_goal("train", 4, 100.0)
	assert_eq(int(g["reward"]), 4 * int(QuietSpell.sub("goal")["reward_gold_per_unit"]))
	assert_eq(q.progress("build", 1), 0, "other kinds do not count")
	assert_eq(q.progress("train", 3), 0)
	assert_eq(q.progress("train", 1), int(g["reward"]), "the fourth unit completes it")
	assert_true(q.goal.is_empty())
	assert_eq(q.goals_met, 1)
	q.open_goal("build", 1, 100.0)
	assert_false(q.expire_goal(100.0 + float(QuietSpell.sub("goal")["time_s"]) - 1.0))
	assert_true(q.expire_goal(100.0 + float(QuietSpell.sub("goal")["time_s"])))
	assert_eq(q.goals_missed, 1)


func test_game_fires_one_happening_after_quiet_stretch() -> void:
	watch_signals(Game)
	Game.clock = _quiet_time()
	Game._quiet_step()
	assert_signal_emit_count(Game, "quiet_event", 1)
	assert_eq(Game.quiet.fired.size(), 1)
	Game._quiet_step()
	assert_signal_emit_count(Game, "quiet_event", 1, "cooldown: no second happening at once")


func test_meaningful_event_resets_the_timer() -> void:
	Game.clock = _quiet_time()
	Game.crowns_changed.emit("player", 3, 4)
	assert_almost_eq(Game.quiet.last_activity, Game.clock, 0.001)
	watch_signals(Game)
	Game._quiet_step()
	assert_signal_not_emitted(Game, "quiet_event")


func test_train_goal_pays_gold_on_training_finished() -> void:
	var t: Town = Game.player_town()
	Game.quiet.open_goal("train", 3, Game.clock)
	var before: int = Treasury.gold(t)
	Game.training_finished.emit(t.id, "footman", 3)
	var reward: int = 3 * int(QuietSpell.sub("goal")["reward_gold_per_unit"])
	assert_eq(Treasury.gold(t), before + reward)
	assert_true(Game.quiet.goal.is_empty())


func test_caravan_gives_the_scarcest_resource() -> void:
	var t: Town = Game.player_town()
	t.stock["wood"] = 300.0
	t.stock["stone"] = 10.0
	t.stock["iron"] = 300.0
	var text: String = Game._quiet_fire("caravan")
	assert_string_contains(text, "stone")
	assert_almost_eq(float(t.stock["stone"]), 10.0 + float(QuietSpell.sub("caravan")["amount"]), 0.001)


func test_probe_waits_for_grace_and_min_clock() -> void:
	Game.difficulty = "hard"
	Game.clock = 10.0
	assert_false(Game._quiet_can("probe"), "never in the opening")
	Game.clock = maxf(float(QuietSpell.sub("probe")["min_clock_s"]), Difficulty.player_grace_s("hard")) + 1.0
	assert_true(Game._quiet_can("probe"))
	var text: String = Game._quiet_fire("probe")
	assert_ne(text, "")
	var scouts: int = 0
	for a: Army in Game.armies:
		if a.owner == "bandits":
			scouts = Town.count_units(a.units)
	var want: int = 0
	for u: String in (QuietSpell.sub("probe")["units"] as Dictionary):
		want += int(QuietSpell.sub("probe")["units"][u])
	assert_between(scouts, want, want * 2, "a small band, not a warband")
	assert_false(Game._quiet_can("probe"), "one bandit band at a time")
	Game.difficulty = "normal"


func test_plain_ai_player_town_gets_no_quiet_spells() -> void:
	Game.ai["player"] = AiController.new("player", "player")
	watch_signals(Game)
	Game.clock = _quiet_time()
	Game._quiet_step()
	assert_signal_not_emitted(Game, "quiet_event")
	Game.ai["player"] = HumanLikePlayer.new("player", "player")
	Game._quiet_step()
	assert_signal_emit_count(Game, "quiet_event", 1, "the human-like stand-in plays like a human")
	Game.ai.clear()


func test_envoy_line_for_every_lord() -> void:
	for o: String in ["baron", "warlord", "merchant"]:
		assert_gt(LordVoice.lines(o, "envoy").size(), 0, o)


func test_arc_hud_shows_open_goal() -> void:
	assert_eq(ARC_HUD.goal_text({}, 0.0), "")
	var q := QuietSpell.new()
	q.reset(1)
	var g: Dictionary = q.open_goal("train", 4, 0.0)
	q.progress("train", 1)
	var text: String = ARC_HUD.goal_text(g, 30.0)
	assert_string_contains(text, "1/4")
	assert_string_contains(text, "%d gold" % int(g["reward"]))

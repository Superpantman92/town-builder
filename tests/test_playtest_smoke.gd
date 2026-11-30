extends GutTest
## Smoke test for the headless playtest harness: one 3 minute AI-vs-AI match
## produces the JSON-ready report shape the balance workflow reads.


func test_playtest_report_has_expected_keys() -> void:
	var runner := PlaytestRunner.new()
	runner.seed_base = 4242
	runner.sample_every_s = 60.0
	runner.difficulty = "easy"
	var report: Dictionary = runner.run(1, 3.0)
	runner.shutdown()
	Game.ai_enabled = false
	Game.paused = false
	Game.match_over = false

	Game.difficulty = "normal"
	assert_true(report.has("meta"), "report has meta")
	# Issue #167: the printed summary names the difficulty.
	assert_eq(report["meta"]["difficulty"], "easy")
	assert_string_contains(PlaytestRunner.markdown(report), "Difficulty: Easy")
	assert_true(report.has("aggregate"), "report has aggregate")
	assert_true(report.has("runs"), "report has runs")
	assert_eq((report["runs"] as Array).size(), 1, "one seed ran")
	var run: Dictionary = (report["runs"] as Array)[0]
	for key: String in ["seed", "duration_s", "match_over", "samples", "summary", "towns"]:
		assert_true(run.has(key), "run has %s" % key)
	assert_gte((run["samples"] as Array).size(), 3, "sampled the opening minutes")
	var first: Dictionary = (run["samples"] as Array)[0]
	for key: String in ["t", "towns", "asks"]:
		assert_true(first.has(key), "sample has %s" % key)
	var town: Dictionary = (first["towns"] as Dictionary).values()[0]
	for key: String in ["owner", "town_hall", "stock", "grain_balance", "units", "army_count", "buildings"]:
		assert_true(town.has(key), "town sample has %s" % key)
	var summary: Dictionary = run["summary"]
	for key: String in ["winner", "battles", "combat", "stances", "raids", "market", "ask_ratios", "captures"]:
		assert_true(summary.has(key), "summary has %s" % key)
	for key: String in ["count", "kinds", "winner_units", "loser_units"]:
		assert_true((summary["battles"] as Dictionary).has(key), "battle summary has %s" % key)
	# Issue #164: the summary carries crowns, the verdict and world events.
	assert_true(summary.has("arc"), "summary has arc")
	for key: String in ["crowns", "crown_winner", "reason", "events", "coalitions", "oaths", "bandit_raids"]:
		assert_true((summary["arc"] as Dictionary).has(key), "arc summary has %s" % key)
	assert_eq((summary["arc"]["crowns"] as Dictionary).size(), 4, "crowns for all four lords")
	assert_true((report["aggregate"] as Dictionary).has("crown_winners"), "aggregate has crown winners")
	# Issue #173: diplomacy stats in the run summary, aggregate and printout.
	for key: String in ["pacts", "alliances", "betrayals", "tributes", "tribute_gold", "trade_deals", "messages"]:
		assert_true((summary["arc"]["diplomacy"] as Dictionary).has(key), "diplomacy summary has %s" % key)
	assert_true((report["aggregate"] as Dictionary).has("diplomacy"), "aggregate has diplomacy")
	assert_string_contains(PlaytestRunner.markdown(report), "Diplomacy: pacts")
	var life: Dictionary = summary["town_life"]
	var life_total: Dictionary = report["aggregate"]["town_life"]
	assert_eq(life_total["matches_with_edicts"], 1)
	assert_gt((life["by_edict"] as Dictionary).size(), 0)
	for key: String in ["strikes", "revolts", "mood_buckets", "enacted", "by_edict"]:
		assert_eq(life_total[key], life[key], "aggregate matches the one run's %s" % key)
	assert_eq((life["mood_buckets"] as Dictionary).values().reduce(func(a: int, b: int) -> int: return a + b), 24)
	assert_string_contains(PlaytestRunner.markdown(report), "Edicts enacted in 1/1 matches")
	for key: String in ["trades", "bank_fills", "by_resource"]:
		assert_true((summary["market"] as Dictionary).has(key), "market summary has %s" % key)


func test_route_usage_records_attack_and_raid_marches_and_chokepoint_battles() -> void:
	Game.new_game(190, "normal", 3)
	Game.player_town().units = {"footman": 10}
	var runner := PlaytestRunner.new()
	runner._cur = runner._blank_run(190, {})
	runner._connect()
	var a: Army = Game.send_army("player", "warlord", {"footman": 6}, Army.Mode.RAID)
	assert_not_null(a)
	var usage: Dictionary = runner._cur["route_usage"]
	var route: String = " > ".join(a.path)
	assert_eq(usage["army_routes"].get(route), 1)
	assert_eq(usage["attack_routes"].get(route), 1)
	assert_eq(usage["raid_routes"].get(route), 1)
	assert_eq(usage["attack_types"].get("track"), 1)
	assert_eq(usage["raid_types"].get("pass"), 1)

	var b := Army.create(999, "warlord", "warlord", "warlord", Army.Mode.INTERCEPT, {"footman": 1}, Game.roads)
	for site: String in ["wp_s_in", "red_pass"]:
		a.station(site)
		b.station(site)
		var pos: Vector3 = Game.roads.position_of(site)
		Game._start_engagement(a, pos, b, pos)
	assert_eq(usage["battles_by_terrain"]["ford"], 1)
	assert_eq(usage["battles_by_terrain"]["pass"], 1)
	runner.shutdown()
	Game.new_game(190)

extends GutTest
## Phase 4 milestone 1: intel per Watchtower level, ETA skew, size bands,
## warnings and the defender choice.


func before_each() -> void:
	Game.new_game(21)
	# These tests were written for a 6-footman garrison (E1 starts with 4).
	for id: String in Game.town_order:
		(Game.towns[id] as Town).units = {"footman": 6}
	Game.paused = true


func after_each() -> void:
	Game.paused = false


func _attack(units: Dictionary = {"footman": 6}, mode: Army.Mode = Army.Mode.RAID) -> Army:
	Game.town("warlord").units = units.duplicate()
	return Game.send_army("warlord", "player", units, mode)


func test_size_bands() -> void:
	assert_eq(Intel.size_band(3, 10), "Smaller")
	assert_eq(Intel.size_band(10, 10), "Similar")
	assert_eq(Intel.size_band(20, 10), "Larger")
	assert_eq(Intel.size_band(40, 10), "Overwhelming")
	assert_eq(Intel.size_band(5, 0), "Overwhelming")


func test_skew_bounds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i: int in 200:
		var s: float = Intel.roll_skew(rng)
		assert_between(s, Intel.SKEW_MIN, Intel.SKEW_MAX)


func test_levels_reveal_more() -> void:
	var a: Army = _attack({"footman": 4, "bowman": 2, "catapult": 1}, Army.Mode.CAPTURE)
	var r0: Dictionary = Intel.report(a, 0, 6, 1.4)
	assert_false(r0.has("attacker"))
	assert_false(r0["eta_exact"])
	assert_almost_eq(float(r0["eta"]), a.eta() * 1.4, 0.01)
	var r1: Dictionary = Intel.report(a, 1, 6, 1.4)
	assert_almost_eq(float(r1["eta"]), a.eta(), 0.01)
	assert_eq(r1["attacker"], "warlord")
	assert_false(r1.has("band"))
	var r2: Dictionary = Intel.report(a, 2, 6, 1.4)
	assert_eq(r2["band"], "Similar")
	assert_false(r2.has("composition"))
	var r3: Dictionary = Intel.report(a, 3, 6, 1.4)
	assert_eq(r3["mode"], "Capture")
	assert_eq(r3["composition"], {"infantry": 57, "ranged": 29, "siege": 14})
	assert_false(r3.has("units"))
	var r4: Dictionary = Intel.report(a, 4, 6, 1.4)
	assert_eq(r4["units"], {"footman": 4, "bowman": 2, "catapult": 1})


func test_warning_raised_and_uses_watchtower_level() -> void:
	watch_signals(Game)
	var a: Army = _attack()
	assert_signal_emitted(Game, "attack_warned")
	assert_eq(Game.warnings_for("player").size(), 1)
	assert_true(Game.events[-1].contains("WARNING"))
	var w: float = float(Game.warnings[a.id]["skew"])
	assert_between(w, 0.5, 1.5)
	assert_false(Game.intel_report(a.id, "player").has("attacker"))
	Game.player_town().set_level("watchtower", 3)
	assert_eq(Game.intel_report(a.id, "player")["mode"], "Raid")


func test_allies_share_intel_and_warnings() -> void:
	var a: Army = Game.send_army("warlord", "merchant", {"footman": 3}, Army.Mode.RAID)
	assert_eq(Game.warnings_for("player").size(), 0)
	Game.diplomacy.make_alliance("player", "merchant")
	Game.town("merchant").set_level("watchtower", 4)
	assert_eq(Game.warnings_for("player").size(), 1)
	assert_true(Game.intel_report(a.id, "player").has("units"))


func test_recall_marker_and_warning_cleared_on_return() -> void:
	var a: Army = _attack()
	assert_true(Game.intel_report(a.id, "player")["recallable"])
	a.travelled = a.path_length * 0.8
	assert_false(Game.intel_report(a.id, "player")["recallable"])
	a.travelled = a.path_length * 0.2
	Game.recall_army(a.id)
	Game.step(0.1)
	assert_false(Game.warnings.has(a.id))


func test_warning_cleared_when_a_raid_starts() -> void:
	var a: Army = _attack()
	assert_true(Game.warnings.has(a.id))
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	# E1: a starting town may have no lootable outside plots, so the raid
	# can finish and turn for home in the same tick. The warning still ends
	# the moment the army arrives.
	assert_true(a.state == Army.State.RAIDING or a.order == Army.Order.RETURN,
		"raid starts on arrival (or ends at once if there is nothing to loot)")
	assert_false(Game.warnings.has(a.id), "warning ends when the army arrives to raid")


func test_warning_cleared_when_a_siege_starts() -> void:
	var a: Army = _attack({"footman": 6}, Army.Mode.CAPTURE)
	assert_true(Game.warnings.has(a.id))
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	assert_not_null(Game.siege_at("player"))
	assert_false(Game.warnings.has(a.id), "warning ends when the army arrives to besiege")


func test_meet_on_road_intercepts() -> void:
	var a: Army = _attack({"footman": 4})
	var ahead: Array[String] = a.nodes_ahead()
	assert_false(ahead.is_empty())
	var node: String = ahead[ahead.size() - 1]
	var def: Army = Game.meet_on_road(a.id, node, {"footman": 6})
	assert_not_null(def)
	assert_eq(def.mode, Army.Mode.INTERCEPT)
	assert_eq(def.target, node)
	assert_eq(int(Game.player_town().units.get("footman", 0)), 0)


func test_spotting_at_watchtower_4() -> void:
	var a: Army = Game.send_army("merchant", "player", {"footman": 3}, Army.Mode.RAID)
	assert_false(Game.spotted_armies("player").has(a))
	Game.player_town().set_level("watchtower", 4)
	# Goldhaven -> wp_s -> Ashford: spotted once it is on the wp_s road.
	var seen: bool = false
	for i: int in 400:
		a.advance(0.5)
		if Game.spotted_armies("player").has(a):
			seen = true
			break
	assert_true(seen)


func test_allies_cannot_attack_each_other() -> void:
	Game.diplomacy.make_alliance("player", "baron")
	assert_eq(Game.send_block_reason("player", "baron", {"footman": 2}, Army.Mode.RAID), "Allies can't attack each other")
	assert_eq(Game.send_block_reason("player", "baron", {"footman": 2}, Army.Mode.REINFORCE), "")

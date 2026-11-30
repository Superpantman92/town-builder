extends GutTest
## Issue #214: the living chronicle (moments scored by drama, named heroes,
## grievances in lord lines and refusals, end-screen scroll, save / load).


func before_each() -> void:
	Game.time_limit_min = 0
	Game.new_game(214, "normal")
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


func _ai() -> String:
	for o: String in Game.lords():
		if o != Game.PLAYER_TOWN:
			return o
	return ""


func test_data_defines_moments_and_epithets() -> void:
	for k: String in ["first_blood", "betrayal", "wonder_built", "relief", "caravan_lost", "revolt", "title_stolen",
			"comeback", "hero_named", "hero_fell", "match_end"]:
		assert_false(Chronicle.moment_def(k).is_empty(), k)
		assert_gt((Chronicle.moment_def(k).get("lines", []) as Array).size(), 0, k)
	assert_eq(int(Chronicle.cfg().get("scroll_top", 0)), 8)


func test_record_scores_drama_and_fills_lines() -> void:
	var ch := Chronicle.new()
	ch.reset(1)
	var e: Dictionary = ch.record("betrayal", 10.0, {"a": "the Baron", "b": "the Warlord", "thing": "alliance"}, ["baron", "warlord"], 0.0, "player")
	assert_eq(int(e["drama"]), int(Chronicle.moment_def("betrayal")["drama"]) + int(Chronicle.cfg()["first_bonus"]))
	assert_false(String(e["text"]).contains("{"), "placeholders filled")
	assert_true(String(e["text"]).substr(0, 1) == String(e["text"]).substr(0, 1).to_upper(), "capitalised")
	var again: Dictionary = ch.record("betrayal", 20.0, {"a": "you", "b": "the Baron", "thing": "pact"}, ["player", "baron"], 0.0, "player")
	assert_eq(int(again["drama"]), int(Chronicle.moment_def("betrayal")["drama"]) + int(Chronicle.cfg()["player_bonus"]),
		"player bonus, no first bonus the second time")
	assert_eq(int(ch.stats["recorded"]), 2)
	assert_eq(int((ch.stats["by_kind"] as Dictionary)["betrayal"]), 2)
	var total: int = 0
	for b: int in ch.stats["buckets"]:
		total += b
	assert_eq(total, 2, "drama histogram counts every entry")


func test_entries_capped_and_top_is_dramatic_and_chronological() -> void:
	var ch := Chronicle.new()
	ch.reset(1)
	var keep: int = int(Chronicle.cfg()["keep"])
	for i: int in keep + 10:
		ch.record("caravan_lost", float(i), {"a": "x", "b": "y", "gold": 1, "place": "p"}, [], float(i % 7))
	ch.record("comeback", 999.0, {"a": "x", "n": 3}, [])
	assert_eq(ch.entries.size(), keep)
	var top: Array[Dictionary] = ch.top(8)
	assert_eq(top.size(), 8)
	assert_eq(String(top[-1]["kind"]), "comeback", "the comeback is the most dramatic and the latest")
	for i: int in range(1, top.size()):
		assert_true(int(top[i]["id"]) > int(top[i - 1]["id"]), "time order")


func test_epithets_earned_from_deeds() -> void:
	var ch := Chronicle.new()
	ch.reset(1)
	for i: int in 2:
		assert_true(ch.note_deeds(7, true, true, "Greywatch", 5, false, false, false).is_empty())
	var got: Dictionary = ch.note_deeds(7, true, true, "Greywatch", 5, false, false, false)
	assert_eq(String(got["epithet"]), "the Unbroken")
	assert_string_contains(String(got["deed"]), "Greywatch")
	assert_string_contains(String(got["deed"]), "3 assaults")
	var giant: Dictionary = ch.note_deeds(8, true, false, "Redmoor", 10, true, false, false)
	assert_eq(String(giant["epithet"]), "the Giant-Slayer")
	var h: Dictionary = ch.add_hero("c7", "Edric", "the Unbroken", "player", String(got["deed"]), "commander", 5.0)
	assert_eq(String(h["full"]), "Edric the Unbroken")
	assert_true(ch.note_deeds(7, true, true, "Greywatch", 5, true, false, false).is_empty(), "named once")
	assert_true(ch.hero_fell("c7", "fell at Greywatch"))
	assert_false(ch.hero_fell("c7", "again"))
	assert_eq(int(ch.stats["heroes"]), 1)
	assert_eq(int(ch.stats["hero_deaths"]), 1)


func test_commander_hero_name_in_summary_and_fate() -> void:
	var c := Commander.new()
	c.name = "Edric"
	assert_eq(c.hero_name(), "Edric")
	c.epithet = "the Unbroken"
	assert_eq(c.hero_name(), "Edric the Unbroken")
	assert_string_contains(c.summary(), "Edric the Unbroken")
	c.kill("Greywatch")
	assert_eq(c.fate, "Edric the Unbroken fell at Greywatch")


func test_comeback_tracking() -> void:
	var ch := Chronicle.new()
	ch.reset(1)
	assert_eq(ch.note_held("baron", 2), "")
	assert_eq(ch.note_held("baron", 1), "last_town")
	assert_eq(ch.note_held("baron", 2), "")
	assert_eq(ch.note_held("baron", 3), "comeback")
	assert_eq(ch.note_held("baron", 3), "", "once per lord")


func test_betrayal_records_moment_and_grievance_in_lord_lines() -> void:
	var o: String = _ai()
	var t: Dictionary = Game._begin_treaty("pact", Game.PLAYER_TOWN, o, {})
	assert_true(Game.break_treaty(Game.PLAYER_TOWN, int(t["id"])))
	assert_eq(int((Game.chronicle.stats["by_kind"] as Dictionary).get("betrayal", 0)), 1)
	assert_string_contains(Game.chronicle.grievance(o, Game.PLAYER_TOWN), "broke our")
	# Lord lines to the player recall the grievance (memory_chance forced to 1).
	var g: Dictionary = Chronicle.cfg()["grievances"]
	var chance: float = float(g["memory_chance"])
	g["memory_chance"] = 1.0
	var m: Dictionary = {"owner": o, "kind": "threat", "text": "Beware."}
	Game._chron_memory(m)
	g["memory_chance"] = chance
	assert_string_contains(String(m["text"]), "broke our")
	assert_true(bool(m.get("memory", false)))
	assert_string_contains(Game._chron_reason("No", o, Game.PLAYER_TOWN), "broke our")
	assert_eq(Game._chron_reason("No", _other_ai(o), Game.PLAYER_TOWN), "No", "no grievance, reason unchanged")


func _other_ai(not_me: String) -> String:
	for o: String in Game.lords():
		if o != Game.PLAYER_TOWN and o != not_me:
			return o
	return not_me


func test_first_blood_once_between_real_lords() -> void:
	var o: String = _ai()
	Game._arc_battle(Game.PLAYER_TOWN, "bandits", "the road")
	assert_false(Game.chronicle.firsts.has("first_blood"), "bandits do not count")
	Game._arc_battle(Game.PLAYER_TOWN, o, "Redmoor")
	Game._arc_battle(o, Game.PLAYER_TOWN, "Redmoor")
	assert_eq(int((Game.chronicle.stats["by_kind"] as Dictionary).get("first_blood", 0)), 1)
	assert_string_contains(String(Game.chronicle.entries[0]["text"]), "Redmoor")
	assert_string_contains(String(Game.chronicle.entries[0]["text"]), "the Lord of")


func test_match_end_and_share_text() -> void:
	Game._arc_finish(Game.PLAYER_TOWN, "crowns")
	assert_eq(int((Game.chronicle.stats["by_kind"] as Dictionary).get("match_end", 0)), 1)
	var text: String = Game.chronicle_text()
	assert_string_contains(text, "The Chronicle of Lumbria")
	assert_string_contains(text, "claims the crown")
	assert_string_contains(Game.realm_fate(), "Held:")


func test_end_screen_shows_scroll_and_copies_text() -> void:
	Game.chronicle.record("relief", 30.0, {"a": "the Baron", "b": "the Lord of X", "place": "Greywatch"}, [])
	Game.chronicle.add_hero("c1", "Edric", "the Unbroken", "player", "who held Greywatch against 3 assaults", "commander", 40.0)
	var es: PanelContainer = preload("res://scripts/ui/end_screen.gd").new()
	add_child_autofree(es)
	es.show_result(true)
	var sc: ChronicleScroll = es.get("scroll")
	assert_true(sc.visible, "the scroll opens first")
	assert_eq(sc.moment_rows(), Game.chronicle.top().size())
	var text: String = es.call("copy_chronicle")
	assert_string_contains(text, "Edric the Unbroken")
	assert_string_contains(text, "Greywatch")
	es.call("show_page", false)
	assert_false(sc.visible)


func test_vignette_motifs_cover_kinds() -> void:
	assert_eq(ChronicleScroll.motif("relief"), "swords")
	assert_eq(ChronicleScroll.motif("wonder_built"), "crown")
	assert_eq(ChronicleScroll.motif("hero_fell"), "skull")
	assert_eq(ChronicleScroll.motif("anything"), "banner")


func test_save_load_keeps_chronicle_and_old_saves_migrate() -> void:
	Game.chronicle.record("revolt", 12.0, {"a": "x", "place": "Ashford"}, [])
	Game.chronicle.add_hero("c3", "Mara", "the Bold", "player", "victor of 5 battles", "commander", 12.0)
	Game.chronicle.grieve(_ai(), Game.PLAYER_TOWN, "joint_broken", 12.0, {"place": "Redmoor"})
	var snap: Dictionary = bytes_to_var(var_to_bytes(SaveGame.snapshot(Game)))
	Game.chronicle = Chronicle.new()
	assert_eq(SaveGame.restore(Game, snap), "")
	assert_eq(Game.chronicle.entries.size(), 1)
	assert_eq(String(Game.chronicle.hero("c3")["full"]), "Mara the Bold")
	assert_string_contains(Game.chronicle.grievance(_ai(), Game.PLAYER_TOWN), "Redmoor")
	(snap["root"] as Dictionary).erase("chronicle")
	assert_eq(SaveGame.restore(Game, snap, 7), "")
	assert_eq(Game.chronicle.entries.size(), 0, "a version 7 save starts an empty chronicle")
	assert_eq(int(Game.chronicle.stats["recorded"]), 0)


func test_recording_is_cheap() -> void:
	var ch := Chronicle.new()
	ch.reset(1)
	var t0: int = Time.get_ticks_usec()
	for i: int in 2000:
		ch.record("caravan_lost", float(i), {"a": "x", "b": "y", "gold": 1, "place": "p"}, [], float(i % 50))
	var per_us: float = float(Time.get_ticks_usec() - t0) / 2000.0
	assert_lt(per_us, 200.0, "a record costs well under a millisecond (event-driven, no per-tick work)")


func test_great_battle_moment_scales_with_size() -> void:
	var ch := Chronicle.new()
	ch.reset(1)
	var small: Dictionary = ch.record("great_battle", 1.0, {"a": "x", "b": "y", "n": 60, "place": "p"}, [], 0.0)
	var big: Dictionary = ch.record("great_battle", 2.0, {"a": "x", "b": "y", "n": 200, "place": "p"}, [], 28.0)
	assert_gt(int(big["drama"]), int(small["drama"]))
	assert_string_contains(String(big["text"]), "200")

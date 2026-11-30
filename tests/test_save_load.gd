extends GutTest
## Issue #170: save / load round trips, deterministic replays after a load,
## mid-raid and mid-siege saves, slots, autosave rotation and bad files.


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	_clear_saves()
	Game.paused = true


func after_each() -> void:
	MapGen.set_forts_enabled(false)
	_clear_saves()
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.paused = false
	Game.loaded_from_save = false


func _clear_saves() -> void:
	for s: String in SaveGame.manual_slots() + SaveGame.autosave_slots():
		SaveGame.delete_slot(s)


func _run(seconds: float, dt: float = 0.1) -> void:
	var t: float = 0.0
	while t < seconds - 0.00001 and not Game.match_over:
		Game.step(dt)
		t += dt


func _live_match(seed_value: int) -> void:
	Game.new_game(seed_value, "normal", 3)
	Game.ai_enabled = true
	Game.arc_enabled = true
	Game.paused = true


## Save at T, play N more seconds -> hash A; load the save, play the same N
## seconds -> hash B. A == B means the save captured everything the sim reads.
func _assert_replay_matches(after_s: float, label: String) -> void:
	var snap: Dictionary = SaveGame.snapshot(Game)
	var h0: int = hash(var_to_bytes(snap))
	_run(after_s)
	var ha: int = SaveGame.state_hash(Game)
	assert_eq(SaveGame.restore(Game, snap), "", "%s: restore ok" % label)
	assert_eq(SaveGame.state_hash(Game), h0, "%s: restore gives the saved state back" % label)
	_run(after_s)
	assert_eq(SaveGame.state_hash(Game), ha, "%s: same state %ds after load" % [label, int(after_s)])


func test_round_trip_replays_identically_for_several_seeds() -> void:
	for seed_value: int in [3, 77, 2024]:
		_live_match(seed_value)
		_run(240.0)
		_assert_replay_matches(60.0, "seed %d" % seed_value)


func test_object_identity_and_types_survive() -> void:
	_live_match(5)
	_run(120.0)
	Game.allow_loose_units = true  # legacy garrison army (issue #191)
	for old: Army in Game.armies_of("player"):
		Game.disband_army(old.id)
	var t: Town = Game.player_town()
	t.units["footman"] = 12
	var a: Army = Game.create_army("player", {"footman": 12})
	assert_not_null(a)
	var snap: Dictionary = SaveGame.snapshot(Game)
	Game.new_game(9)
	assert_eq(SaveGame.restore(Game, snap), "")
	var b: Army = Game.army(a.id)
	assert_not_null(b, "army back")
	assert_eq(b.units.get("footman", 0), 12)
	assert_true(Game.armies.is_typed(), "typed array kept")
	assert_eq(Game.match_seed, 5, "seed restored")
	assert_almost_eq(Game.clock, 120.0, 0.01)
	assert_true(Game.ai.size() > 0 and Game.ai.values()[0] is AiController)


func _siege_setup() -> Army:
	Game.new_game(41)
	Game.ai_enabled = false
	Game.paused = true
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		t.units = {}
		t.stock["gold"] = 10000
	var dest: Town = Game.site("baron")
	dest.set_level("wall", 1)
	dest.units = {"footman": 6, "bowman": 4}
	var units: Dictionary = {"footman": 30, "bowman": 10}
	Town.add_units(Game.player_town().units, units)
	var a: Army = Game.create_army("player", units)
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, "baron"))
	a.fight_to_last = true
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	return a


func test_mid_siege_save_restores_the_battle_exactly() -> void:
	_siege_setup()
	assert_not_null(Game.siege_at("baron"), "siege running")
	_run(4.0)
	var e: Engagement = Game.siege_at("baron")
	var alive: int = e.sim.soldiers.size()
	assert_gt(alive, 0)
	_assert_replay_matches(8.0, "siege")
	var e2: Engagement = Game.siege_at("baron")
	assert_not_null(e2, "siege still on after load")
	# Re-wired hit feed: the restored sim still reports hits to Game.
	var hits: Array[int] = [0]
	var cb := func(_a: int, _b: int, _c: int, _d: String, _e: float, _f: bool, _g: String, _h: Vector3) -> void: hits[0] += 1
	Game.combat_hit.connect(cb)
	_run(3.0)
	Game.combat_hit.disconnect(cb)
	assert_gt(hits[0], 0, "combat_hit fires after a load")


func test_mid_raid_save_replays() -> void:
	Game.new_game(91)
	Game.ai_enabled = false
	Game.paused = true
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		t.units = {}
		t.stock = {"wood": 50.0, "stone": 50.0, "iron": 50.0, "grain": 50.0, "gold": 500}
	Game.player_town().units = {"footman": 20}
	var baron: Town = Game.town("baron")
	baron.set_level("woodcutter", 1)
	var plot: int = baron.plots_of("woodcutter")[0]
	var a: Army = Game.send_raid("player", [{"town_id": "baron", "plot": plot}], {"footman": 20})
	assert_not_null(a)
	a.travelled = a.path_length - 0.01
	_run(3.0)
	assert_eq(a.order, Army.Order.RAID, "raiding when saved")
	_assert_replay_matches(10.0, "raid")


func test_slots_write_read_and_load() -> void:
	_live_match(12)
	_run(30.0)
	assert_eq(Game.save_match("slot2"), "")
	var h: Dictionary = SaveGame.read_header("slot2")
	assert_eq(int(h["version"]), SaveGame.VERSION)
	assert_almost_eq(float(h["info"]["clock"]), 30.0, 0.01)
	var hash_saved: int = SaveGame.state_hash(Game)
	_run(30.0)
	assert_eq(Game.load_match("slot2"), "")
	assert_true(Game.loaded_from_save)
	assert_eq(SaveGame.state_hash(Game), hash_saved, "file round trip")
	assert_eq(Game.load_match("slot3"), "Empty save slot")


func test_incompatible_save_is_refused_gracefully() -> void:
	_live_match(13)
	DirAccess.make_dir_recursive_absolute(SaveGame.DIR)
	var f := FileAccess.open(SaveGame.slot_path("slot1"), FileAccess.WRITE)
	f.store_var({"magic": SaveGame.MAGIC, "version": SaveGame.VERSION + 99})
	f.close()
	var clock_before: float = Game.clock
	assert_eq(Game.load_match("slot1"), SaveGame.INCOMPATIBLE)
	assert_eq(Game.clock, clock_before, "match untouched")
	assert_true(SaveGame.read_header("slot1").has("error"))
	assert_eq(SaveGame.latest(), "", "an incompatible save is not Continue")


func test_autosave_rotates_and_latest_is_newest() -> void:
	_live_match(14)
	var first: String = SaveGame.autosave(Game)
	_run(5.0)
	var second: String = SaveGame.autosave(Game)
	assert_ne(first, second, "second autosave uses the other slot")
	_run(5.0)
	var third: String = SaveGame.autosave(Game)
	assert_eq(third, first, "third overwrites the oldest")
	assert_eq(SaveGame.latest(SaveGame.autosave_slots()), third)
	assert_eq(Game.load_match(SaveGame.latest()), "")
	assert_almost_eq(Game.clock, 10.0, 0.01)


func test_pause_menu_has_save_and_load_and_the_panels_work() -> void:
	Game.new_game(21)
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.get_node("UI/MatchUI")
	for n: String in ["SaveButton", "LoadButton"]:
		assert_not_null(ui.menu_popup.find_child(n, true, false), n)
	var save_panel: SaveLoadPanel = ui.menu_popup.save_panel
	assert_eq(save_panel.slots().size(), 3, "3 manual slots")
	assert_eq(save_panel.save_slot("slot1"), "")
	assert_true(SaveGame.read_header("slot1").has("info"))
	var load_panel: SaveLoadPanel = ui.menu_popup.load_panel
	load_panel.refresh()
	var go: Button = load_panel.rows.get_node("slot1/Go")
	assert_false(go.disabled, "saved slot loads")
	var empty: Button = load_panel.rows.get_node("slot3/Go")
	assert_true(empty.disabled)
	assert_string_contains(empty.tooltip_text, "empty")
	# Autosave ticks on real play time only.
	Game.paused = false
	assert_eq(main.tick_autosave(SaveGame.AUTOSAVE_INTERVAL_S - 1.0), "")
	assert_ne(main.tick_autosave(2.0), "", "autosave after 2 minutes")
	Game.paused = true
	main.autosave_timer = 0.0
	assert_eq(main.tick_autosave(500.0), "", "no autosave while paused")


func test_main_menu_continue_appears_with_a_save() -> void:
	var menu: Node3D = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	add_child_autofree(menu)
	await wait_process_frames(1)
	assert_false(menu.continue_button.visible, "no Continue without a save")
	Game.new_game(22)
	SaveGame.autosave(Game)
	menu.refresh_continue()
	assert_true(menu.continue_button.visible)
	assert_true(menu.load_button.visible)
	assert_string_contains(UiAccessibility.text_for(menu.continue_button), "Autosave 1")


func test_v2_classic_migration_keeps_a_marching_army_on_its_original_edge() -> void:
	var legacy: Dictionary = Defs.map.duplicate(true)
	var legacy_nodes: Array = ["player", "baron", "warlord", "merchant", "fort_west", "fort_east",
		"exchange", "wp_sw", "wp_nw", "wp_ne", "wp_se", "wp_w", "wp_e", "wp_s", "wp_n", "wp_s_in", "wp_n_in"]
	legacy["nodes"] = (legacy["nodes"] as Array).filter(func(n: Dictionary) -> bool: return n["id"] in legacy_nodes)
	legacy["edges"] = (legacy["edges"] as Array).filter(func(e: Array) -> bool: return e[0] in legacy_nodes and e[1] in legacy_nodes)
	for key: String in ["routes", "classic_revision", "river", "landmarks", "scenery", "woodlands"]:
		legacy.erase(key)
	Game.new_game(190, "normal", 3)
	Game.map_data = legacy
	Game.roads = RoadGraph.from_dict(legacy)
	Game.player_town().units = {"footman": 8}
	var a: Army = Game.send_army("player", "fort_west", {"footman": 8}, Army.Mode.CAPTURE)
	assert_not_null(a)
	a.travelled = 5.0
	var position: Vector3 = a.position(Game.roads)
	var path: Array[String] = a.path.duplicate()
	var snap: Dictionary = SaveGame.snapshot(Game)
	for entry: Dictionary in snap["objects"]:
		if entry.get("class") == "RoadGraph":
			entry["props"].erase("routes")
			entry["props"].erase("march_speeds")
	DirAccess.make_dir_recursive_absolute(SaveGame.DIR)
	var file := FileAccess.open(SaveGame.slot_path("slot1"), FileAccess.WRITE)
	file.store_var({"magic": SaveGame.MAGIC, "version": 2, "info": {"seed": 190}})
	file.store_var(snap)
	file.close()
	Game.new_game(42, "easy", 2, MapGen.HIGHLANDS, "small")
	assert_eq(Game.load_match("slot1"), "")
	var loaded: Army = Game.army(a.id)
	assert_eq(loaded._roads_ref, Game.roads)
	assert_eq(loaded.path, path)
	assert_eq(loaded.position(Game.roads), position)
	assert_true(Game.roads.nodes.has("crossroads"))
	assert_eq(Game.map_data, Defs.map)
	assert_true(Game._advance_on_roads(loaded, 200.0))

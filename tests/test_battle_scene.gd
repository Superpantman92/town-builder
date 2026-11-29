extends GutTest
## Battle view wiring: playback, Skip, end screen, Skirmish and player battles.


func before_each() -> void:
	Game.new_game(5)
	Game.paused = true


func after_each() -> void:
	Game.interactive_battles = false
	Game.paused = false


func _view() -> Node3D:
	var v: Node3D = (load("res://scenes/battle/battle.tscn") as PackedScene).instantiate()
	add_child_autofree(v)
	return v


func test_battle_view_plays_and_skips_to_end_screen() -> void:
	var v: Node3D = _view()
	await wait_process_frames(1)
	var town: Town = Town.create_start("d", "D", "warlord", Color.RED, false)
	town.levels["wall"] = 2
	var sim: BattleSim = BattleSim.create({"footman": 20, "bowman": 10, "catapult": 2}, null, {"footman": 6, "bowman": 8}, town, BattleSim.Context.TOWN_HOLD, 3)
	v.start(sim, "Test", Color.BLUE, Color.RED, false)
	assert_eq(v.siege_layer.get_child_count(), 2, "catapult models")
	assert_not_null(v._wall, "town battles show the wall")
	v.set_speed(4.0)
	for i: int in 40:
		v._process(0.1)
	assert_gt(sim.time, 10.0, "4x speed")
	assert_false(v.end_panel.visible)
	v.skip()
	assert_true(sim.finished)
	assert_true(v.end_panel.visible)
	assert_string_contains(v.end_text.text, "Attacker lost")


func test_skirmish_picker_starts_a_battle() -> void:
	var v: Node3D = _view()
	await wait_process_frames(1)
	v.open_skirmish()
	assert_true(v.picker.visible)
	v.pick_field.select(0)
	v._on_fight()
	assert_false(v.picker.visible)
	assert_not_null(v.sim)
	assert_gt(v.sim.soldiers.size(), 0)


func test_player_battle_opens_view_and_applies_result_on_continue() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(1)
	Game.paused = true
	assert_true(Game.interactive_battles)
	var t: Town = Game.player_town()
	t.units = {"trained_footman": 30}
	var a: Army = Game.send_army("player", "baron", {"trained_footman": 30}, Army.Mode.RAID)
	Game.step(a.eta() + 0.1)
	assert_not_null(main.battle, "battle view opened")
	assert_false(Game.pending_battle.is_empty())
	assert_true(Game.paused, "world waits for the battle")
	assert_false(main.get_node("UI").visible)
	main.battle.skip()
	assert_true(main.battle.end_panel.visible)
	assert_eq(a.mode, Army.Mode.RETURN, "result applied when the sim ends")
	assert_true(Game.paused, "still paused behind the end screen")
	assert_eq(Game.town("baron").unit_count(), 0)
	main.close_battle()
	assert_null(main.battle)
	assert_false(Game.paused)
	assert_true(main.get_node("UI").visible)
	assert_true(Game.armies.has(a))


func test_f8_opens_skirmish() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(1)
	main.open_skirmish()
	assert_not_null(main.battle)
	assert_true(main.battle.picker.visible)
	main.close_battle()
	assert_null(main.battle)

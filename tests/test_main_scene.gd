extends GutTest


func before_each() -> void:
	Game.new_game(3)


func test_main_scene_builds_world_and_ui() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var world: Node3D = main.get_node("World")
	for id: String in ["player", "baron", "warlord", "merchant", "fort_west", "fort_east", "exchange"]:
		assert_true(world.sites.has(id), id)
	assert_eq(world.site_at(Game.roads.position_of("baron") + Vector3(3, 0, 3)), "baron")
	assert_eq(world.site_at(Vector3(0, 0, 60)), "")
	assert_false(main.get_node("UI/TownPanel").visible)
	main.open_site("player")
	assert_true(main.get_node("UI/TownPanel").visible)
	main.open_site("warlord")
	assert_true(main.get_node("UI/SiteInfo").visible)


func test_town_panel_upgrade_button_queues_build() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(1)
	Game.paused = true
	var panel: PanelContainer = main.get_node("UI/TownPanel")
	main.open_site("player")
	var row: Dictionary = panel._rows["field:0"]
	assert_false((row["button"] as Button).disabled)
	(row["button"] as Button).pressed.emit()
	assert_eq(Game.player_town().queue.size(), 1)
	assert_eq((panel._rows["field:1"]["button"] as Button).text, "Build queue full")
	Game.paused = false


func _main() -> Node3D:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	return main


func test_military_tab_trains_and_cancels() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var panel: PanelContainer = main.get_node("UI/TownPanel")
	main.open_site("player")
	var tab: MilitaryTab = panel.military
	tab.refresh()
	var row: Dictionary = tab._unit_rows["footman"]
	(row["count"] as SpinBox).value = 2
	tab.refresh()
	assert_eq((row["button"] as Button).text, "Train 2")
	(row["button"] as Button).pressed.emit()
	assert_eq(Military.queue_of(Game.player_town(), "barracks").size(), 1)
	assert_eq((tab._unit_rows["bowman"]["button"] as Button).text, "Needs Archery Range 1")
	assert_string_contains((tab._unit_rows["bowman"]["button"] as Button).tooltip_text, "HP 70")
	(tab._queue_rows["barracks"][0]["cancel"] as Button).pressed.emit()
	assert_eq(Military.queue_of(Game.player_town(), "barracks").size(), 0)
	Game.paused = false


func test_send_dialog_sends_army_and_map_shows_it() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	main.open_site("baron")
	var info: PanelContainer = main.get_node("UI/SiteInfo")
	assert_true(info._send.visible)
	info._send.pressed.emit()
	var dialog: PanelContainer = main.get_node("UI/SendArmyDialog")
	assert_true(dialog.visible)
	assert_eq(dialog.target_id(), "baron")
	dialog.set_count("footman", 4)
	var a: Army = dialog.confirm()
	assert_not_null(a)
	assert_false(dialog.visible)
	assert_eq(int(Game.player_town().units["footman"]), 2)
	var layer: Node3D = main.get_node("Armies")
	layer.sync()
	assert_true(layer.visuals.has(a.id))
	assert_eq(layer.army_at(Game.roads.position_of("player")), a.id)
	main.open_army(a.id)
	var ap: PanelContainer = main.get_node("UI/ArmyPanel")
	assert_true(ap.visible)
	ap._recall.pressed.emit()
	assert_eq(a.mode, Army.Mode.RETURN)
	assert_string_contains(main.get_node("UI/EventLog")._label.text, "recalled")
	Game.paused = false


func test_capture_warning_for_strong_walls() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	Game.town("warlord").levels["wall"] = 3
	var dialog: PanelContainer = main.get_node("UI/SendArmyDialog")
	dialog.open("player", "warlord")
	dialog.set_mode(Army.Mode.CAPTURE)
	assert_string_contains(dialog._info.text, "Siege Engine")
	Game.paused = false

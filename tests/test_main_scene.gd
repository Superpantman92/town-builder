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

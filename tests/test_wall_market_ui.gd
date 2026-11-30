extends GutTest
## Town-centre wall row.

func before_each() -> void:
	Game.new_game(1713)
	Game.paused = true
	Game.ai_enabled = false


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _main() -> Node3D:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	return main


func test_town_hall_shows_the_wall_row_with_cost_reason_and_progress() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var ui: Control = main.ui
	var t: Town = Game.player_town()
	t.set_level("town_hall", 1)
	t.set_level("wall", 2)
	t.stock["stone"] = 5000.0
	t.stock["gold"] = 500.0
	ui.select(ActionCatalog.sel_site("player"))
	ui.call("open_modal", "build")
	await wait_process_frames(1)
	var tab: BuildTab = ui.modal.build_tab
	assert_true(tab._rows.has("wall"), "the Wall is a first-class town-centre row")
	var row: Dictionary = tab._rows["wall"]
	var title: Label = row["title"]
	var card: Control = row["card"]
	var badge: Label = row["badge"]
	var button: Button = row["button"]
	var progress: ProgressBar = row["progress"]
	assert_eq(title.text, "Wall")
	assert_eq(badge.text, "L2")
	assert_string_contains(card.tooltip_text, "HP 3000")
	assert_string_contains(card.tooltip_text, "+30%")
	assert_true(button.disabled, "Wall 3 needs Town Hall 2")
	assert_string_starts_with(button.tooltip_text, "Needs Town Hall 2")
	assert_false(progress.visible, "no progress bar before the upgrade is queued")

	t.set_level("town_hall", 2)
	tab.refresh()
	assert_false(button.disabled)
	assert_eq((row["prices"]["stone"] as Label).text, "500")
	assert_eq((row["prices"]["gold"] as Label).text, "25")
	assert_string_contains((row["time"] as Label).text, "2:00")
	button.pressed.emit()
	assert_true(BuildTab.is_queued(t, "wall"), "the button queues the same wall upgrade")
	assert_true(progress.visible, "the queued wall shows its progress bar")
	assert_eq(int(t.stock["stone"]), 4500)
	assert_eq(Treasury.gold(t), 475)
	assert_almost_eq(float(progress.value), 0.0, 0.001)
	t.advance_queue(60.0)
	tab.refresh()
	assert_almost_eq(float(progress.value), 0.5, 0.01)

	ui.modal.close()
	ui.enter_build_mode()
	assert_string_contains(ui._build_bar_label.text, "Walls: upgrade from the Town Hall")



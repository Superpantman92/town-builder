extends GutTest
## Army UI wiring (Phase C): New Army form, the army grid, Attack / Raid
## target mode with the hint bar, route preview with ETA chip, right-click
## shortcut, column layout and LOD tokens.


func before_each() -> void:
	Game.new_game(3)


func _main() -> Node3D:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	return main


func test_new_army_form_then_raid_in_two_clicks() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	Game.paused = true
	Game.ai_enabled = false
	Game.allow_loose_units = true  # legacy garrison test (issue #191)
	for old: Army in Game.armies_of("player"):
		Game.disband_army(old.id)
	Game.town("player").units = {"footman": 10, "bowman": 4}
	Game.player_town().set_level("military", 1)
	var ui: Control = main.ui
	# New Army lives on the military buildings (#144); the first one needs no research.
	ui.select(ActionCatalog.sel_building("player", Town.plot_target(Game.player_town().plots_of("military")[0])))
	(ui.buttons["new_army"] as ActionButton).pressed.emit()
	assert_true(ui.form.visible)
	ui.form.set_value("footman", 6)
	ui.form.set_value("bowman", 0)
	var a: Army = ui.form.confirm()
	assert_not_null(a)
	assert_eq(a.units, {"footman": 6})
	assert_eq(ui.selection["kind"], "own_army")
	assert_eq(int(ui.selection["army"]), a.id)
	assert_string_contains(ui._portrait_title.text, a.name)
	# R (or the Raid button) then left-click a target.
	assert_true(ui.handle_key(KEY_R))
	assert_eq(ui.pending, "raid")
	assert_true(ui.hint.visible)
	assert_string_contains(ui._hint_label.text, "Click a town to raid. Esc to cancel")
	ui.hover_target("baron")
	var rp: Node3D = main.get_node("RoutePreview")
	assert_gt(rp.dot_count(), 5, "dotted route")
	assert_string_contains(rp.chip_text(), "ETA")
	assert_true(ui.click_target("baron"))
	assert_eq(a.order, Army.Order.RAID)
	assert_false(ui.hint.visible)
	# B returns it.
	assert_true(ui.handle_key(KEY_B))
	assert_eq(a.order, Army.Order.RETURN)


func test_esc_cancels_target_mode_then_deselects() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	Game.town("player").units = {"footman": 10}
	var a: Army = Game.create_army("player", {"footman": 5})
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_army(a.id))
	(ui.buttons["attack"] as ActionButton).pressed.emit()
	assert_eq(ui.pending, "attack")
	assert_true(ui.handle_key(KEY_ESCAPE))
	assert_eq(ui.pending, "")
	assert_eq(ui.selection["kind"], "own_army")
	assert_true(ui.handle_key(KEY_ESCAPE))
	assert_eq(ui.selection["kind"], "none")


func test_right_click_repeats_attack_on_enemies_only() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	Game.paused = true
	Game.town("player").units = {"footman": 10}
	var a: Army = Game.create_army("player", {"footman": 5})
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_army(a.id))
	assert_true(ui.right_click("warlord", ""))
	assert_eq(a.order, Army.Order.ATTACK)
	assert_eq(a.order_target, "warlord")


func test_picker_adds_raid_tiles_up_to_the_cap() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	Game.ai_enabled = false
	var t: Town = Game.town("baron")
	t.set_level("woodcutter", 1)
	t.set_level("farm", 1)
	Game.player_town().units = {"footman": 10}
	var a: Army = Game.create_army("player", {"footman": 5})
	var ui: Control = main.ui
	ui.picker.call("open", "raid", "baron")
	assert_eq(ui.picker.targets.size(), 1, "the richest tile is picked first")
	ui.picker.call("add_tile")
	assert_eq(ui.picker.targets.size(), 2, "Add tile appends the next outer plot")
	assert_string_contains(ui.picker._deal.text, "cost", "the picker shows cost vs expected loot")
	assert_not_null(ui.picker.call("confirm"))
	assert_eq(a.order, Army.Order.RAID)
	assert_eq(a.raid_targets.size(), 2, "the multi-target list reached the army")
	ui.picker.call("open", "raid", "baron")
	assert_eq(ui.picker.targets.size(), 1, "a fresh raid starts with one tile")


func test_column_two_abreast_banner_leading() -> void:
	var slots: Array[Vector2] = preload("res://scripts/world/army_visual.gd").column_slots(5)
	assert_eq(slots.size(), 5)
	assert_almost_eq(absf(slots[0].x - slots[1].x), 1.5, 0.001, "two abreast, 1.5 m")
	assert_almost_eq(slots[0].y, slots[1].y, 0.001)
	assert_almost_eq(slots[0].y - slots[2].y, 1.5, 0.001, "rows 1.5 m apart")
	assert_lt(slots[0].y, 0.0, "banner bearer leads at the front")


func test_army_visual_label_shows_order_icon() -> void:
	Game.town("player").units = {"footman": 10}
	var a: Army = Game.create_army("player", {"footman": 5})
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	var t: String = preload("res://scripts/world/army_visual.gd").label_text(a)
	assert_string_contains(t, Army.ORDER_ICONS[Army.Order.RAID])
	assert_string_contains(t, "1st Army")


func test_raid_target_uses_the_route_preview_waypoint() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	Game.ai_enabled = false
	Game.player_town().units = {"footman": 10}
	var a: Army = Game.create_army("player", {"footman": 6})
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_army(a.id))
	ui.begin_target("raid")
	assert_true(ui.choose_route_waypoint("wp_s_in"))
	ui.hover_target("merchant")
	var preview: Array[String] = main.get_node("RoutePreview").shown_path.duplicate()
	assert_true(preview.has("wp_s_in"))
	assert_string_contains(ui._hint_label.text, "South Ford")
	assert_true(ui.click_target("merchant"))
	assert_eq(a.path, preview)
	assert_eq(a.order, Army.Order.RAID)

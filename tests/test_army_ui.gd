extends GutTest
## Phase A army UI wiring: roster rail, New Army sliders, command bar,
## radial, route preview with ETA chip, column layout and LOD tokens.


func before_each() -> void:
	Game.new_game(3)


func _main() -> Node3D:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	return main


func test_new_army_from_sliders_and_orders_from_the_bar() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	Game.paused = true
	Game.ai_enabled = false
	Game.town("player").units = {"footman": 10, "bowman": 4}
	var cmd: Control = main.get_node("UI/ArmyCommand")
	cmd.refresh()
	assert_not_null(cmd.rail.get_node("Garrison"))
	cmd.open_form("new")
	cmd.set_form_value("footman", 6)
	cmd.set_form_value("bowman", 0)
	var a: Army = cmd.confirm_form()
	assert_not_null(a)
	assert_eq(a.units, {"footman": 6})
	assert_eq(cmd.selected_id, a.id)
	assert_not_null(cmd.rail.get_node("Army%d" % a.id))
	assert_true(cmd.get_node("CommandBar").visible)
	# A then left-click a target.
	assert_true(cmd.handle_key(KEY_R))
	assert_eq(cmd.pending_order, Army.Order.RAID)
	assert_true(cmd.click_target("baron"))
	assert_eq(a.order, Army.Order.RAID)
	var rp: Node3D = main.get_node("RoutePreview")
	assert_gt(rp.dot_count(), 5, "dotted route")
	assert_string_contains(rp.chip_text(), "ETA")
	# B returns it.
	assert_true(cmd.handle_key(KEY_B))
	assert_eq(a.order, Army.Order.RETURN)


func test_radial_offers_attack_and_raid_on_enemies_only() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	Game.paused = true
	Game.town("player").units = {"footman": 10}
	var cmd: Control = main.get_node("UI/ArmyCommand")
	var a: Army = Game.create_army("player", {"footman": 5})
	cmd.select(a.id)
	assert_false(cmd.open_radial("player", Vector2(300, 300)))
	assert_true(cmd.open_radial("warlord", Vector2(300, 300)))
	assert_true(cmd.radial.visible)
	(cmd.radial.get_node("Buttons/Attack") as Button).pressed.emit()
	assert_eq(a.order, Army.Order.ATTACK)
	assert_eq(a.order_target, "warlord")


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

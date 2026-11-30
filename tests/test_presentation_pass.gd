extends GutTest

const MAIN := preload("res://scenes/main.tscn")
const STRESS := preload("res://scripts/world/stress_test.gd")
const REPORT := preload("res://scripts/ui/battle_report_panel.gd")

var _motion: bool
var _touch_device: int


func before_each() -> void:
	_motion = Settings.reduce_motion
	_touch_device = TouchMap._hardware_touch
	Settings.reduce_motion = true
	Game.new_game(183)
	Game.paused = true


func after_each() -> void:
	Settings.reduce_motion = _motion
	TouchMap._hardware_touch = _touch_device
	Game.paused = false


func _match(view_size: Vector2i) -> Node3D:
	var viewport := SubViewport.new()
	viewport.size = view_size
	add_child_autofree(viewport)
	var main: Node3D = MAIN.instantiate()
	viewport.add_child(main)
	Game.ai_enabled = false
	return main


func test_blender_icons_cover_every_definition_and_keep_fallbacks() -> void:
	var ids: Array = Defs.unit_order + Defs.building_order + Defs.resources.keys() + Defs.commanders["traits"].keys() + ["commander"]
	for id: String in ids:
		var art: Texture2D = UiTheme.icon(id)
		assert_eq(UiTheme.icon_path(id), "res://assets/icons/rendered/%s.png" % id)
		assert_not_null(art, id)
		if art != null:
			assert_eq(art.get_size(), Vector2(96, 96), id)
	assert_eq(UiTheme.icon_path("attack"), "res://assets/icons/attack.svg")
	assert_eq(UiTheme.icon_bb("missing_icon"), UiTheme.resource_glyph("missing_icon"))


func test_train_build_battle_and_report_show_inventory_art() -> void:
	var main: Node3D = _match(Vector2i(1280, 720))
	await wait_process_frames(2)
	var train: Control = main.ui.find_child("Unit_footman", true, false)
	assert_eq((train.get_node("Icon") as TextureRect).texture, UiTheme.icon("footman"))
	var train_button: Button = train.get_node("Train")
	var tooltip: Control = train_button._make_custom_tooltip("Train a footman")
	add_child_autofree(tooltip)
	assert_eq((tooltip.get_node("Icon") as TextureRect).texture, UiTheme.icon("footman"))
	main.ui.select(ActionCatalog.sel_site("player"))
	main.ui.open_modal("build")
	var hall: Control = main.ui.modal.build_tab.find_child("town_hall", true, false)
	assert_eq((hall.find_child("Icon", true, false) as TextureRect).texture, UiTheme.icon("town_hall"))
	var row: Control = main.ui.battle_panel._group_row({"unit": "slinger", "name": "Slinger", "alive": 2,
		"total": 3, "hp": 0.5, "morale": 1.0, "routed": false})
	add_child_autofree(row)
	assert_eq((row.get_node("Icon") as TextureRect).texture, UiTheme.icon("slinger"))
	var report: ScreenPanel = REPORT.new()
	add_child_autofree(report)
	report.show_report({"id": 810, "sides": [{"before": {"footman": 3}, "commanders": [{"traits": ["hawkeye"]}]}],
		"loot": {"grain": 5}})
	for id: String in ["footman", "commander", "hawkeye", "grain"]:
		assert_string_contains(report._body.text, UiTheme.icon_path(id))


func test_live_overlay_rects_do_not_overlap_at_requested_view_sizes() -> void:
	var main: Node3D = _match(Vector2i(1280, 720))
	var viewport: SubViewport = main.get_viewport()
	var battle: Engagement = STRESS.spawn()
	assert_true(main.ui.open_battle_panel(battle.id))
	var side: VBoxContainer = main.ui.battle_panel.side_boxes[0]
	var group: Control = side.get_child(2)
	main.ui.battle_panel.refresh()
	assert_same(side.get_child(2), group, "a live update preserves the tooltip target")
	main.tut.show()
	main.tips_card._show({"kind": "grain", "title": "Grain is running out", "text": "Buy grain to keep your garrison fed.",
		"can_buy": true, "selling": true})
	Game.treaties.pending.append({"id": 183, "from": "baron", "to": "player", "expires": 30.0,
		"text": "A truce would keep the trade roads open for both our towns."})
	main.lord_feed.refresh()
	main.arc_hud._on_danger("baron", 12)
	Game.town("merchant").units["footman"] = 5
	assert_not_null(Game.send_army("merchant", "player", {"footman": 3}, Army.Mode.RAID))
	for dims: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(853, 480), Vector2i(1280, 720)]:
		viewport.size = dims
		await wait_process_frames(5)
		var view := Rect2(Vector2.ZERO, Vector2(dims))
		var layout: Array[Control] = [main.ui.top_bar, main.arc_hud, main.ui.trade_strip, main.lord_feed,
			main.tips_card, main.banner, main.combat_alert, main.ui.battle_panel, main.ui.build_button, main.ui.panel]
		var rects: Array[Rect2] = []
		for control: Control in layout:
			assert_true(control.is_visible_in_tree(), "%s is enabled at %s" % [control.name, dims])
			var rect: Rect2 = control.get_global_rect()
			if main._left_rail.is_ancestor_of(control):
				rect = rect.intersection(main._left_rail.get_global_rect())
			elif main._right_rail.is_ancestor_of(control):
				rect = rect.intersection(main._right_rail.get_global_rect())
			if rect.has_area():
				assert_true(view.grow(1.0).encloses(rect), "%s fits %s (%s)" % [control.name, dims, rect])
			rects.append(rect)
		for i: int in layout.size():
			for j: int in range(i + 1, layout.size()):
				assert_false(rects[i].has_area() and rects[j].has_area() and rects[i].intersects(rects[j]),
					"%s %s vs %s %s at %s" % [layout[i].name, rects[i], layout[j].name, rects[j], dims])


func test_touch_tap_drag_pinch_and_hold_use_match_commands() -> void:
	TouchMap._hardware_touch = 1
	var window: Window = get_tree().root
	var previous: Vector2i = window.content_scale_size
	var main: Node3D = _match(Vector2i(840, 420))
	window.content_scale_size = previous
	await wait_process_frames(3)
	assert_true(main._right_rail.get_global_rect().encloses(main.arc_hud.strip.get_global_rect()),
		"the crown standings are readable in touch landscape")
	assert_false(main.ui.build_button.get_global_rect().intersects(main.ui.minimap.get_global_rect()))
	var rig: CameraRig = main.camera_rig
	var at: Vector2 = rig.camera.unproject_position(Game.roads.position_of("player"))
	assert_eq(main.ui.selection.kind, "none")
	_send_touch(main, 0, at, true)
	assert_eq(main.ui.selection.kind, "none", "touch press waits for a tap or gesture")
	_send_touch(main, 0, at, false)
	assert_eq(main.ui.selection.kind, "own_town")
	var ground: Vector3 = rig.ground_at(at)
	var down: Vector2 = at + Vector2(55, 20)
	_send_touch(main, 0, at, true)
	_send_drag(main, 0, down)
	_send_touch(main, 0, down, false)
	assert_almost_eq(rig.ground_at(down), ground, Vector3.ONE * 0.01, "drag tracks the original ground point")
	assert_eq(main.ui.selection.kind, "own_town", "a drag does not select")
	var before: float = rig.distance
	_send_touch(main, 0, at, true)
	_send_touch(main, 1, at + Vector2(50, 0), true)
	_send_drag(main, 1, at + Vector2(100, 0))
	_send_touch(main, 1, at + Vector2(100, 0), false)
	_send_touch(main, 0, at, false)
	assert_almost_eq(rig.distance, before / 2.0, 0.01, "spreading fingers zooms toward the map")
	assert_eq(main.ui.selection.kind, "own_town", "a pinch does not select")
	main.ui.begin_target("attack")
	_send_touch(main, 0, at, true)
	main._touch.tick(TouchMap.HOLD_SECONDS)
	_send_touch(main, 0, at, false)
	assert_eq(main.ui.pending, "", "long press uses the context cancel path")
	var hud_button: ActionButton = main.ui.buttons["upgrade"]
	var hud_at: Vector2 = hud_button.get_global_rect().get_center()
	_send_touch(main, 0, hud_at, true)
	assert_false(main._touch.active(0), "a contact on a HUD control stays in the GUI")
	_send_touch(main, 0, hud_at, false)
	main.ui.open_modal("build")
	_send_touch(main, 0, at, true)
	assert_false(main._touch.active(0), "a modal owns the input")
	assert_gte(main.ui.buttons["upgrade"].custom_minimum_size.x, TouchMap.ACTION_TARGET)
	main.ui.modal.hide()
	main.ui.enter_build_mode()
	await wait_process_frames(4)
	var notice: Rect2 = main.ui.build_bar.get_global_rect()
	assert_false(notice.intersects(main._right_rail.get_global_rect()))
	assert_false(notice.intersects(main._left_rail.get_global_rect()))
	assert_false(notice.intersects(main.ui.grid.get_global_rect()))


func _send_touch(main: Node, index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	main.get_viewport().push_input(event, true)


func _send_drag(main: Node, index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	main.get_viewport().push_input(event, true)

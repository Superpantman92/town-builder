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
		var layout: Array[Control] = [main.ui.top_bar, main.arc_hud, main.lord_feed,
			main.tips_card, main.banner, main.combat_alert, main.ui.battle_panel, main.ui.build_button, main.ui.panel]
		var rects: Array[Rect2] = []
		for control: Control in layout:
			assert_true(control.is_visible_in_tree(), "%s is enabled at %s" % [control.name, dims])
			var rect: Rect2 = control.get_global_rect()
			if main._left_rail.is_ancestor_of(control):
				rect = rect.intersection(main._left_rail.get_global_rect())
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
	assert_true(main.arc_hud.get_global_rect().encloses(main.arc_hud.strip.get_global_rect()),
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
	assert_false(notice.intersects(main.arc_hud.get_global_rect()))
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


## #183 uses the logical canvas size. 853 × 480 is 1280 × 720 at 150%.
const PRESENTATION_SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(853, 480)]
const MENU := preload("res://scenes/menu.tscn")


func test_title_campaign_and_new_game_fit_with_anchored_tooltips() -> void:
	for dims: Vector2i in PRESENTATION_SIZES:
		var viewport := SubViewport.new()
		viewport.size = dims
		add_child_autofree(viewport)
		var title: Node3D = MENU.instantiate()
		viewport.add_child(title)
		var help := UiAccessibility.new()
		viewport.add_child(help)
		await wait_process_frames(4)
		var new_game: Button = title.menu.get_node("NewGame")
		var campaign: Button = title.menu.get_node("CampaignButton")
		_assert_disjoint(new_game, campaign)
		_assert_disjoint(title.menu, title._news)
		var new_game_rect: Rect2 = new_game.get_global_rect()
		await _hover_tooltip(viewport, help, new_game)
		assert_eq(new_game.get_global_rect(), new_game_rect, "tooltip does not change its container")
		_move_mouse(viewport, Vector2(dims) - Vector2(150, 2))
		await wait_process_frames(2)
		assert_false(help._tip.visible, "leaving a focused title button hides its hover tooltip")

		title._open(title.campaign_panel)
		await wait_process_frames(3)
		var board: Control = title.campaign_panel.content.get_node("MissionRoute")
		var seal: Button = board.get_child(0)
		_assert_fits(title.campaign_panel)
		_assert_disjoint(seal, board.get_child(1))
		await _hover_tooltip(viewport, help, seal)
		seal.pressed.emit()
		await wait_process_frames(2)
		assert_false(help._tip.visible, "a tooltip from the campaign map disappears in the briefing")
		assert_true(title.campaign_panel.content.has_node("StartMission"))
		_assert_fits(title.campaign_panel)
		title.campaign_panel.close()
		title.campaign_panel.close()

		title._open(title.new_game)
		await wait_process_frames(4)
		_assert_fits(title.new_game)
		_assert_disjoint(title.new_game.scroll, title.new_game.start_button)
		await _hover_tooltip(viewport, help, title.new_game.guided)
		assert_gt(help._text.get_line_count(), 1, "long help wraps")
		help._on_window_blur()
		assert_false(help._tip.visible, "window focus loss clears the tooltip")
		viewport.free()


func test_build_queue_and_trade_rows_fit_at_presentation_sizes() -> void:
	var main: Node3D = _match(PRESENTATION_SIZES[0])
	var viewport: SubViewport = main.get_viewport()
	var town: Town = Game.player_town()
	for resource: String in Defs.RESOURCE_IDS:
		town.stock[resource] = 5000.0
	town.set_level("market", 1)
	assert_true(Game.request_upgrade(town.id, "town_hall"))
	var merchant: Town = Game.town("merchant")
	merchant.set_level("market", 1)
	merchant.stock["wood"] = 300.0
	var offer: Dictionary = Game.place_trade_offer(merchant.id, "wood", "stone", Vector2i(10, 10), 20.0)
	assert_false(offer.is_empty())
	var text_scale: float = Settings.text_scale
	Settings.text_scale = 1.25
	Settings._accessibility.refresh()
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_site(town.id))
	ui.queue_chips.refresh()
	for dims: Vector2i in PRESENTATION_SIZES:
		viewport.size = dims
		await wait_process_frames(6)
		main.layout_overlays()
		await wait_process_frames(2)
		var town_card: Control = ui.panel.get_node("Zones/Portrait/TownCard")
		assert_true(ui._queue_scroll.visible and ui.queue_chips.get_child(0).visible)
		_assert_fits(ui._queue_scroll)
		_assert_disjoint(ui._queue_scroll, town_card)

		ui.open_modal("trade")
		await wait_process_frames(3)
		var rates: Array[Control] = []
		for resource: String in ["wood", "stone", "iron", "grain"]:
			var row: Control = ui.modal.trade_board.find_child("BuyPrice_" + resource, true, false)
			var price: Label = row.get_node("Rate_" + resource)
			assert_true(row.get_global_rect().encloses(price.get_global_rect()))
			var board: Rect2 = ui.modal.trade_board.get_global_rect().grow(1)
			assert_gte(row.get_global_rect().position.x, board.position.x)
			assert_lte(row.get_global_rect().end.x, board.end.x)
			assert_gte(price.get_theme_font_size("font_size"), 16)
			if not rates.is_empty():
				_assert_disjoint(rates.back(), row)
				if rates.size() >= 2:
					var matching: Label = rates[rates.size() - 2].get_child(-1)
					assert_almost_eq(price.get_global_rect().end.x, matching.get_global_rect().end.x, 1.0)
			rates.append(row)
		var card: TradeOfferCard = ui.modal.trade_board._tiles[int(offer["id"])]
		_assert_disjoint(card._give, card._get)
		assert_true(card._give_icon.visible and card._get_icon.visible)
		assert_true(card.get_global_rect().grow(1).encloses(card._content.get_global_rect()))

		ui.open_modal("build")
		for i: int in town.plots.size():
			if not bool(town.plots[i]["inside"]) and town.plots[i]["building"] == "":
				ui.modal.build_tab.show_plot(i)
				break
		await wait_process_frames(4)
		_assert_fits(ui.modal)
		assert_false(ui._queue_scroll.visible, "queue steps aside while the build dialog is open")
		assert_eq(town.queue.size(), 1)
		var woodcutter: Dictionary = ui.modal.build_tab._rows["woodcutter"]
		var label: Label = woodcutter["title"]
		assert_eq(label.text, "Woodcutter")
		assert_eq(label.get_line_count(), 1)
		assert_eq((woodcutter["badge"] as Label).text, "L1")
		assert_string_contains((woodcutter["card"] as Control).tooltip_text, "Production")
		_assert_disjoint(label, woodcutter["cost"])
		ui.modal.hide()
	Settings.text_scale = text_scale
	Settings._accessibility.refresh()


func test_build_grid_pages_show_complete_cards_at_narrow_size() -> void:
	var text_scale: float = Settings.text_scale
	Settings.text_scale = Settings.TEXT_SCALE_MAX
	Settings._accessibility.refresh()
	var main: Node3D = _match(Vector2i(853, 480))
	var tab: BuildTab = main.ui.modal.build_tab
	var town: Town = Game.player_town()
	for i: int in town.plots.size():
		if bool(town.plots[i]["inside"]) and town.plots[i]["building"] == "":
			main.ui.open_modal("build")
			tab.show_plot(i)
			break
	await wait_process_frames(5)
	assert_true(tab.find_children("*", "ScrollContainer", true, false).is_empty())
	var military: Dictionary = tab._rows["military"]
	assert_eq((military["title"] as Label).text, "Military")
	assert_eq((military["badge"] as Label).text, "L1")
	assert_string_contains((military["card"] as Control).tooltip_text, "shared queue")
	var seen: Dictionary = {}
	while true:
		for id: String in tab._rows:
			var card: Control = tab._rows[id]["card"]
			if card.visible:
				assert_false(seen.has(id))
				seen[id] = true
				assert_true(tab.get_global_rect().encloses(card.get_global_rect()), "%s fully visible" % id)
				var title: Label = tab._rows[id]["title"]
				assert_gte(title.size.x, title.get_minimum_size().x, "%s shows the whole name" % id)
				_assert_disjoint(title, tab._rows[id]["badge"])
				if tab._pager.visible:
					_assert_disjoint(card, tab._pager)
		if tab._next.disabled:
			break
		tab._next.pressed.emit()
		await wait_process_frames(3)
	assert_eq(seen.size(), tab._rows.size())
	Settings.text_scale = text_scale
	Settings._accessibility.refresh()


func test_sell_popover_leaves_notifications_and_attack_banner_clear() -> void:
	var main: Node3D = _match(Vector2i(1280, 720))
	var top: Control = main.ui.top_bar
	Game.player_town().set_level("market", 1)
	main.ui.toasts.push("Training complete")
	await wait_process_frames(3)
	var starting_y: float = main._left_rail.position.y
	top.call("_open_sell", "wood")
	await wait_process_frames(2)
	var sell: Rect2 = top.sell_popover_rect()
	assert_gt(main._left_rail.position.y, starting_y)
	assert_false(sell.intersects(main._left_rail.get_global_rect()))
	top.close_popovers()
	await wait_process_frames(2)
	assert_eq(main._left_rail.position.y, starting_y)

	Game.town("merchant").units["footman"] = 5
	assert_not_null(Game.send_army("merchant", "player", {"footman": 3}, Army.Mode.RAID))
	await wait_process_frames(2)
	assert_true(main.banner.visible)
	assert_true(top.get_global_rect().end.y < main.banner.get_global_rect().end.y)
	top.call("_open_sell", "grain")
	await wait_process_frames(2)
	assert_false(top.sell_popover_rect().intersects(main.banner.get_global_rect()))


func _assert_fits(control: Control) -> void:
	assert_true(control.get_viewport_rect().grow(1.0).encloses(control.get_global_rect()),
		"%s fits in %s" % [control.name, control.get_viewport_rect().size])


func _assert_disjoint(a: Control, b: Control) -> void:
	assert_false(a.get_global_rect().intersects(b.get_global_rect()),
		"%s %s vs %s %s" % [a.name, a.get_global_rect(), b.name, b.get_global_rect()])


func _move_mouse(viewport: Viewport, point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	viewport.push_input(motion, true)


func _hover_tooltip(viewport: Viewport, help: UiAccessibility, target: Control) -> void:
	_move_mouse(viewport, target.get_global_rect().get_center())
	await wait_process_frames(2)
	help._process(UiAccessibility.HOVER_DELAY)
	assert_true(help._tip.visible, "shows help for " + String(target.name))
	assert_eq(help._text.text, UiAccessibility.text_for(target))
	assert_lte(help._tip.size.x, UiAccessibility.TIP_WIDTH)
	assert_lte(help._tip.size.y, 96.0, "wraps to the content height")
	_assert_fits(help._tip)
	_assert_disjoint(help._tip, target)

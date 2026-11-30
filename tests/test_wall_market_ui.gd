extends GutTest
## Town-centre wall row, trade success toast and top-bar market popovers.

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
	var info: Label = row["info"]
	var cost: Label = row["cost"]
	var button: Button = row["button"]
	var progress: ProgressBar = row["progress"]
	assert_string_contains(title.text, "Wall")
	assert_string_contains(title.text, "L2")
	assert_string_contains(info.text, "HP 3000")
	assert_string_contains(info.text, "+30%")
	assert_true(button.disabled, "Wall 3 needs Town Hall 2")
	assert_string_starts_with(button.tooltip_text, "Needs Town Hall 2")
	assert_false(progress.visible, "no progress bar before the upgrade is queued")

	t.set_level("town_hall", 2)
	tab.refresh()
	assert_false(button.disabled)
	assert_string_contains(cost.text, "500")
	assert_string_contains(cost.text, "25g")
	assert_string_contains(cost.text, "2:00")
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


func test_trade_success_toast_is_green_and_errors_stay_red() -> void:
	var strip: Control = preload("res://scripts/ui/trade_strip.gd").new()
	add_child_autofree(strip)
	await wait_process_frames(1)
	strip.call("_on_trade_completed", 1, "baron", "player", 2, 7)
	var status: Label = strip.find_child("Status", true, false)
	assert_string_contains(status.text, "Trade complete! +7g")
	assert_eq(status.get_theme_color("font_color"), UiTheme.GREEN, "success is green")
	strip.call("_say_success", "Took 2 lots")
	assert_eq(status.get_theme_color("font_color"), UiTheme.GREEN, "took-lots is a success")
	strip.call("_say", "No lot could be taken")
	assert_eq(status.get_theme_color("font_color"), UiTheme.RED, "errors stay red")
	assert_ne(status.get_theme_color("font_color"), UiTheme.GREEN)


func test_sell_ratio_changes_the_sparkline_colour_and_trend() -> void:
	var top: Control = preload("res://scripts/ui/top_bar.gd").new()
	add_child_autofree(top)
	await wait_process_frames(1)
	Game.player_town().stock["wood"] = 400.0
	top.call("_open_sell", "wood")
	var slider: HSlider = top.find_child("SellRatio", true, false)
	var arrow: PriceTrendIcon = top.find_child("SellArrow", true, false)
	var indicator: Label = top.find_child("SellIndicator", true, false)
	assert_eq(arrow.ratio, 3)
	assert_eq(arrow.color, UiTheme.AMBER, "3:1 is amber")
	slider.value = 1.0
	assert_eq(arrow.ratio, 1)
	assert_eq(arrow.color, UiTheme.GREEN, "1:1 is green")
	assert_true(arrow.is_rising(), "dear means the trend rises")
	assert_string_contains(indicator.text, "dear")
	slider.value = 5.0
	assert_eq(arrow.ratio, 5)
	assert_eq(arrow.color, UiTheme.RED, "5:1 is red")
	assert_true(arrow.is_falling(), "cheap means the trend falls")
	assert_string_contains(indicator.text, "cheap")
	# Colour interpolates through the range, not just the three stops.
	assert_ne(PriceTrendIcon.color_for_ratio(2.0), UiTheme.GREEN)
	assert_ne(PriceTrendIcon.color_for_ratio(4.0), UiTheme.RED)

	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	top.call("_unhandled_input", esc)
	assert_false((top.get("_sell_pop") as PanelContainer).visible, "Esc closes the popover")


func test_buy_at_market_uses_the_cheapest_ask_and_spends_its_gold() -> void:
	for id: String in Game.town_order:
		var town: Town = Game.town(id)
		for r: String in Defs.RESOURCE_IDS:
			town.stock[r] = 0.0
	var player: Town = Game.player_town()
	player.stock["gold"] = 100
	var baron: Town = Game.town("baron")
	baron.stock["wood"] = 300.0
	Game.set_ask("baron", "wood", 5)
	var top: Control = preload("res://scripts/ui/top_bar.gd").new()
	add_child_autofree(top)
	await wait_process_frames(1)
	top.call("_open_buy")
	var rows: Dictionary = top.get("_buy_rows")
	var market: Button = rows["wood"]["market"]
	assert_string_contains(market.text, "Buy at market")
	assert_string_contains(market.text, "5:1")
	(rows["wood"]["amount"] as SpinBox).value = 10.0
	market.pressed.emit()
	Game.trade_roads.deliver_all()
	assert_eq(int(player.stock["wood"]), 10, "one click buys the amount at the best ask")
	assert_eq(Treasury.gold(player), 98, "10 units at 5:1 costs ceil(10/5) = 2g")
	assert_eq(int(baron.stock["wood"]), 290)
	assert_eq(Treasury.gold(baron), 2)
	var status: Label = top.find_child("BuyStatus", true, false)
	assert_string_contains(status.text, "Bought 10 wood for 2g")
	assert_eq(status.get_theme_color("font_color"), UiTheme.GREEN)

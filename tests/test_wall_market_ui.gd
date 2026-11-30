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


func test_sell_popover_lists_the_selected_amount_at_the_chosen_price() -> void:
	var top: Control = preload("res://scripts/ui/top_bar.gd").new()
	add_child_autofree(top)
	await wait_process_frames(1)
	var town: Town = Game.player_town()
	town.set_level("market", 1)
	town.stock["wood"] = 400.0
	var initial: Dictionary = Game.ask_of(town.id, "wood")
	var bar_size: Vector2 = top.size
	top.call("_open_sell", "wood")
	await wait_process_frames(2)
	var popover: PanelContainer = top.find_child("SellPopover", true, false)
	var lower: Button = popover.find_child("LowerSellRatio", true, false)
	var raise: Button = popover.find_child("RaiseSellRatio", true, false)
	var price: Label = popover.find_child("SellPrice", true, false)
	var amount: SpinBox = popover.find_child("SellAmount", true, false)
	assert_eq(top.size, bar_size)
	assert_between(popover.size.x, 220.0, 260.0)
	assert_gt(popover.get_global_rect().position.y, top.get_global_rect().end.y)
	assert_eq(price.text, "3:1")
	for i: int in 6:
		lower.pressed.emit()
	assert_eq(price.text, "1:1")
	assert_true(lower.disabled)
	for i: int in 6:
		raise.pressed.emit()
	assert_eq(price.text, "5:1")
	assert_true(raise.disabled)
	var surplus: int = int(amount.max_value)
	for share: int in [25, 50, 100]:
		var quick: Button = popover.find_child("QuickSell%d" % share, true, false)
		quick.pressed.emit()
		assert_eq(int(amount.value), floori(surplus * share / 100.0))
	assert_eq(Game.ask_of(town.id, "wood"), initial, "editing is local until Sell")
	amount.value = 34
	(popover.find_child("Sell", true, false) as Button).pressed.emit()
	var ask: Dictionary = Game.ask_of(town.id, "wood")
	assert_eq(int(ask["ratio"]), 5)
	assert_eq(int(ask["reserve"]), 366)
	assert_eq(int(ask["available"]), 34)
	assert_eq(town.stock["wood"], 400.0, "listing creates a standing ask")
	assert_false(popover.visible)


func test_sell_popover_requires_a_market_and_dismisses_on_click_outside_or_escape() -> void:
	var top: Control = preload("res://scripts/ui/top_bar.gd").new()
	add_child_autofree(top)
	await wait_process_frames(1)
	var town: Town = Game.player_town()
	town.set_level("market", 0)
	var popover: PanelContainer = top.find_child("SellPopover", true, false)
	var controls: Control = popover.find_child("SellControls", true, false)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	for resource: String in OrderBook.RESOURCES:
		top.call("_open_sell", resource)
		assert_true(popover.visible)
		assert_false(controls.is_visible_in_tree())
		assert_eq((popover.get_child(0) as Label).text, "Build a Market to trade")
		top.call("_input", esc)
		assert_false(popover.visible)
	top.call("_open_sell", "grain")
	town.set_level("market", 1)
	top.call("_refresh_sell_pop")
	assert_true(controls.is_visible_in_tree())
	assert_eq((controls.get_child(0) as Label).text, "Grain")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(4, 400)
	top.call("_input", click)
	assert_false(popover.visible)


func test_campaign_market_lock_keeps_resource_popovers_closed() -> void:
	for mission: Dictionary in Campaign.missions():
		if not (mission["features"] as Array).has("market"):
			Game.campaign.mission_id = mission["id"]
			break
	assert_false(Game.campaign.allows("market"))
	var top: Control = preload("res://scripts/ui/top_bar.gd").new()
	add_child_autofree(top)
	top.call("_open_sell", "grain")
	top.call("_open_buy")
	assert_false((top.find_child("SellPopover", true, false) as Control).visible)
	assert_false((top.find_child("BuyPopover", true, false) as Control).visible)
	Game.campaign.mission_id = ""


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
	var bar_size: Vector2 = top.size
	top.call("_open_buy")
	await wait_process_frames(2)
	var popover: Control = top.find_child("BuyPopover", true, false)
	assert_eq(top.size, bar_size)
	assert_gt(popover.get_global_rect().position.y, top.get_global_rect().end.y)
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

extends GutTest
## Phase C match UI wiring: top bar, command panel (portrait / grid /
## minimap), selection from map clicks, modal tabs, no legacy nodes.


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	Game.new_game(3)



func after_each() -> void:
	MapGen.set_forts_enabled(false)

func _main() -> Node3D:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	return main


func test_main_scene_builds_world_and_ui() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var world: Node3D = main.get_node("World")
	for id: String in ["player", "baron", "warlord", "merchant", "fort_west", "fort_east", "exchange"]:
		assert_true(world.sites.has(id), id)
	assert_eq(world.site_at(Game.roads.position_of("baron") + Vector3(3, 0, 3)), "baron")
	assert_eq(world.site_at(Vector3(0, 0, 60)), "")
	var ui: Control = main.get_node("UI/MatchUI")
	assert_not_null(ui.get_node("TopBar"))
	assert_not_null(ui.get_node("CommandPanel/Zones/Portrait"))
	assert_not_null(ui.get_node("CommandPanel/Zones/Actions/Grid"))
	assert_not_null(ui.get_node("CommandPanel/Zones/MinimapZone/Minimap"))
	assert_not_null(ui.queue_chips)
	assert_not_null(ui.toasts)
	assert_not_null(ui.modal.trade_board)
	assert_not_null(ui.get_node("PlaceTradePanel"))


func test_no_legacy_ui_nodes() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	for n: String in ["HUD", "TownPanel", "SiteInfo", "EventLog", "SendArmyDialog", "ArmyPanel", "ArmyCommand",
			"RosterRail", "CommandBar", "Radial", "DiplomacyButton"]:
		assert_null(main.get_node("UI").find_child(n, false, false), "%s removed" % n)
	for f: String in ["hud", "town_panel", "site_info", "send_army_dialog", "army_panel", "event_log", "army_command"]:
		assert_false(FileAccess.file_exists("res://scripts/ui/%s.gd" % f), "%s.gd removed" % f)


func test_clicks_select_and_fill_the_panel() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	Game.ai_enabled = false
	var ui: Control = main.ui
	var site: Node3D = main.world.sites["player"]
	var TownVisual: GDScript = preload("res://scripts/world/town_visual.gd")
	var pt: Town = Game.player_town()
	# Empty inside plot 0 -> plot selection with Build.
	var local: Vector3 = TownVisual.plot_pos(pt, 0)
	var sel: Dictionary = main.selection_at(site.to_global(local))
	assert_eq(sel["kind"], "plot")
	assert_eq(sel["target"], "plot:0")
	ui.select(sel)
	assert_true(ui.buttons.has("build"))
	# A Military on that plot -> building with Upgrade and Train.
	pt.set_level("military", 1)
	sel = main.selection_at(site.to_global(local))
	assert_eq(sel["kind"], "building")
	ui.select(sel)
	assert_true(ui.buttons.has("upgrade"))
	assert_true(ui.buttons.has("train"))
	assert_true(ui.buttons.has("demolish"))
	assert_string_contains(ui._portrait_title.text, "Military")
	# Outside plot -> plot on the field ring.
	var out: int = pt.outside_plots()[3]
	assert_eq(main.selection_at(site.to_global(TownVisual.plot_pos(pt, out)))["target"], Town.plot_target(out))
	# Centre -> own town.
	assert_eq(main.selection_at(Game.roads.position_of("player") + Vector3(0, 0, 0.5))["kind"], "own_town")
	# Rival town.
	ui.select(main.selection_at(Game.roads.position_of("baron")))
	assert_eq(ui.selection["kind"], "enemy_town")
	for id: String in ["raid", "capture", "alliance", "trade", "gift", "intel"]:
		assert_true(ui.buttons.has(id), id)
	# Esc deselects back to the capital summary.
	assert_true(ui.handle_key(KEY_ESCAPE))
	assert_eq(ui.selection["kind"], "none")
	assert_string_contains(ui._portrait_sub.text, "capital")
	Game.paused = false


func test_upgrade_button_queues_build_in_one_click() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var ui: Control = main.ui
	var pt: Town = Game.player_town()
	for r: String in Defs.RESOURCE_IDS:
		pt.stock[r] = 5000.0
	pt.set_level("town_hall", 2)
	pt.set_level("woodcutter", 1)
	pt.set_level("quarry", 1)
	pt.set_level("farm", 1)
	pt.set_level("iron_mine", 1)
	pt.set_level("market", 1)
	ui.select(ActionCatalog.sel_building("player", Town.plot_target(pt.plots_of("woodcutter")[0])))
	var b: ActionButton = ui.buttons["upgrade"]
	assert_false(b.disabled)
	assert_string_contains(b.tooltip_text, "(U)")
	b.pressed.emit()
	assert_eq(Game.player_town().queue.size(), 1)
	assert_true(Game.request_upgrade("player", Town.plot_target(pt.plots_of("farm")[0])))
	assert_true(Game.request_upgrade("player", Town.plot_target(pt.plots_of("iron_mine")[0])))
	assert_true(Game.request_upgrade("player", "market"))
	ui.refresh()
	ui.select(ActionCatalog.sel_building("player", Town.plot_target(pt.plots_of("quarry")[0])))
	assert_true((ui.buttons["upgrade"] as ActionButton).disabled)
	assert_string_starts_with((ui.buttons["upgrade"] as ActionButton).tooltip_text, "Build queue full")
	# Queue chip with a cancel x.
	var chips: HBoxContainer = ui.queue_chips
	chips.refresh()
	assert_eq(chips.get_child_count(), 4)
	(chips.get_child(0).get_node("Row/Cancel") as Button).pressed.emit()
	assert_eq(Game.player_town().queue.size(), 3, "x cancels the build")
	Game.paused = false


func test_train_modal_trains_and_cancels() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var ui: Control = main.ui
	Game.player_town().set_level("military", 1)
	# Training lives on the Military, not the town centre (#144).
	ui.select(ActionCatalog.sel_building("player", Town.plot_target(Game.player_town().plots_of("military")[0])))
	(ui.buttons["train"] as ActionButton).pressed.emit()
	assert_true(ui.modal.visible)
	assert_eq(ui.modal.current(), "train")
	var tab: MilitaryTab = ui.modal.train_tab
	var row: Dictionary = tab._unit_rows["footman"]
	tab.refresh()
	assert_eq((row["button"] as Button).text, "Train")
	var coins: int = Sfx.coins
	(row["button"] as Button).pressed.emit()
	assert_eq(Sfx.coins, coins + 1, "queuing recruits plays one clink")
	assert_eq(Military.queue_of(Game.player_town(), "military").size(), 1)
	assert_eq(int(Military.queue_of(Game.player_town(), "military")[0]["total"]), 1, "click trains 1")
	assert_eq(MilitaryTab.batch_size(true, false, 9), 5, "Shift = 5")
	assert_eq(MilitaryTab.batch_size(false, true, 9), 9, "Ctrl = max")
	assert_gt(tab.max_affordable("footman"), 0)
	assert_string_starts_with((tab._unit_rows["skilled_bowman"]["button"] as Button).tooltip_text, "Needs Military 2")
	(tab._queue_rows["military"][0]["cancel"] as Button).pressed.emit()
	assert_eq(Military.queue_of(Game.player_town(), "military").size(), 0)
	assert_true(ui.handle_key(KEY_ESCAPE), "Esc closes the modal")
	await wait_for_signal(ui.modal.visibility_changed, 0.5)
	assert_false(ui.modal.visible)
	Game.paused = false


func test_enemy_town_raid_via_picker_three_clicks() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	Game.ai_enabled = false
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_site("baron"))
	(ui.buttons["raid"] as ActionButton).pressed.emit()
	assert_true(ui.picker.visible, "Raid opens the army picker")
	assert_eq(ui.picker.options.size(), 1, "the garrison")
	var a: Army = ui.picker.confirm()
	assert_not_null(a)
	assert_false(ui.picker.visible)
	assert_eq(a.order, Army.Order.RAID)
	var layer: Node3D = main.get_node("Armies")
	layer.sync()
	assert_true(layer.visuals.has(a.id))
	Game.paused = false


func test_place_trade_is_visible_from_the_start_and_esc_closes_it() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_none())
	assert_true(ui.buttons.has("place_trade"), "Place Trade is in the start command grid")
	assert_true((ui.buttons["place_trade"] as ActionButton).disabled, "no Market: Place Trade is blocked")
	assert_string_contains(ActionCatalog.disabled_reason(ui.selection, "place_trade"), "Build a Market")
	Game.player_town().set_level("market", 1)
	ui.refresh()
	assert_false((ui.buttons["place_trade"] as ActionButton).disabled, "Market L1 unlocks Place Trade")
	(ui.buttons["place_trade"] as ActionButton).pressed.emit()
	assert_true(ui.place_trade_panel.visible, "the right-side panel opens")
	assert_false(ui.modal.trade_board.is_visible_in_tree(), "the Market remains closed from a shortcut")
	var place_button: Button = ui.place_trade_panel.find_child("PlaceButton", true, false)
	assert_not_null(place_button, "the panel has its Place Trade button")
	place_button.pressed.emit()
	assert_eq(Game.trade_offers_of("player").size(), 1, "the panel posts the offer")
	var offer: Dictionary = Game.trade_offers_of("player")[0]
	assert_gt(int(offer["lots_total"]), 0)
	assert_true(ui.handle_key(KEY_ESCAPE), "Esc closes Place Trade")
	assert_false(ui.place_trade_panel.visible)
	assert_false(ui.modal.trade_board.is_visible_in_tree(), "the HUD has no list of offers")
	ui.open_modal("trade")
	ui.modal.trade_board.call("refresh")
	assert_not_null(ui.modal.trade_board.find_child("Offer%d" % int(offer["id"]), true, false), "offer tile appears")
	Game.paused = false


func test_market_offer_form_returns_to_the_board() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var ui: Control = main.ui
	Game.player_town().set_level("market", 1)
	ui.open_modal("trade")
	await wait_process_frames(1)
	var place: Button = ui.modal.trade_board.find_child("Place", true, false)
	assert_true(place.is_visible_in_tree())
	place.pressed.emit()
	assert_true(ui.place_trade_panel.visible, "the Market opens the offer form")
	await wait_for_signal(ui.modal.visibility_changed, 0.5)
	assert_false(ui.modal.visible)
	assert_true(ui.handle_key(KEY_ESCAPE))
	assert_true(ui.modal.trade_board.is_visible_in_tree(), "Esc returns to the offers")
	Game.paused = false


func test_market_offer_click_buys_one_lot() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var ui: Control = main.ui
	Game.town("merchant").set_level("market", 1)
	Game.player_town().set_level("market", 1)
	Game.town("merchant").stock["wood"] = 100.0
	Game.player_town().stock["stone"] = 100.0
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	ui.open_modal("trade")
	ui.modal.trade_board.call("refresh")
	await wait_process_frames(1)
	var tile: Button = ui.modal.trade_board.find_child("Offer%d" % int(offer["id"]), true, false)
	assert_not_null(tile, "the AI offer has a strip tile")
	var p: Town = Game.player_town()
	var wood_before: float = float(p.stock["wood"])
	var stone_before: float = float(p.stock["stone"])
	var chimes: int = Sfx.trades
	tile.pressed.emit()
	assert_eq(int(offer["lots_left"]), 5, "the new card is locked")
	await wait_seconds(TradeCardMotion.LOCK_TIME + 0.08)
	tile.pressed.emit()
	assert_almost_eq(float(p.stock["wood"]), wood_before + float(offer["give_per_lot"]), 0.001)
	assert_almost_eq(float(p.stock["stone"]), stone_before - float(offer["want_per_lot"]), 0.001, "resource-for-resource")
	assert_eq(int(offer["lots_left"]), 4, "one lot ticked off")
	assert_eq(Sfx.trades, chimes + 1, "trade chime")
	var leaving: TradeCardMotion = tile.get_parent()
	var next: TradeOfferCard = ui.modal.trade_board._tiles[int(offer["id"])]
	assert_ne(next.button, tile, "the next lot has a fresh card")
	assert_true(leaving._deal_flash.visible, "the accepted card flashes before closing")
	next.button.pressed.emit()
	assert_eq(int(offer["lots_left"]), 4, "an immediate second click cannot buy the next lot")
	await wait_seconds(TradeCardMotion.CLOSE_TIME + TradeCardMotion.DEAL_TIME + 0.07)
	assert_false(is_instance_valid(leaving), "the accepted card is freed after it closes")
	Game.paused = false

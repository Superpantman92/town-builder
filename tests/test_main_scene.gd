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
	assert_not_null(ui.modal.market)
	assert_null(ui.get_node_or_null("PlaceTradePanel"), "Place Trade is gone (issue #232)")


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


func test_trade_button_opens_the_one_market_screen() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_none())
	assert_true(ui.buttons.has("trade"), "Trade is in the start command grid")
	assert_false(ui.buttons.has("place_trade"), "no separate Place Trade button")
	assert_false(ui.buttons.has("bank"), "no separate Bank button")
	(ui.buttons["trade"] as ActionButton).pressed.emit()
	assert_true(ui.modal.market.is_visible_in_tree(), "Trade opens the Market")
	assert_eq(ui.modal.current(), "trade")
	assert_true(ui.handle_key(KEY_ESCAPE) or not ui.modal.visible)
	Game.paused = false


func test_resource_chip_click_opens_the_market() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var ui: Control = main.ui
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	ui.top_bar.call("_chip_input", press, "wood")
	assert_true(ui.modal.market.is_visible_in_tree(), "a chip click opens the Market")
	assert_null(ui.top_bar.find_child("SellPopover", true, false), "the old sell popover is gone")


func test_lord_trade_offer_is_one_line_with_accept_and_decline() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	Game.town("merchant").set_level("market", 1)
	Game.player_town().set_level("market", 1)
	Game.town("merchant").stock["wood"] = 100.0
	Game.player_town().stock["stone"] = 100.0
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	var feed: LordFeed = main.find_child("LordFeed", true, false)
	assert_not_null(feed)
	feed.refresh()
	assert_true(feed.deal_row.visible, "the lord offer shows as one line")
	var text: Label = feed.deal_row.find_child("DealText", true, false)
	assert_false(text.text.contains("\n"), "a single line")
	assert_string_contains(text.text, "wood")
	var p: Town = Game.player_town()
	var wood_before: float = float(p.stock["wood"])
	(feed.deal_row.find_child("DealAccept", true, false) as Button).pressed.emit()
	assert_almost_eq(float(p.stock["wood"]), wood_before + float(offer["give_per_lot"]), 0.001, "Accept takes one lot")
	assert_false(feed.deal_row.visible, "an answered offer leaves the line")
	Game.town("baron").set_level("market", 1)
	Game.town("baron").stock["iron"] = 100.0
	var second: Dictionary = Game.place_trade_offer("baron", "iron", "stone", Vector2i(1, 1), 5.0)
	assert_false(second.is_empty())
	feed.refresh()
	assert_true(feed.deal_row.visible)
	(feed.deal_row.find_child("DealDecline", true, false) as Button).pressed.emit()
	assert_false(feed.deal_row.visible, "Decline dismisses it")
	Game.paused = false

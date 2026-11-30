extends GutTest
## Phase D visual redesign (docs/ref/ui_mockup_v1.png): layout hooks, the
## Build | Info window and its gold card buttons, the alert banner headline,
## and the trade board Place / dismiss.


func before_each() -> void:
	Game.new_game(3)


func _main() -> Node3D:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	return main


func test_layout_hooks() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var ui: Control = main.ui
	assert_false(ui.modal.trade_board.is_visible_in_tree())
	assert_true(ui.modal.is_ancestor_of(ui.modal.trade_board))
	assert_false(ui.build_button.get_global_rect().intersects(main.arc_hud.get_global_rect()))
	assert_not_null(ui.get_node("CommandPanel/Zones/Portrait/TownCard"), "bottom-left town card")
	assert_not_null(ui.get_node("CommandPanel/Zones/Portrait/QueueBar"), "queue bar under the card")
	var frame: Control = ui.get_node("CommandPanel/Zones/MinimapZone/Frame")
	var viewport_frame: Control = ui.get_node("ViewportFrame")
	assert_eq(frame.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(viewport_frame.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(frame.get_global_rect(), ui.minimap.get_global_rect())
	assert_eq(viewport_frame.get_global_rect(), ui.get_viewport_rect())
	var crest: TextureRect = ui.find_child("Crest", true, false)
	assert_not_null(crest.texture, "crest is an SVG icon, not a glyph")
	for n: String in ["ArmiesButton", "DiplomacyButton", "LogButton", "MenuButton"]:
		var b: Button = ui.top_bar.find_child(n, true, false)
		assert_eq(b.theme_type_variation, "TextLink", n + " is a text link")
	for s: int in [1, 2, 4]:
		assert_not_null(ui.top_bar.find_child("Speed%d" % s, true, false))
	var plots: Label = ui.top_bar.find_child("Plots", true, false)
	assert_not_null(plots, "plots counter in the top bar")
	ui.top_bar.call("refresh")
	assert_eq(plots.text, "Plots 0/8")
	ui.select(ActionCatalog.sel_site("player"))
	assert_eq(ui.grid.get_child_count(), 3, "town centre: Build Population, Upgrade and Bank (#144, #141)")
	assert_eq(ui.grid.columns, 5, "two rows of five")


func test_queue_bar_shows_training() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var ui: Control = main.ui
	ui.refresh()
	assert_eq(ui._queue_text.text, "Queue empty")
	Game.player_town().queue.append({"target": "wall", "building": "wall", "to_level": 1, "time_left": 10.0, "time_total": 20.0})
	ui.refresh()
	assert_string_contains(ui._queue_text.text, "Wall")
	assert_almost_eq(ui._queue_progress.value, 0.5, 0.01)
	Game.paused = false


func test_build_window_tabs_and_cards() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_site("player"))
	assert_false(ui.buttons.has("build"), "the town centre no longer has a Build button (issue #139)")
	# The town overview stays as the Build tab's fallback view.
	ui.open_modal("build")
	assert_true(ui.modal.visible)
	var tabs: TabContainer = ui.modal.tabs
	for i: int in tabs.get_tab_count():
		var id: String = ui.modal.TABS[i]
		assert_eq(tabs.is_tab_hidden(i), not (id in ["build", "info"]), "Build | Info only: " + id)
	assert_eq(ui.modal._title.text, "BUILD")
	var th: Dictionary = ui.modal.build_tab._rows["town_hall"]
	assert_eq((th["title"] as Label).text, "Town Hall")
	assert_eq((th["badge"] as Label).text, "L1")
	assert_true((th["cost"] as Control).visible)
	var b: Button = th["button"]
	assert_eq(b.theme_type_variation, "GoldButton")
	# A blocked card keeps a short action label and explains the reason on hover.
	var blocked: int = 0
	for target: String in ui.modal.build_tab._rows:
		var bb: Button = ui.modal.build_tab._rows[target]["button"]
		if bb.disabled:
			blocked += 1
			assert_true(bb.text in ["Upgrade", "Upgrade Wall", "Build", "Build here", "Repair"], target + " keeps its action label")
			assert_string_contains(bb.tooltip_text, "\n", target + " has a detailed tooltip")
	assert_gt(blocked, 0, "some cards are locked at the start")
	assert_true(ui.modal.build_tab._rows.has("plot:0"), "every plot has a card")
	Game.player_town().set_level("military", 1)
	ui.select(ActionCatalog.sel_building("player", Town.plot_target(Game.player_town().plots_of("military")[0])))
	ui.press("train")
	assert_false(tabs.is_tab_hidden(1), "Train shows when opened with E")
	assert_true(tabs.is_tab_hidden(0), "Build hides then")
	Game.paused = false


func test_banner_headline_and_buttons() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var banner: Node = main.find_child("WarningBanner", true, false)
	assert_not_null(banner)
	assert_not_null(banner.get("title"), "headline label")
	for k: String in ["outskirts", "walls", "road"]:
		assert_not_null(banner.find_child("Respond_" + k, true, false), k)


func test_tab_fade_updates_the_active_action_and_reopening_interrupts_close() -> void:
	var main: Node3D = _main()
	Game.paused = true
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_building("player", Town.plot_target(Game.player_town().free_plot())))
	ui.open_modal("build")
	var build: ActionButton = ui.buttons["build"]
	var info: ActionButton = ui.buttons["info"]
	assert_true(build.has_theme_stylebox_override("normal"))
	var tabs: TabContainer = ui.modal.tabs
	tabs.current_tab = ui.modal.TABS.find("info")
	var page: Control = tabs.get_current_tab_control()
	assert_eq(page.modulate.a, 0.0, "the incoming tab begins its fade")
	assert_false(build.has_theme_stylebox_override("normal"))
	assert_true(info.has_theme_stylebox_override("normal"))

	ui.modal.close()
	assert_true(UiMotion.is_closing(ui.modal))
	ui.open_modal("build")
	await wait_seconds(UiMotion.FADE_TIME + 0.1)
	assert_true(ui.modal.visible, "the interrupted close leaves the reopened modal visible")
	assert_eq(ui.modal.modulate.a, 1.0)
	assert_true(build.has_theme_stylebox_override("normal"))
	Game.paused = false


func test_parallel_training_progress_reuses_visible_bars() -> void:
	var main: Node3D = _main()
	Game.paused = true
	Game.ai_enabled = false
	Game.player_town().set_level("military", 1)
	var ui: Control = main.ui
	ui.open_modal("train")
	var tab: MilitaryTab = ui.modal.train_tab
	assert_true(tab.train("footman", 2))
	Game.step(1.0)
	tab.refresh()
	var queue: HBoxContainer = tab._queue_rows["military"][0]["bars"]
	assert_eq(queue.get_child_count(), 2, "each training unit has a parallel progress bar")
	var slot: Control = queue.get_child(0)
	var bar: ProgressBar = slot.get_child(0)
	var first_progress: float = bar.value
	Game.step(1.0)
	tab.refresh()
	assert_same(queue.get_child(0), slot)
	assert_same(slot.get_child(0), bar)
	assert_eq(bar.value, first_progress, "the visible bar eases from its previous value")
	await wait_seconds(UiMotion.PROGRESS_TIME + 0.1)
	assert_gt(bar.value, first_progress)
	assert_true(Game.cancel_training(Game.PLAYER_TOWN, "military", 0))
	tab.refresh()
	var row: Control = tab._queue_rows["military"][0]["box"]
	assert_true(UiMotion.is_closing(row))
	await wait_for_signal(row.visibility_changed, 0.5)
	assert_false(row.visible)
	Game.paused = false


func test_trade_board_place_and_dismiss() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var ui: Control = main.ui
	var strip: Control = ui.modal.trade_board
	Game.player_town().set_level("market", 1)
	Game.town("merchant").set_level("market", 1)
	ui.open_modal("trade")
	(strip.find_child("Place", true, false) as Button).pressed.emit()
	assert_true(ui.place_trade_panel.visible, "Place opens the Place Trade panel")
	ui.close_place_trade()
	Game.town("merchant").stock["wood"] = 100.0
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(1, 1), 5.0)
	strip.call("refresh")
	await wait_process_frames(1)
	var tile: Button = strip.find_child("Offer%d" % int(offer["id"]), true, false)
	assert_not_null(tile)
	assert_eq((tile.find_child("Get", true, false) as Label).text, "Get 1 wood")
	var shown: int = int((strip.find_child("Count", true, false) as Label).text)
	var live: int = Game.trade_offers.size()
	assert_gte(shown, 1, "the guild and rival offers are on the board")
	await wait_seconds(TradeCardMotion.LOCK_TIME + 0.08)
	(tile.find_child("Dismiss", true, false) as Button).pressed.emit()
	assert_eq(Game.trade_offers.size(), live, "a rival offer stays on the market")
	assert_eq(int((strip.find_child("Count", true, false) as Label).text), shown - 1, "but leaves your board")
	Game.player_town().stock["wood"] = 100.0
	var mine: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(1, 1), 5.0)
	strip.call("refresh")
	await wait_process_frames(1)
	var own: Button = strip.find_child("Offer%d" % int(mine["id"]), true, false)
	assert_eq((own.find_child("Bonus", true, false) as Label).visible, TradeBoard.bonus_gold(mine, Game.player_town().level("market")) > 0, "seller bonus shown only when non-zero")
	await wait_seconds(TradeCardMotion.LOCK_TIME + 0.08)
	(own.find_child("Dismiss", true, false) as Button).pressed.emit()
	assert_true(Game.trade_offer(int(mine["id"])).is_empty(), "dismiss withdraws your own offer")
	Game.paused = false


func test_tutorial_covers_the_one_army_and_the_real_banner_buttons() -> void:
	const Tutorial := preload("res://scripts/ui/tutorial.gd")
	var parts: PackedStringArray = []
	for step: Dictionary in Tutorial.STEPS:
		parts.append(Tutorial.step_text(step))
	var text: String = "\n".join(parts)
	var army_key: String = OS.get_keycode_string(Keybinds.code_for("select_army", KEY_SPACE))
	assert_string_contains(text, "Press " + army_key, "selecting the army uses the current shortcut")
	assert_string_contains(text, "Military", "training at the Military is taught")
	assert_string_contains(text, "Military Intelligence", "splitting unlocks later")
	assert_false(text.contains("Click your town, press New Army"), "no town-centre New Army step")
	assert_string_contains(text, "Defend Walls", "matches the warning banner button")
	assert_false(text.contains("Hold at town"), "no non-existent button name")


func test_toasts_wait_while_hidden_by_a_modal() -> void:
	Game.paused = true
	var toasts: Control = preload("res://scripts/ui/toasts.gd").new()
	add_child_autofree(toasts)
	await wait_process_frames(1)
	toasts.call("push", "Training complete")
	toasts.visible = false
	toasts.call("_process", 10.0)
	assert_eq(toasts.get_child_count(), 1, "hidden toasts do not age away")
	toasts.visible = true
	toasts.call("_process", 6.0)
	assert_eq(toasts.get_child_count(), 0, "they resume their normal lifetime")


func test_plot_opens_the_build_grid_with_reasons() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = true
	var ui: Control = main.ui
	var t: Town = Game.player_town()
	var plot: int = t.outside_plots()[0]
	ui.select(ActionCatalog.sel_building("player", Town.plot_target(plot)))
	assert_eq(ui.selection["kind"], "plot")
	ui.press("build")
	assert_true(ui.modal.visible)
	var tab: BuildTab = ui.modal.build_tab
	assert_eq(tab.plot_index, plot)
	assert_true(tab._rows.has("woodcutter"), "the outside grid lists raw production")
	assert_false(tab._rows.has("town_hall"), "no plot for the Town Hall")
	assert_false(tab._rows.has("military"), "military buildings are inside only")
	assert_false(tab._rows.has("sawmill"), "economic buildings are inside only")
	assert_string_contains(tab._header.text, "Plots 0/8")
	assert_eq((tab._rows["woodcutter"]["button"] as Button).text, "Build")
	for b: String in ["sawmill", "market", "military", "embassy", "storehouse", "siege_workshop"]:
		assert_false(tab._rows.has(b), "%s goes inside the walls: not offered outside" % b)
	for b: String in ["quarry", "iron_mine", "farm"]:
		assert_true(tab._rows.has(b), b)
	assert_string_contains(tab._header.text, "Outside the walls")
	assert_string_contains(tab._header.tooltip_text, "Can be raided")
	var coins: int = Sfx.coins
	(tab._rows["woodcutter"]["button"] as Button).pressed.emit()
	assert_eq(Sfx.coins, coins + 1, "queuing construction plays one clink")
	assert_eq(t.plots[plot]["building"], "woodcutter", "one click builds on that plot")
	assert_eq(tab.plot_index, -1, "back to the town overview")
	for b: String in ["quarry", "farm", "iron_mine", "military", "sawmill", "stonemason", "mill"]:
		t.set_level(b, 1)
	tab.show_plot(t.free_plot(true))
	assert_string_starts_with((tab._rows["storehouse"]["button"] as Button).tooltip_text, "Plots 8/8")
	assert_false(tab._rows.has("woodcutter"), "production goes outside: not offered inside")
	assert_string_starts_with((tab._rows["siege_workshop"]["button"] as Button).tooltip_text, "Plots 8/8")
	Game.paused = false


func test_toasts_stay_on_one_line_and_cap_the_stack() -> void:
	var toasts: VBoxContainer = preload("res://scripts/ui/toasts.gd").new()
	add_child_autofree(toasts)
	toasts.size.x = 180.0
	for i: int in 7:
		toasts.push("Build finished\n%s" % "More detail. ".repeat(i + 1))
	await wait_process_frames(2)
	assert_eq(toasts.get_child_count(), 4)
	assert_eq(toasts.size.x, 180.0)
	for panel: PanelContainer in toasts.get_children():
		var label: Label = panel.get_child(0)
		assert_eq(label.get_line_count(), 1)
		assert_false(label.text.contains("\n"))
		assert_eq(label.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_IGNORE)

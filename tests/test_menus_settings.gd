extends GutTest
## Phase C-b: settings (persisted, UI scale 80-150%), main menu + New Game,
## pause menu and the Esc chain, icons, fonts, sounds, site labels, fort
## gates and the stress auto-start.

const MainMenu := preload("res://scripts/ui/main_menu.gd")
const StressTest := preload("res://scripts/world/stress_test.gd")
const TEST_CFG := "user://test_settings.cfg"

var _saved: Array = []


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	_saved = [Settings.path, Settings.volume, Settings.ui_scale, Settings.edge_scroll, Settings.show_hotkeys, Settings.muted, Settings.reduce_motion]
	Settings.path = TEST_CFG
	Game.new_game(3, "normal", 3)
	Game.paused = true


func after_each() -> void:
	MapGen.set_forts_enabled(false)
	Settings.volume = _saved[1]
	Settings.ui_scale = _saved[2]
	Settings.edge_scroll = _saved[3]
	Settings.show_hotkeys = _saved[4]
	Settings.muted = _saved[5]
	Settings.reduce_motion = _saved[6]
	Settings.apply()
	Settings.path = _saved[0]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	Game.ai_count = 3
	Game.paused = false
	Game.match_over = false


func _main() -> Node3D:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	return main


func test_settings_persist_and_clamp() -> void:
	Settings.set_option("ui_scale", 1.5)
	assert_almost_eq(get_tree().root.content_scale_factor, 1.5, 0.001, "UI scale drives the root content scale")
	Settings.set_option("ui_scale", 3.0)
	assert_almost_eq(Settings.ui_scale, 1.5, 0.001, "max 150%")
	Settings.set_option("ui_scale", 0.2)
	assert_almost_eq(Settings.ui_scale, 0.8, 0.001, "min 80%")
	assert_almost_eq(get_tree().root.content_scale_factor, 0.8, 0.001)
	Settings.set_option("volume", 0.25)
	Settings.set_option("edge_scroll", false)
	Settings.set_option("show_hotkeys", false)
	Settings.set_option("reduce_motion", true)
	assert_true(FileAccess.file_exists(TEST_CFG), "saved to the cfg")
	Settings.volume = 1.0
	Settings.ui_scale = 1.0
	Settings.edge_scroll = true
	Settings.show_hotkeys = true
	Settings.reduce_motion = false
	Settings.load_settings()
	assert_almost_eq(Settings.volume, 0.25, 0.001)
	assert_almost_eq(Settings.ui_scale, 0.8, 0.001)
	assert_false(Settings.edge_scroll)
	assert_false(Settings.show_hotkeys)
	assert_true(Settings.reduce_motion)


func test_settings_reach_the_match() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Settings.set_option("edge_scroll", false)
	assert_false(main.camera_rig.edge_pan, "edge scroll off stops edge panning")
	Settings.set_option("edge_scroll", true)
	assert_true(main.camera_rig.edge_pan)
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_site("player"))
	var b: ActionButton = ui.buttons["upgrade"]
	Settings.set_option("show_hotkeys", false)
	assert_false(b._key.visible, "hotkey pill hidden")
	assert_true(b.tooltip_text.contains("(U)") or b.bbcode.contains("U"), "tooltip still shows the key")
	Settings.set_option("show_hotkeys", true)
	assert_true(b._key.visible)


func test_volume_zero_and_mute_route_through_master_and_persist() -> void:
	var bus: int = AudioServer.get_bus_index("Master")
	Settings.set_option("muted", false)
	Settings.set_option("volume", 0.0)
	assert_true(AudioServer.is_bus_mute(bus), "the zero volume setting silences the Master bus")
	Settings.volume = 0.8
	Settings.load_settings()
	assert_eq(Settings.volume, 0.0, "zero volume persists")
	Settings.set_option("volume", 0.25)
	assert_false(AudioServer.is_bus_mute(bus))
	var panel: ScreenPanel = preload("res://scripts/ui/settings_panel.gd").new()
	add_child_autofree(panel)
	panel.mute_check.button_pressed = true
	assert_true(AudioServer.is_bus_mute(bus), "the visible Mute control silences Master")
	assert_almost_eq(panel.volume_slider.value, 0.25, 0.001)
	Settings.muted = false
	Settings.load_settings()
	Settings.apply()
	assert_true(Settings.muted, "explicit mute persists")
	assert_true(AudioServer.is_bus_mute(bus))
	for player: AudioStreamPlayer in Sfx.get_children():
		assert_eq(player.bus, Settings.SFX_BUS, "every cue routes through the SFX bus")
		assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index(player.bus)), &"Master",
			"the SFX bus sends into the muted Master bus")
	Settings.set_option("muted", false)
	assert_false(AudioServer.is_bus_mute(bus))
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), linear_to_db(0.25), 0.01)


func test_legacy_audio_settings_load_unmuted() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", 0.5)
	assert_eq(cfg.save(TEST_CFG), OK)
	Settings.muted = true
	Settings.reduce_motion = true
	Settings.load_settings()
	assert_false(Settings.muted)
	assert_false(Settings.reduce_motion)
	assert_eq(Settings.volume, 0.5)


## Nothing spills off-screen or overlaps at 80%, 100% and 150% UI scale.
func test_ui_scale_layouts_fit() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var ui: Control = main.ui
	for sc: float in [0.8, 1.0, 1.5]:
		Settings.set_option("ui_scale", sc)
		ui.select(ActionCatalog.sel_site("player"))
		ui.open_modal("build")
		await wait_process_frames(3)
		var view := Rect2(Vector2.ZERO, ui.get_viewport_rect().size)
		assert_true(view.encloses(ui.modal.get_global_rect()), "modal fits at %d%%" % roundi(sc * 100))
		var top: Rect2 = ui.top_bar.get_global_rect()
		var panel: Rect2 = ui.panel.get_global_rect()
		assert_true(top.end.y <= panel.position.y, "top bar above the command panel")
		var menu_b: Control = ui.top_bar.find_child("MenuButton", true, false)
		var speed3: Control = ui.top_bar.find_child("Speed4", true, false)
		assert_true(menu_b.get_global_rect().end.x <= view.end.x + 1.0, "top bar Menu button on screen at %d%%" % roundi(sc * 100))
		assert_true(speed3.get_global_rect().end.x <= menu_b.get_global_rect().position.x, "speed and menus don't overlap")
		var portrait: Rect2 = ui.panel.get_node("Zones/Portrait").get_global_rect()
		var grid: Rect2 = ui.grid.get_global_rect()
		var mini: Rect2 = ui.minimap.get_global_rect()
		assert_true(portrait.end.x <= grid.position.x + 0.5, "portrait | grid at %d%%" % roundi(sc * 100))
		assert_true(grid.end.x <= mini.position.x + 0.5, "grid | minimap at %d%%" % roundi(sc * 100))
		assert_true(view.encloses(grid), "grid on screen")
		ui.back_out()
		ui.menu_popup.call("open")
		await wait_process_frames(2)
		var col: Control = ui.menu_popup.get("column")
		assert_true(view.encloses(col.get_global_rect()), "pause menu fits at %d%%" % roundi(sc * 100))
		ui.menu_popup.call("close")


func test_pause_menu_and_esc_chain() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	Game.paused = false
	var ui: Control = main.ui
	ui.select(ActionCatalog.sel_site("baron"))
	main.back_out()
	assert_eq(ui.selection["kind"], "none", "Esc deselects first")
	assert_false(ui.menu_popup.visible)
	main.back_out()
	assert_true(ui.menu_popup.visible, "Esc at the end of the chain opens the pause menu")
	assert_true(Game.paused, "the pause menu pauses")
	for n: String in ["Resume", "SettingsButton", "HowToPlayButton", "Restart", "QuitToMenu"]:
		assert_not_null(ui.menu_popup.find_child(n, true, false), n)
	assert_true(ui.handle_key(KEY_A), "game keys are swallowed while paused in the menu")
	(ui.menu_popup.find_child("SettingsButton", true, false) as Button).pressed.emit()
	var settings: ScreenPanel = ui.menu_popup.get("settings")
	assert_true(settings.visible)
	assert_true(ui.handle_key(KEY_ESCAPE), "Esc closes Settings")
	await wait_for_signal(settings.closed, 0.5)
	assert_true(ui.menu_popup.visible)
	assert_false(settings.visible)
	assert_true(ui.handle_key(KEY_ESCAPE), "Esc resumes")
	await wait_for_signal(ui.menu_popup.visibility_changed, 0.5)
	assert_false(ui.menu_popup.visible)
	assert_false(Game.paused, "resume restores the earlier pause state")


func test_title_town_news_and_reduced_motion() -> void:
	Settings.reduce_motion = false
	var title: Node3D = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	add_child_autofree(title)
	var clock: float = Game.clock
	var town: Town = Game.player_town()
	var start: Vector3 = title.backdrop.camera.position
	title.backdrop._process(1.0)
	assert_ne(start, title.backdrop.camera.position, "the backdrop moves")
	Settings.reduce_motion = true
	var still: Vector3 = title.backdrop.camera.position
	title.backdrop._process(1.0)
	assert_eq(still, title.backdrop.camera.position)
	assert_eq(Game.clock, clock)
	assert_same(Game.player_town(), town)
	var news: PanelContainer = title.find_child("WhatsNew", true, false)
	assert_eq(news.get_child(0).get_child_count(), 7, "heading and six features")
	title.load_button.pressed.emit()
	assert_true(title.load_panel.visible, "Load opens the slot list even without a save")
	assert_false(news.is_visible_in_tree(), "title content hides when a panel opens")


func test_main_menu_new_game_options() -> void:
	var menu: Node3D = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	add_child_autofree(menu)
	await wait_process_frames(1)
	for n: String in ["NewGame", "HowToPlayButton", "SettingsButton", "CreditsButton", "Quit"]:
		var b: Button = menu.find_child(n, true, false)
		assert_not_null(b, n)
		assert_eq(b.custom_minimum_size, Vector2(280, 56), "%s is a 280x56 menu button" % n)
	(menu.find_child("NewGame", true, false) as Button).pressed.emit()
	var ng: ScreenPanel = menu.new_game
	assert_true(ng.visible)
	assert_false(menu.ui.get_node("Front").visible, "buttons hide behind the open screen")
	assert_eq(ng.chosen_seed(), -1, "blank seed = random")
	ng.seed_edit.text = "42"
	assert_eq(ng.chosen_seed(), 42)
	ng.ai_count.select(0)
	assert_eq(ng.chosen_ai_count(), 1)
	ng.difficulty.select(2)
	assert_eq(menu.difficulty(), "hard")
	ng.close()
	await wait_for_signal(ng.closed, 0.5)
	assert_true(menu.ui.get_node("Front").visible)
	for p: String in ["how_to_play", "settings", "credits"]:
		var panel: ScreenPanel = menu.get(p)
		panel.open()
		await wait_process_frames(1)
		assert_true(Rect2(Vector2.ZERO, panel.get_viewport_rect().size).encloses(panel.get_global_rect()), p + " fits")
		panel.close()


func test_ai_count_and_seed() -> void:
	Game.new_game(11, "easy", 1)
	assert_eq(Game.ai.size(), 1, "one active rival")
	assert_eq(Game.match_seed, 11)
	Game.new_game(-1, "normal", 3)
	assert_eq(Game.ai.size(), 3)
	assert_gte(Game.match_seed, 0, "a random seed is recorded for Restart")


func test_stress_auto_start_only_once() -> void:
	assert_false(StressTest.requested(), "no ?stress=1 / --stress in the test run")
	var was: bool = StressTest.consumed
	StressTest.consumed = true
	assert_false(StressTest.should_auto_start())
	StressTest.consumed = was


func test_every_action_and_resource_has_an_svg_icon() -> void:
	for id: String in ActionCatalog.ACTIONS:
		assert_not_null(UiTheme.icon(id), id)
		var b := ActionButton.new(id)
		assert_not_null(b._icon.texture, id + " button shows its icon")
		b.free()
	for r: String in ["wood", "stone", "iron", "grain", "gold", "pop"]:
		assert_not_null(UiTheme.icon(r), r)


func test_fonts_bundled_with_licences() -> void:
	for f: String in ["Cinzel", "Inter"]:
		assert_true(ResourceLoader.exists("res://assets/fonts/%s.ttf" % f), f)
		assert_true(FileAccess.file_exists("res://assets/fonts/%s-OFL.txt" % f), f + " licence")
	assert_true(UiTheme.font(true) is FontVariation, "Cinzel headings")
	assert_true(UiTheme.get_theme().default_font is FontVariation, "Inter body")


func test_button_sounds() -> void:
	var b := Button.new()
	add_child_autofree(b)
	var before: int = Sfx.clicks
	b.pressed.emit()
	assert_eq(Sfx.clicks, before + 1, "soft click on press")
	var before_hover: int = Sfx.hovers
	b.mouse_entered.emit()
	assert_eq(Sfx.hovers, before_hover + 1, "soft hover cue on an enabled button")
	b.disabled = true
	b.mouse_entered.emit()
	assert_eq(Sfx.hovers, before_hover + 1, "disabled buttons are quiet on hover")
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	var t: int = Sfx.thunks
	b.gui_input.emit(e)
	assert_eq(Sfx.thunks, t + 1, "dull thunk on a disabled press")
	assert_gt(Sfx.click_stream.data.size(), 0)
	var before_trade: int = Sfx.trades
	Sfx.trade()
	assert_eq(Sfx.trades, before_trade + 1, "trade chime hook")
	assert_gt(Sfx.trade_stream.data.size(), 0)
	for stream: AudioStreamWAV in [Sfx.hover_stream, Sfx.confirm_stream, Sfx.error_stream,
			Sfx.build_placed_stream, Sfx.unit_trained_stream]:
		assert_gt(stream.data.size(), 0, "the new cue has a generated WAV")


func test_build_training_and_trade_sounds_follow_results() -> void:
	var main: Node3D = _main()
	Game.ai_enabled = false
	Game.paused = true
	var ui: Control = main.ui
	var town: Town = Game.player_town()
	var plot: int = town.outside_plots()[0]
	var errors: int = Sfx.errors
	var builds: int = Sfx.builds_placed
	var recruits: int = Sfx.units_trained
	var confirms: int = Sfx.confirms
	ui.select(ActionCatalog.sel_building(town.id, Town.plot_target(plot)))
	ui.open_modal("build")
	var build: BuildTab = ui.modal.build_tab
	build._on_pressed("embassy")
	assert_eq(Sfx.errors, errors + 1, "a rejected build (inside-only, Town Hall 2) plays the error cue")
	assert_eq(Sfx.builds_placed, builds)
	build._on_pressed("woodcutter")
	assert_eq(Sfx.builds_placed, builds + 1, "starting construction plays the placement cue")
	assert_eq(Sfx.confirms, confirms)
	ui.open_modal("train")
	var train_tab: MilitaryTab = ui.modal.train_tab
	assert_false(train_tab.train("footman", 1))
	assert_eq(Sfx.errors, errors + 2, "a rejected train request plays the error cue")
	town.set_level("military", 1)
	assert_true(train_tab.train("footman", 1))
	assert_eq(Sfx.confirms, confirms + 1, "the accepted recruit order is confirmed")
	assert_eq(Sfx.units_trained, recruits)
	Game.step(maxf(Town.level_time("woodcutter", 1), Military.unit_train_time(town, "footman")) + 1.0)
	assert_eq(Sfx.confirms, confirms + 2, "finishing construction plays the confirm cue")
	assert_eq(Sfx.units_trained, recruits + 1, "the trained cue waits for the recruit to finish")
	assert_true(Game.request_build("merchant", Game.town("merchant").free_plot_for("woodcutter"), "woodcutter"))
	assert_eq(Sfx.builds_placed, builds + 1, "rival construction is quiet")

	var trades: int = Sfx.trades
	# Trading needs a Market (Market v1): open one on both sides.
	Game.town("merchant").set_level("market", 1)
	Game.town("baron").set_level("market", 1)
	town.set_level("market", 1)
	Game.town("merchant").stock["wood"] = 100.0
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	assert_true(Game.take_trade_lot(int(offer["id"])))
	assert_eq(Sfx.trades, trades + 1, "a completed trade with the player plays one chime")
	assert_true(Game.take_trade_lot(int(offer["id"]), "baron"))
	assert_eq(Sfx.trades, trades + 1, "rival-only trades are quiet")


func test_keybind_list_covers_every_key() -> void:
	var rows: Array = Keybinds.rows()
	var keys: Array = rows.map(func(r: Array) -> String: return String(r[0]))
	assert_has(keys, "P")
	for id: String in ActionCatalog.ACTIONS:
		assert_has(keys, ActionCatalog.key_label(id), id)


func test_site_labels_fade_when_zoomed_in() -> void:
	assert_almost_eq(SiteLabel.alpha_for(40.0), 0.0, 0.001, "hidden when zoomed into a town")
	assert_almost_eq(SiteLabel.alpha_for(200.0), 1.0, 0.001, "full on the strategic map")
	var main: Node3D = _main()
	await wait_process_frames(1)
	var label: SiteLabel = main.get_node("World").sites["player"].find_child("NameLabel", true, false)
	assert_not_null(label)
	assert_true(label.fixed_size, "constant on-screen size")
	main.camera_rig.distance = main.camera_rig.min_distance
	main.camera_rig.call("_apply")
	await wait_process_frames(2)
	assert_lt(label.modulate.a, 0.5, "fades out when zoomed in")


func test_fort_gate_breaks_on_breach() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var fort: Node3D = main.get_node("World").sites["fort_west"]
	assert_not_null(fort.get_node_or_null("Gate"))
	Game.site("fort_west").breach = "gate"
	Game.walls_changed.emit("fort_west")
	await wait_process_frames(1)
	assert_not_null(fort.get_node_or_null("GateBroken"), "broken gate model on a breach")
	assert_null(fort.get_node_or_null("Gate"))
	Game.site("fort_west").breach = ""
	Game.walls_changed.emit("fort_west")
	await wait_process_frames(1)
	assert_not_null(fort.get_node_or_null("Gate"), "repaired gate after the siege")


func test_site_labels_hide_while_a_modal_or_the_pause_menu_is_open() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	main.camera_rig.distance = main.camera_rig.max_distance
	main.camera_rig.call("_apply")
	var label: SiteLabel = main.get_node("World").sites["player"].find_child("NameLabel", true, false)
	await wait_process_frames(2)
	assert_true(label.visible, "visible on the strategic map")
	var ui: Node = main.ui
	ui.open_modal("build")
	await wait_process_frames(2)
	assert_false(label.visible, "hidden behind a modal")
	ui.modal.hide()
	await wait_process_frames(2)
	assert_true(label.visible, "back once the modal closes")
	ui.menu_popup.show()
	await wait_process_frames(2)
	assert_false(label.visible, "hidden behind the pause menu")
	ui.menu_popup.hide()
	await wait_process_frames(2)
	assert_true(label.visible)


func test_stress_camera_starts_on_the_battle() -> void:
	Game.stress_test = true
	var was: bool = StressTest.consumed
	var main: Node3D = _main()
	await wait_process_frames(2)
	StressTest.consumed = was
	var st: Node = main.get_node_or_null("StressTest")
	assert_not_null(st, "stress test started")
	var e: Engagement = st.engagement
	assert_not_null(e, "the siege exists at once")
	var cam: Vector3 = main.camera_rig.position
	var d: float = Vector2(cam.x, cam.z).distance_to(Vector2(e.center.x, e.center.z))
	assert_lt(d, 15.0, "camera centred on the battle, not the home town")
	assert_false(main.camera_rig.mouse_seen, "no edge-scroll drift before the pointer moves")
	st.queue_free()

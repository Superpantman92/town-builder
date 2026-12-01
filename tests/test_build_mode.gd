extends GutTest
## Issue #139: map-first build mode (HUD Build / Q -> camera frames the town,
## zone-coloured plot markers, hover tooltip, filtered grid, easy cancel).


func before_each() -> void:
	Game.new_game(7)
	Game.paused = true


func _main() -> Node3D:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	return main


func _inside_free(t: Town) -> int:
	return t.free_plot(true)


func _outside_free(t: Town) -> int:
	return t.free_plot(false)


func test_town_centre_no_longer_opens_the_overview() -> void:
	var own: Dictionary = ActionCatalog.sel_site(Game.PLAYER_TOWN)
	assert_eq(own["kind"], "own_town")
	assert_false(ActionCatalog.actions_for(own).has("build"), "no Build on the town centre")
	assert_eq(ActionCatalog.run(ActionCatalog.sel_none(), "build"), "build_mode", "Build enters build mode")
	var t: Town = Game.player_town()
	var plot: Dictionary = ActionCatalog.sel_building(t.id, Town.plot_target(_outside_free(t)))
	assert_eq(ActionCatalog.run(plot, "build"), "modal:build", "an empty plot opens its grid")


func test_hud_button_toggles_build_mode_with_sounds() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var ui: Control = main.ui
	var button: Button = ui.build_button
	var spot: Vector2 = button.get_global_rect().get_center()
	assert_eq(button.text, "Build")
	assert_false(button.button_pressed)
	var clicks: int = Sfx.clicks
	var modes: int = Sfx.build_modes
	_click(main.get_viewport(), spot)
	assert_true(ui.build_mode)
	assert_true(button.button_pressed)
	assert_eq(button.text, "Done")
	assert_null(ui.get_node_or_null("BuildBar"), "the town has no build banner")
	assert_false(ui.modal.visible, "no centred modal over the town")
	assert_eq(Sfx.clicks, clicks + 1, "the button plays its click")
	assert_eq(Sfx.build_modes, modes + 1, "entering plays a cue")
	var hl: Node3D = main.highlights
	assert_true(hl.active())
	var t: Town = Game.player_town()
	assert_eq(hl.markers.size(), t.plots.size(), "every free plot glows at the start")
	_click(main.get_viewport(), spot)
	assert_false(ui.build_mode)
	assert_false(button.button_pressed)
	assert_eq(button.text, "Build")
	assert_eq(Sfx.clicks, clicks + 2)
	assert_eq(Sfx.build_modes, modes + 2, "leaving plays a cue")
	assert_false(hl.active(), "highlights cleared")
	assert_eq(hl.markers.size(), 0)


func _click(viewport: Viewport, spot: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = spot
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		viewport.push_input(event, true)


func test_q_toggles_and_esc_cancels() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var ui: Control = main.ui
	# Q works from the town centre too, even though it has no Build button.
	ui.select(ActionCatalog.sel_site(Game.PLAYER_TOWN))
	assert_true(ui.handle_key(KEY_Q))
	assert_true(ui.build_mode)
	assert_true(ui.handle_key(KEY_Q))
	assert_false(ui.build_mode)
	ui.select(ActionCatalog.sel_none())
	assert_true(ui.handle_key(KEY_Q))
	assert_true(ui.build_mode)
	assert_true(ui.back_out(), "Esc leaves build mode")
	assert_false(ui.build_mode)
	assert_false(ui.build_button.button_pressed)
	assert_eq(ui.build_button.text, "Build")


func test_camera_frames_the_town_and_comes_back() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var ui: Control = main.ui
	var rig: Node3D = main.camera_rig
	rig.position = Vector3(60, 0, -60)
	var before: float = rig.distance
	ui.enter_build_mode()
	await wait_seconds(0.6)
	var home: Vector3 = Game.roads.position_of(Game.player_town_id())
	assert_almost_eq(rig.position.x, home.x, 0.5)
	assert_almost_eq(rig.position.z, home.z, 0.5)
	assert_almost_eq(rig.distance, ui.BUILD_MODE_DISTANCE, 0.5)
	ui.exit_build_mode()
	await wait_seconds(0.6)
	assert_almost_eq(rig.position.x, 60.0, 0.5, "restored")
	assert_almost_eq(rig.distance, before, 0.5)


func test_markers_distinguish_zones_and_the_cap() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var ui: Control = main.ui
	var t: Town = Game.player_town()
	ui.enter_build_mode()
	var hl: Node3D = main.highlights
	var i_in: int = _inside_free(t)
	var i_out: int = _outside_free(t)
	assert_true(hl.markers[i_in]["inside"])
	assert_false(hl.markers[i_out]["inside"])
	assert_ne((hl.markers[i_in]["mat"] as StandardMaterial3D).albedo_color.to_html(false),
		(hl.markers[i_out]["mat"] as StandardMaterial3D).albedo_color.to_html(false), "inside and outside look different")
	assert_eq(hl.markers[i_in]["state"], "open")
	# Fill to the cap: the rest lock and the taken plots lose their marker.
	for b: String in ["woodcutter", "quarry", "farm", "iron_mine", "military", "sawmill", "market", "stonemason"]:
		t.set_level(b, 1)
	hl.rebuild()
	assert_eq(hl.markers.size(), t.plots.size() - 8)
	for k: int in hl.markers:
		assert_eq(hl.markers[k]["state"], "locked")


func test_tooltip_explains_the_plot() -> void:
	var t: Town = Game.player_town()
	var tip_in: String = load("res://scripts/ui/match_ui.gd").plot_tip_text(t, _inside_free(t))
	assert_string_contains(tip_in, "Inside the walls")
	assert_string_contains(tip_in, "Safe until the town is captured")
	var tip_out: String = load("res://scripts/ui/match_ui.gd").plot_tip_text(t, _outside_free(t))
	assert_string_contains(tip_out, "Outside the walls")
	assert_string_contains(tip_out, "+25%")
	assert_string_contains(tip_out, "burn")
	t.set_level("farm", 2)
	var farm: int = t.plots_of("farm")[0]
	assert_string_contains(load("res://scripts/ui/match_ui.gd").plot_tip_text(t, farm), "Farm")
	for b: String in ["woodcutter", "quarry", "iron_mine", "military", "sawmill", "market", "stonemason"]:
		t.set_level(b, 1)
	assert_string_contains(load("res://scripts/ui/match_ui.gd").plot_tip_text(t, _outside_free(t)), "Locked")


func test_hover_shows_the_tooltip_only_in_build_mode() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var ui: Control = main.ui
	var t: Town = Game.player_town()
	ui.hover_plot(_inside_free(t), Vector2(300, 300))
	assert_false(ui.plot_tip.visible)
	ui.enter_build_mode()
	ui.hover_plot(_inside_free(t), Vector2(300, 300))
	assert_true(ui.plot_tip.visible)
	ui.hover_plot(-1, Vector2(300, 300))
	assert_false(ui.plot_tip.visible)


func test_picking_plots_opens_a_filtered_grid() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var ui: Control = main.ui
	var t: Town = Game.player_town()
	ui.enter_build_mode()
	var picks: int = Sfx.plot_picks
	assert_eq(ui.pick_plot(_outside_free(t)), "grid")
	assert_eq(Sfx.plot_picks, picks + 1)
	assert_true(ui.modal.visible)
	var tab: BuildTab = ui.modal.build_tab
	for b: String in tab._rows:
		assert_eq(str(Defs.building(b)["kind"]), "production", "outside grid lists only production: " + b)
	ui.back_out()
	assert_true(UiMotion.is_closing(ui.modal) or not ui.modal.visible)
	assert_true(ui.build_mode, "Esc closes the grid first, build mode stays")
	assert_eq(ui.pick_plot(_inside_free(t)), "grid")
	assert_false(tab._rows.has("woodcutter"))
	assert_true(tab._rows.has("military"))
	assert_true(tab._rows.has("sawmill"))


func test_placing_closes_the_grid_and_stays_in_build_mode() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var ui: Control = main.ui
	var t: Town = Game.player_town()
	ui.enter_build_mode()
	var plot: int = _outside_free(t)
	ui.pick_plot(plot)
	var tab: BuildTab = ui.modal.build_tab
	(tab._rows["woodcutter"]["button"] as Button).pressed.emit()
	assert_eq(t.plots[plot]["building"], "woodcutter")
	await wait_seconds(0.3)
	assert_false(ui.modal.visible, "the grid closes after a placement")
	assert_true(ui.build_mode, "keep placing")
	assert_false(main.highlights.markers.has(plot), "the taken plot stops glowing")


func test_map_clicks_in_build_mode() -> void:
	var main: Node3D = _main()
	await wait_process_frames(1)
	var ui: Control = main.ui
	var t: Town = Game.player_town()
	var site: Node3D = main.world.sites[t.id]
	var plot: int = _inside_free(t)
	var ground: Vector3 = site.to_global(load("res://scripts/world/town_visual.gd").plot_pos(t, plot))
	assert_eq(main.managed_plot_at(ground), plot)
	ui.enter_build_mode()
	main._build_mode_click(MOUSE_BUTTON_LEFT, ground)
	assert_true(ui.modal.visible, "a click on a plot opens its grid")
	ui.modal.close()
	main._build_mode_click(MOUSE_BUTTON_RIGHT, ground)
	assert_false(ui.build_mode, "right-click leaves build mode")

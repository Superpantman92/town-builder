extends GutTest

const SettingsScript := preload("res://scripts/core/settings.gd")
const MainMenu := preload("res://scenes/menu.tscn")
const Match := preload("res://scenes/main.tscn")
const Minimap := preload("res://scripts/ui/minimap.gd")
const TEST_CFG := "user://test_settings_accessibility.cfg"
const RESTORE_CFG := "user://test_settings_accessibility_restore.cfg"

var _original_path: String


func before_each() -> void:
	_original_path = Settings.path
	Settings.path = RESTORE_CFG
	Settings.save_settings()
	Settings.path = TEST_CFG


func after_each() -> void:
	Settings.path = RESTORE_CFG
	Settings.load_settings()
	Settings.apply()
	Settings.path = _original_path
	for file: String in [TEST_CFG, RESTORE_CFG]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	Game.paused = false


func test_graphics_audio_camera_and_accessibility_round_trip() -> void:
	var options := {
		"graphics_quality": Settings.GraphicsQuality.MEDIUM, "shadows": false,
		"particles": false, "scenery_density": 0.4, "render_scale": 0.7,
		"volume": 0.8, "music_volume": 0.45, "sfx_volume": 0.65, "ambience_volume": 0.25,
		"ui_scale": 1.15, "text_scale": 1.2, "high_contrast": true, "accessible_palette": true,
		"edge_scroll": false, "camera_speed": 1.75, "reduce_motion": true,
	}
	for key: String in options:
		Settings.set_option(key, options[key])
	var readback := SettingsScript.new()
	autofree(readback)
	readback.path = TEST_CFG
	readback.load_settings()
	assert_eq(readback.graphics_preset, Settings.GraphicsQuality.MEDIUM)
	assert_false(readback.shadows_enabled())
	assert_false(readback.particles_enabled())
	assert_almost_eq(readback.scenery_density(), 0.4, 0.001)
	assert_almost_eq(readback.render_scale(), 0.7, 0.001)
	assert_almost_eq(get_tree().root.scaling_3d_scale, 0.7, 0.001)
	for property: String in ["volume", "music_volume", "sfx_volume", "ambience_volume", "ui_scale", "text_scale", "camera_speed"]:
		assert_almost_eq(float(readback.get(property)), float(options[property]), 0.001, property)
	for property: String in ["high_contrast", "accessible_palette", "reduce_motion", "edge_scroll"]:
		assert_eq(readback.get(property), options[property], property)
	var bus: int = AudioServer.get_bus_index(Settings.AMBIENCE_BUS)
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), linear_to_db(0.25), 0.01)
	assert_eq(AudioServer.get_bus_send(bus), &"Master")
	Settings.set_option("graphics_quality", Settings.GraphicsQuality.HIGH)
	assert_true(Settings.shadows_enabled())
	assert_true(Settings.particles_enabled())
	assert_eq(Settings.scenery_density(), 1.0)
	assert_eq(Settings.render_scale(), 1.0)


func test_binding_conflicts_dispatch_and_round_trip() -> void:
	Settings.reset_bindings()
	assert_ne(Settings.rebind("toggle_pause", KEY_Q), "", "global actions conflict with selection actions")
	assert_ne(Settings.rebind("build", KEY_P), "", "selection actions conflict with global actions")
	assert_ne(Settings.rebind("build", KEY_TAB), "", "keyboard navigation stays available")
	assert_ne(Settings.rebind("back_out", KEY_F2), "", "Escape remains the back key")
	assert_eq(Keybinds.global_action(KEY_P), "toggle_pause")
	assert_eq(Settings.rebind("build", KEY_F2), "")
	assert_eq(Settings.rebind("toggle_pause", KEY_Q), "")
	assert_eq(Settings.rebind("build", KEY_P), "")
	assert_eq(Keybinds.global_action(KEY_Q), "toggle_pause")
	assert_eq(ActionCatalog.key_code("build"), KEY_P)
	assert_eq(ActionCatalog.key_label("build"), "P")
	assert_ne(Settings.rebind("speed_1", KEY_P), "", "conflicts use current assignments")
	Settings.bindings.clear()
	Settings.load_settings()
	assert_eq(Keybinds.global_action(KEY_Q), "toggle_pause", "swapped bindings both reload")
	assert_eq(ActionCatalog.key_code("build"), KEY_P)
	Settings.reset_bindings()
	assert_eq(Keybinds.global_action(KEY_P), "toggle_pause")
	assert_eq(ActionCatalog.key_code("build"), KEY_Q)


func test_palette_updates_existing_territory_draw_data_and_minimap_legend() -> void:
	Settings.set_option("accessible_palette", false)
	Game.new_game(198, "normal", 3)
	Game.paused = true
	var overlay := MapOverlay.new()
	add_child_autofree(overlay)
	var minimap := Minimap.new()
	add_child_autofree(minimap)
	var disc: MeshInstance3D = overlay.territories["baron"]
	var material: StandardMaterial3D = disc.material_override
	var old: Color = minimap.owner_color("baron")
	var old_route: Color = RoadStyle.color("pass")
	Settings.set_option("accessible_palette", true)
	var expected: Color = Palette.LORD_COLORS["baron"]
	assert_ne(old, expected)
	assert_eq(minimap.owner_color("baron"), expected)
	assert_eq(material.albedo_color, Color(expected, MapOverlay.territory_alpha()))
	assert_true(overlay.territory_cues["baron"].visible)
	assert_eq(overlay.territory_cues["baron"].get_meta("owner"), "baron")
	var entries: Array[Dictionary] = minimap.legend_entries()
	assert_true(entries.any(func(row: Dictionary) -> bool: return row.get("owner") == "baron" and row["color"] == expected))
	assert_ne(RoadStyle.color("pass"), old_route)
	assert_eq(RoadStyle.markings(Vector2.ZERO, Vector2.RIGHT * 40.0, "bridge").size(), 4, "parallel bridge rails")
	assert_gt(RoadStyle.markings(Vector2.ZERO, Vector2.RIGHT * 40.0, "pass").size(), 4, "long-short pass pattern")
	assert_true(overlay._route_marks.visible)
	Settings.set_option("accessible_palette", false)
	assert_eq(minimap.owner_color("baron"), old)
	assert_eq(material.albedo_color, Color(old, MapOverlay.territory_alpha()))
	assert_false(overlay.territory_cues["baron"].visible)
	assert_false(overlay._route_marks.visible)


func test_keyboard_focus_settings_tooltips_and_text_size() -> void:
	Settings.set_option("reduce_motion", true)
	Settings.set_option("text_scale", 1.0)
	var title: Node3D = MainMenu.instantiate()
	add_child_autofree(title)
	await wait_process_frames(1)
	var settings_button: Button = title.menu.get_node("SettingsButton")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	Settings._accessibility._input(tab)
	settings_button.grab_focus()
	await wait_process_frames(2)
	assert_true(Settings._accessibility._tip.visible, "focused button shows a tooltip without a pointer")
	assert_eq(Settings._accessibility._text.text, UiAccessibility.text_for(settings_button))
	settings_button.pressed.emit()
	var panel: ScreenPanel = title.settings
	assert_same(get_viewport().gui_get_focus_owner(), panel.graphics_menu)
	assert_true(panel.scroll.follow_focus)
	assert_eq(panel.volume_slider.focus_mode, Control.FOCUS_ALL)
	var base: int = panel.title_label.get_theme_font_size("font_size")
	Settings.set_option("text_scale", 1.25)
	await wait_process_frames(2)
	assert_eq(panel.title_label.get_theme_font_size("font_size"), roundi(base * 1.25))
	Settings.set_option("high_contrast", true)
	assert_eq(title.ui.theme.get_color("font_color", "Label"), Color.WHITE)
	panel.close()
	assert_same(get_viewport().gui_get_focus_owner(), settings_button, "focus returns to the opener")


func test_pause_settings_and_reduced_camera_motion() -> void:
	Game.new_game(198, "normal", 3)
	var main: Node3D = Match.instantiate()
	add_child_autofree(main)
	var pause: Control = main.ui.menu_popup
	pause.open()
	assert_same(get_viewport().gui_get_focus_owner(), pause.column.get_node("Resume"))
	var settings_button: Button = pause.column.get_node("SettingsButton")
	settings_button.grab_focus()
	settings_button.pressed.emit()
	assert_same(get_viewport().gui_get_focus_owner(), pause.settings.graphics_menu)
	Settings.set_option("reduce_motion", true)
	pause.back()
	assert_same(get_viewport().gui_get_focus_owner(), settings_button)
	var rig: CameraRig = main.camera_rig
	rig.glide(Vector3(20.0, 0.0, 30.0), 70.0)
	assert_null(rig._glide)
	assert_eq(rig.position, Vector3(20.0, 0.0, 30.0))
	assert_eq(rig.distance, 70.0)

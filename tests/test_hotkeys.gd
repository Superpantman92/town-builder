extends GutTest
## Every hotkey maps to exactly one action (docs 2.5, PHASE_C_ADDENDUM). H is
## Halt only and never centres the camera; letter keys never pan; P pauses;
## F focuses the selection; Diplomacy has no global key (it is a button).

const Main := preload("res://scripts/main.gd")
const CameraRig := preload("res://scripts/world/camera_rig.gd")


func test_each_hotkey_maps_to_exactly_one_action() -> void:
	var seen: Dictionary = {}
	for id: String in ActionCatalog.ACTIONS:
		var k: int = int(ActionCatalog.ACTIONS[id][2])
		assert_false(seen.has(k), "%s bound once (%s)" % [OS.get_keycode_string(k), id])
		seen[k] = "action:" + id
	for k: int in Main.HOTKEYS:
		assert_false(seen.has(k), "%s is not also a selection action" % OS.get_keycode_string(k))
		seen[k] = Main.HOTKEYS[k]
	for k: int in CameraRig.PAN_KEYS:
		assert_false(seen.has(k), "%s pans the camera and does nothing else" % OS.get_keycode_string(k))
		seen[k] = "pan"
	var actions: Dictionary = {}
	for k: int in seen:
		if seen[k] == "pan":
			continue
		assert_false(actions.has(seen[k]), "action %s has one key" % seen[k])
		actions[seen[k]] = k
	assert_eq(ActionCatalog.keys().size(), ActionCatalog.ACTIONS.size())


func test_required_keys() -> void:
	var keys: Dictionary = ActionCatalog.keys()
	for pair: Array in [[KEY_A, "attack"], [KEY_R, "raid"], [KEY_O, "defend_outskirts"], [KEY_W, "defend_walls"],
			[KEY_H, "halt"], [KEY_B, "return"], [KEY_X, "retreat"], [KEY_U, "upgrade"], [KEY_I, "info"],
			[KEY_C, "capture"], [KEY_L, "alliance"], [KEY_T, "trade"], [KEY_G, "gift"], [KEY_V, "intel"]]:
		assert_eq(keys.get(pair[0], ""), pair[1], OS.get_keycode_string(pair[0]))
	assert_false(Main.HOTKEYS.has(KEY_H), "H never centres the camera")
	assert_eq(Main.HOTKEYS[KEY_P], "toggle_pause", "P pauses")
	assert_eq(Main.HOTKEYS[KEY_F], "focus_selection")
	assert_eq(Main.HOTKEYS[KEY_SPACE], "select_army", "Space selects your army (#144)")
	assert_eq(Main.HOTKEYS[KEY_PERIOD], "focus_latest_battle", "the battle jump moved to Period")
	assert_false(Main.HOTKEYS.has(KEY_A), "Attack keeps A")
	assert_false(Main.HOTKEYS.values().has("toggle_diplomacy"), "Diplomacy is a button, not a P/G hotkey")


func test_no_two_buttons_in_one_grid_share_a_key() -> void:
	for kind: String in ActionCatalog.SETS:
		var keys: Dictionary = {}
		for id: String in ActionCatalog.SETS[kind]:
			var k: int = int(ActionCatalog.ACTIONS[id][2])
			assert_false(keys.has(k), "%s: %s" % [kind, id])
			keys[k] = id


func test_letter_keys_never_pan() -> void:
	for k: int in CameraRig.PAN_KEYS:
		assert_true(k in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT])


func test_home_resets_zoom_and_centres_the_capital() -> void:
	Game.new_game(3)
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	Game.ai_enabled = false
	assert_eq(Main.HOTKEYS.get(KEY_HOME, ""), "focus_home", "Home is documented and bound")
	var rig: Node3D = main.get_node("CameraRig")
	rig.call("focus", Vector3(50, 0, 50))
	rig.set("distance", 240.0)
	assert_true(main.run_hotkey(KEY_HOME))
	assert_almost_eq(float(rig.get("distance")), 110.0, 0.001, "default zoom restored")
	var home: Vector3 = Game.roads.position_of("player")
	assert_almost_eq((rig as Node3D).position.x, home.x, 0.001)
	assert_almost_eq((rig as Node3D).position.z, home.z, 0.001)


func test_h_without_selection_does_nothing_and_p_pauses() -> void:
	Game.new_game(3)
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	Game.ai_enabled = false
	var rig: Node3D = main.get_node("CameraRig")
	rig.call("focus", Vector3(50, 0, 50))
	var before: Vector3 = rig.position
	assert_false(main.ui.handle_key(KEY_H), "H does nothing without an army")
	assert_false(main.run_hotkey(KEY_H))
	assert_eq(rig.position, before)
	assert_true(main.run_hotkey(KEY_F))
	assert_ne(rig.position, before, "F centres on home")
	Game.paused = false
	assert_true(main.run_hotkey(KEY_P))
	assert_true(Game.paused, "P pauses")
	assert_true(main.run_hotkey(KEY_P))
	assert_false(Game.paused)
	Game.paused = true
	assert_true(main.run_hotkey(KEY_2))
	assert_false(Game.paused, "speed keys resume like the top-bar speed buttons")
	assert_almost_eq(Game.speed, 2.0, 0.001)
	Game.speed = 1.0
	Game.paused = false

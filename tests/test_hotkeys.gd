extends GutTest
## Every hotkey maps to exactly one action (docs 2.5). H is Halt only and
## never also centres the camera; F focuses the selection, T the town panel.

const Main := preload("res://scripts/main.gd")
const ArmyCommand := preload("res://scripts/ui/army_command.gd")


func test_each_hotkey_maps_to_exactly_one_action() -> void:
	var seen: Dictionary = {}
	for k: int in ArmyCommand.KEYS:
		assert_false(seen.has(k), "%s bound once" % OS.get_keycode_string(k))
		seen[k] = "order:%d" % int(ArmyCommand.KEYS[k])
	for k: int in Main.HOTKEYS:
		assert_false(seen.has(k), "%s is not also an army order" % OS.get_keycode_string(k))
		seen[k] = Main.HOTKEYS[k]
	var actions: Dictionary = {}
	for k: int in seen:
		assert_false(actions.has(seen[k]), "action %s has one key" % seen[k])
		actions[seen[k]] = k


func test_h_is_halt_only() -> void:
	assert_eq(int(ArmyCommand.KEYS[KEY_H]), Army.Order.HALT)
	assert_false(Main.HOTKEYS.has(KEY_H), "H never centres the camera")
	assert_eq(Main.HOTKEYS[KEY_F], "focus_selection")
	assert_eq(Main.HOTKEYS[KEY_SPACE], "focus_latest_battle")
	assert_eq(Main.HOTKEYS[KEY_T], "toggle_town_panel")


func test_h_without_selection_does_nothing() -> void:
	Game.new_game(3)
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	var rig: Node3D = main.get_node("CameraRig")
	rig.call("focus", Vector3(50, 0, 50))
	var before: Vector3 = rig.position
	assert_false(main.run_hotkey(KEY_H), "H is unbound outside the command bar")
	assert_eq(rig.position, before)
	assert_true(main.run_hotkey(KEY_F))
	assert_ne(rig.position, before, "F centres on home")
	Game.paused = false
	Game.ai_enabled = false

extends GutTest
## UX clarity: keyboard help, event log filters
## and de-duplication of repeated lines.

const Main := preload("res://scripts/main.gd")


func before_each() -> void:
	Game.new_game(5)
	Game.paused = true


func after_each() -> void:
	Game.paused = false


func test_overlay_groups_list_every_shortcut() -> void:
	var groups: Array = Keybinds.groups()
	var heads: Array[String] = []
	var text: String = ""
	for g: Array in groups:
		heads.append(String(g[0]))
		for r: Array in g[1]:
			text += "%s|%s\n" % [r[0], r[1]]
	for h: String in ["Anywhere", "Your town", "Your buildings", "Your army", "Rival town", "Camera and mouse"]:
		assert_has(heads, h)
	for id: String in ActionCatalog.ACTIONS:
		assert_string_contains(text, "%s: " % ActionCatalog.label(id), "%s listed" % id)
	for code: int in Main.HOTKEYS:
		assert_string_contains(text, OS.get_keycode_string(code) + "|", "%s listed" % OS.get_keycode_string(code))
	assert_eq(Main.HOTKEYS[KEY_F1], "toggle_hotkeys")


func test_f1_opens_shortcuts_and_question_mark_opens_the_encyclopedia() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.get_node("UI/MatchUI")
	assert_false(ui.hotkey_overlay.visible)
	assert_true(main.run_hotkey(KEY_F1))
	assert_true(ui.hotkey_overlay.visible, "F1 opens it")
	assert_true(ui.overlay_open(), "map clicks stay off while it is open")
	assert_true(ui.handle_key(KEY_ESCAPE))
	await wait_seconds(0.4)
	assert_false(ui.hotkey_overlay.visible, "Esc closes it")
	var ev := InputEventKey.new()
	ev.keycode = KEY_SLASH
	ev.shift_pressed = true
	ev.pressed = true
	main._unhandled_input(ev)
	assert_true(ui.menu_popup.encyclopedia.visible, "? opens the encyclopedia")
	assert_false(ui.hotkey_overlay.visible)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	get_viewport().push_input(escape)
	await wait_seconds(0.5)
	assert_false(ui.menu_popup.visible, "Escape closes the encyclopedia with search focused")
	assert_true(Game.paused, "A match that was already paused stays paused")


func test_log_categories() -> void:
	assert_eq(LogFilter.category("[01:00] Raid on Greywatch: 3 tiles burned"), "combat")
	assert_eq(LogFilter.category("[01:00] Training complete: 5 Footman"), "economy")
	assert_eq(LogFilter.category("[01:00] The Baron accepts your alliance"), "diplomacy")
	assert_eq(LogFilter.category("[01:00] Gift of 10 wood sent to the Baron"), "diplomacy")
	assert_eq(LogFilter.category("[01:00] Advisor report available"), "events")
	var lines: Array = ["[0:01] Raid on X", "[0:02] Research complete: Spy Network (intel L1)", "[0:03] Advisor report available"]
	assert_eq(LogFilter.filter(lines, "combat"), ["[0:01] Raid on X"] as Array[String])
	assert_eq(LogFilter.filter(lines, LogFilter.ALL).size(), 3)


func test_repeated_lines_merge_without_new_toasts() -> void:
	var seen: Array[int] = [0]
	var cb := func(_l: String) -> void: seen[0] += 1
	Game.event_logged.connect(cb)
	Game.events.clear()
	Game.log_event("No army yet: train units at the Military or Siege Workshop")
	Game.log_event("No army yet: train units at the Military or Siege Workshop")
	Game.log_event("No army yet: train units at the Military or Siege Workshop")
	assert_eq(Game.events.size(), 1, "one line")
	assert_string_contains(Game.events[-1], "(x3)")
	assert_eq(seen[0], 1, "one toast")
	Game.log_event("Something else")
	assert_eq(Game.events.size(), 2)
	Game.step(Game.LOG_MERGE_S + 1.0)
	Game.events.clear()
	Game.log_event("Something else")
	Game.log_event("Something else")
	Game.step(Game.LOG_MERGE_S + 1.0)
	Game.log_event("Something else")
	assert_eq(Game.events.size(), 2, "after the merge window a repeat is a new line")
	Game.event_logged.disconnect(cb)


func test_log_panel_filters() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.get_node("UI/MatchUI")
	Game.events.clear()
	Game.log_event("Raid on Greywatch")
	Game.log_event("The Baron accepts your alliance")
	assert_eq(ui.log_filters.get_child_count(), 5, "All + 4 categories")
	ui.set_log_category("diplomacy")
	assert_string_contains(ui._log_label.text, "alliance")
	assert_false(ui._log_label.text.contains("Raid"))
	ui.set_log_category("all")
	assert_string_contains(ui._log_label.text, "Raid")

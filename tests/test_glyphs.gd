extends GutTest
## Every non-ASCII character in a UI script or scene must exist in the
## bundled fonts (Inter body, Cinzel headings). The web build has no system
## fonts to fall back on, so a symbol outside them (U+2715 close, U+275A pause)
## renders as an empty box. Icons come from assets/icons/*.svg instead.

const SCAN_DIRS: Array[String] = ["res://scripts", "res://scenes"]


func _files(dir: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for sub: String in d.get_directories():
		_files(dir.path_join(sub), out)
	for f: String in d.get_files():
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			out.append(dir.path_join(f))


## "file:line U+XXXX" for every character missing from both bundled fonts.
static func missing_glyphs(paths: Array[String]) -> Array[String]:
	var inter: FontFile = load(UiTheme.BODY_FONT)
	var cinzel: FontFile = load(UiTheme.HEADING_FONT)
	var bad: Array[String] = []
	for p: String in paths:
		var lines: PackedStringArray = FileAccess.get_file_as_string(p).split("\n")
		for i: int in lines.size():
			var line: String = lines[i]
			for j: int in line.length():
				var c: int = line.unicode_at(j)
				if c < 128 or inter.has_char(c) or cinzel.has_char(c):
					continue
				bad.append("%s:%d U+%04X" % [p, i + 1, c])
	return bad


func test_scripts_and_scenes_only_use_bundled_font_glyphs() -> void:
	var paths: Array[String] = []
	for d: String in SCAN_DIRS:
		_files(d, paths)
	assert_gt(paths.size(), 20, "found the UI scripts")
	var bad: Array[String] = missing_glyphs(paths)
	assert_eq(bad, [] as Array[String], "characters outside Inter/Cinzel: use an SVG icon")


func test_checker_catches_a_box_glyph() -> void:
	var p := "user://glyph_probe.gd"
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string("b.text = \"%s\"\n" % String.chr(0x2715))
	f.close()
	assert_eq(missing_glyphs([p] as Array[String]).size(), 1, "U+2715 is not in the bundled fonts")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _buttons(n: Node, out: Array[Button]) -> void:
	if n is Button:
		out.append(n)
	for c: Node in n.get_children():
		_buttons(c, out)


func test_live_ui_buttons_use_bundled_glyphs() -> void:
	Game.new_game(3, "normal", 3)
	Game.paused = true
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	main.ui.open_modal("build")
	var inter: FontFile = load(UiTheme.BODY_FONT)
	var buttons: Array[Button] = []
	_buttons(main, buttons)
	assert_gt(buttons.size(), 10)
	for b: Button in buttons:
		for j: int in b.text.length():
			var c: int = b.text.unicode_at(j)
			assert_true(c < 128 or inter.has_char(c), "%s text '%s' has U+%04X" % [b.get_path(), b.text, c])
	var top: Node = main.find_child("PauseButton", true, false)
	assert_not_null(top)
	assert_eq((top as Button).text, "", "pause is an icon button")
	assert_not_null((top as Button).icon)
	Game.paused = false

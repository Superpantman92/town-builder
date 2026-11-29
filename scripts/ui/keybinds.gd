class_name Keybinds
extends RefCounted
## The keybind list shown in Settings and How to Play: global keys (main.gd
## HOTKEYS), selection action keys (ActionCatalog.ACTIONS) and camera input.
## Each key does exactly one thing (tests/test_hotkeys.gd).

const GLOBAL := {
	"focus_selection": "Centre on the selection (else home)",
	"focus_home": "Reset the zoom and centre on your capital",
	"select_army": "Select your army and centre on it (again: next army)",
	"focus_latest_battle": "Jump to the latest battle",
	"toggle_pause": "Pause / resume",
	"speed_1": "Speed 1x", "speed_2": "Speed 2x", "speed_3": "Speed 4x",
	"back_out": "Back: close pop-up, cancel target, deselect, then pause menu",
}
const CAMERA: Array = [
	["Arrows", "Pan the camera"], ["Screen edge", "Pan the camera (Settings: edge scroll)"],
	["Middle drag", "Pan the camera"], ["Wheel", "Zoom"],
	["Left click", "Select (fills the command panel)"], ["Right click", "Army shortcut: Attack a rival, Defend Walls at home, or Halt on a road"],
]


## [key label, what it does] rows: global, then actions, then camera / mouse.
static func rows() -> Array:
	var out: Array = []
	var hk: Dictionary = preload("res://scripts/main.gd").HOTKEYS
	for code: int in hk:
		out.append([OS.get_keycode_string(code), String(GLOBAL.get(hk[code], hk[code]))])
	for id: String in ActionCatalog.ACTIONS:
		out.append([ActionCatalog.key_label(id), "%s: %s" % [ActionCatalog.label(id), ActionCatalog.ACTIONS[id][3]]])
	out.append_array(CAMERA)
	return out


## A two-column grid of the rows, for Settings and How to Play.
static func build_grid() -> GridContainer:
	var g := GridContainer.new()
	g.name = "Keybinds"
	g.columns = 2
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 2)
	for r: Array in rows():
		var k := Label.new()
		k.text = String(r[0])
		k.add_theme_color_override("font_color", UiTheme.GOLD)
		k.add_theme_font_size_override("font_size", 13)
		g.add_child(k)
		var d := Label.new()
		d.text = String(r[1])
		d.add_theme_font_size_override("font_size", 13)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(d)
	return g

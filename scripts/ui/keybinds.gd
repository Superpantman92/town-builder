class_name Keybinds
extends RefCounted
## The keybind list shown in Settings and How to Play: global keys (main.gd
## HOTKEYS), selection action keys (ActionCatalog.ACTIONS) and camera input.
## Each key does exactly one thing (tests/test_hotkeys.gd).

const DEFAULT_GLOBAL := {
	KEY_F: "focus_selection", KEY_SPACE: "select_army", KEY_PERIOD: "focus_latest_battle", KEY_P: "toggle_pause",
	KEY_1: "speed_1", KEY_2: "speed_2", KEY_3: "speed_3", KEY_ESCAPE: "back_out",
	KEY_HOME: "focus_home", KEY_F1: "toggle_hotkeys",
}
const RESERVED := [KEY_NONE, KEY_ESCAPE, KEY_TAB, KEY_BACKTAB, KEY_ENTER, KEY_KP_ENTER,
	KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_QUESTION, KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]

const GLOBAL := {
	"focus_selection": "Centre on the selection (else home)",
	"focus_home": "Reset the zoom and centre on your capital",
	"select_army": "Select your army and centre on it (again: next army)",
	"focus_latest_battle": "Jump to the latest battle",
	"toggle_pause": "Pause / resume",
	"speed_1": "Speed 1x", "speed_2": "Speed 2x", "speed_3": "Speed 4x",
	"back_out": "Back: close pop-up, cancel target, deselect, then pause menu",
	"toggle_hotkeys": "Show / hide keyboard shortcuts",
}
## Issue #170: hotkey overlay groups, selection kind -> heading.
const CONTEXTS: Array = [
	["none", "Nothing selected"], ["own_town", "Your town"], ["building", "Your buildings"],
	["plot", "Empty plot"], ["enemy_town", "Rival town"], ["fort", "Fort"], ["exchange", "Lumbria Exchange"],
	["own_army", "Your army"], ["enemy_army", "Enemy army"],
]
const CAMERA: Array = [
	["Arrows", "Pan the camera"], ["Screen edge", "Pan the camera (Settings: edge scroll)"],
	["Middle drag", "Pan the camera"], ["Wheel", "Zoom"],
	["Left click", "Select (fills the command panel)"], ["Right click", "Army shortcut: Attack a rival, Defend Walls at home, or Halt on a road"],
]


static func defaults() -> Dictionary:
	var keys: Dictionary = {}
	for code: int in DEFAULT_GLOBAL:
		keys[DEFAULT_GLOBAL[code]] = code
	for action: String in ActionCatalog.ACTIONS:
		keys[action] = int(ActionCatalog.ACTIONS[action][2])
	return keys


static func binding_error(action: String, code: int, bindings: Dictionary, default_keys: Dictionary) -> String:
	if action == "back_out" or not default_keys.has(action):
		return "This shortcut is fixed."
	if code in RESERVED or (code & KEY_MODIFIER_MASK) != 0:
		return "%s is reserved for navigation or another shortcut." % OS.get_keycode_string(code)
	for other: String in default_keys:
		if other != action and int(bindings.get(other, default_keys[other])) == code:
			return "%s is already assigned to %s." % [OS.get_keycode_string(code), description(other)]
	return ""


static func description(action: String) -> String:
	if GLOBAL.has(action):
		return GLOBAL[action]
	return ActionCatalog.label(action)


static func code_for(action: String, fallback: int) -> int:
	return int(Settings.bindings.get(action, fallback))


static func global_action(code: int) -> String:
	for default_code: int in DEFAULT_GLOBAL:
		var action: String = DEFAULT_GLOBAL[default_code]
		if code_for(action, default_code) == code:
			return action
	return ""


## [key label, what it does] rows: global, then actions, then camera / mouse.
static func rows() -> Array:
	var out: Array = []
	var hk: Dictionary = DEFAULT_GLOBAL
	for code: int in hk:
		out.append([OS.get_keycode_string(code_for(hk[code], code)), description(hk[code])])
	for id: String in ActionCatalog.ACTIONS:
		out.append([ActionCatalog.key_label(id), "%s: %s" % [ActionCatalog.label(id), ActionCatalog.ACTIONS[id][3]]])
	out.append(["?", "Open the encyclopedia"])
	out.append_array(CAMERA)
	return out


## Issue #170: [heading, rows] groups for the keyboard shortcut overlay: global keys,
## then every selection context with the keys its grid shows, then camera.
static func groups() -> Array:
	var out: Array = []
	var hk: Dictionary = DEFAULT_GLOBAL
	var global: Array = []
	for code: int in hk:
		global.append([OS.get_keycode_string(code_for(hk[code], code)), description(hk[code])])
	global.append(["?", "Open the encyclopedia"])
	out.append(["Anywhere", global])
	for c: Array in CONTEXTS:
		var ids: Array[String] = []
		if String(c[0]) == "building":
			ids.assign(["upgrade", "info", "repair", "demolish"])
			for b: String in ActionCatalog.BUILDING_SPECIALS:
				for id: String in ActionCatalog.BUILDING_SPECIALS[b]:
					if not ids.has(id):
						ids.append(id)
		else:
			ids.assign(ActionCatalog.SETS.get(String(c[0]), []))
		if String(c[0]) == "none":
			# Q enters build mode from any selection.
			if not ids.has("build"):
				ids.append("build")
		var rows_c: Array = []
		for id: String in ids:
			rows_c.append([ActionCatalog.key_label(id), "%s: %s" % [ActionCatalog.label(id), ActionCatalog.ACTIONS[id][3]]])
		out.append([String(c[1]), rows_c])
	out.append(["Battle panel", [["Click a battle", "Open the live battle panel (also the minimap X or .)"],
		["Esc", "Close the battle panel"]]])
	out.append(["Camera and mouse", CAMERA])
	return out


## A two-column grid of the rows, for Settings and How to Play.
static func build_grid(p_rows: Array = []) -> GridContainer:
	if p_rows.is_empty():
		p_rows = rows()
	var g := GridContainer.new()
	g.name = "Keybinds"
	g.columns = 2
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 2)
	for r: Array in p_rows:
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

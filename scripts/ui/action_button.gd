class_name ActionButton
extends Button
## 64x64 action grid button (C4): flat SVG icon (assets/icons/), name underneath, hotkey letter
## bottom-right in a dark pill. Disabled = 40% opacity and greyscale, never
## hidden; the rich tooltip leads with the reason in red.

signal action_pressed(action_id: String)

var action_id: String = ""
var bbcode: String = ""
var _glyph: Label
var _icon: TextureRect
var _name: Label
var _key: Label
var _active: bool = false
var _selection: Dictionary = {}


func _init(p_action: String = "") -> void:
	action_id = p_action
	name = "Act_" + p_action
	var target: float = TouchMap.ACTION_TARGET if TouchMap.available() else UiTheme.BUTTON
	custom_minimum_size = Vector2(target, target)
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	_glyph = Label.new()
	_glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_glyph.offset_bottom = -12
	_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_glyph.add_theme_font_size_override("font_size", 28)
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glyph)
	_icon = TextureRect.new()
	_icon.name = "Icon"
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 14
	_icon.offset_right = -14
	_icon.offset_top = 6
	_icon.offset_bottom = -20
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_name = Label.new()
	_name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_name.offset_top = -18
	_name.offset_bottom = -3
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 10)
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)
	_key = Label.new()
	_key.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_key.offset_left = -22
	_key.offset_top = 2
	_key.offset_right = -2
	_key.offset_bottom = 16
	_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_key.add_theme_font_size_override("font_size", 11)
	_key.add_theme_color_override("font_color", UiTheme.GOLD)
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(0, 0, 0, 0.65)
	pill.set_corner_radius_all(6)
	_key.add_theme_stylebox_override("normal", pill)
	_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_key)
	pressed.connect(func() -> void: action_pressed.emit(action_id))
	_key.visible = Settings.show_hotkeys and not TouchMap.available()
	Settings.changed.connect(_refresh_shortcut)
	if p_action != "":
		_icon.texture = UiTheme.icon(p_action)
		# Flat SVG icon; the text glyph is only a fallback.
		_glyph.text = ActionCatalog.glyph(p_action) if _icon.texture == null else ""
		_name.text = "Add Citizen" if p_action == "build_population" else ActionCatalog.label(p_action)
		_key.text = ActionCatalog.key_label(p_action)


## Refreshes enabled state, active style and both tooltips for a selection.
func update_for(sel: Dictionary, panel_active: bool = false) -> void:
	var reason: String = ActionCatalog.disabled_reason(sel, action_id)
	disabled = reason != ""
	_selection = sel
	_refresh_shortcut()
	modulate = Color(1, 1, 1, 0.4) if disabled else Color.WHITE
	_glyph.modulate = Color(0.7, 0.7, 0.7) if disabled else UiTheme.TEXT
	# Disabled: greyscale-ish icon (C4).
	_icon.modulate = Color(0.55, 0.55, 0.55) if disabled else Color.WHITE
	var active: bool = panel_active or ActionCatalog.is_active(sel, action_id)
	if active != _active:
		_active = active
		if active:
			var gold: StyleBoxFlat = UiTheme.active_box()
			add_theme_stylebox_override("normal", gold)
			add_theme_stylebox_override("hover", gold)
			add_theme_stylebox_override("pressed", gold)
			UiMotion.select_button(self)
		else:
			remove_theme_stylebox_override("normal")
			remove_theme_stylebox_override("hover")
			remove_theme_stylebox_override("pressed")
	if action_id == "upgrade" and not disabled:
		_name.text = "Build" if ActionCatalog.title(sel, "upgrade").begins_with("Build") else "Upgrade"


func _refresh_shortcut() -> void:
	_key.visible = Settings.show_hotkeys and not TouchMap.available()
	if action_id.is_empty():
		return
	_key.text = ActionCatalog.key_label(action_id)
	if not _selection.is_empty():
		tooltip_text = ActionCatalog.tooltip_text(_selection, action_id)
		bbcode = ActionCatalog.tooltip_bbcode(_selection, action_id)


func _make_custom_tooltip(_for_text: String) -> Object:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.custom_minimum_size = Vector2(280, 0)
	rt.text = bbcode if bbcode != "" else tooltip_text
	return rt

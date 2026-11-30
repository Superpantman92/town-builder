class_name UiTheme
extends RefCounted
## The one Theme for the match UI (Phase D, docs/ref/ui_mockup_v1.png): dark
## translucent panels with a thin gold border, Cinzel gold headings, gold
## action buttons, 8 px radius, 8 px gap. Built in code and set on the UI
## root, so no node carries its own colour overrides.

const PANEL := Color(0.055, 0.06, 0.068, 0.86)
const FILL := Color("#1C1F24")
const BORDER := Color("#3C3B37")
## Thin gold panel border (the mockup's frame colour).
const FRAME := Color("#8C713C")
const HOVER := Color("#2A2C30")
const PRESSED := Color("#121417")
const GOLD := Color("#E2B54A")
## Gold button fill, its light rim and the dark text on it.
const GOLD_FILL := Color("#C9A04A")
const GOLD_LIGHT := Color("#F0D48A")
const GOLD_DARK := Color("#7A5A22")
const INK := Color("#1B1408")
const ALERT := Color(0.52, 0.09, 0.07, 0.9)
const TEXT := Color("#E8E6E1")
const RED := Color("#FF6B5E")
const AMBER := Color("#F0A830")
const GREEN := Color("#7BD88F")
const MUTED := Color("#A49C8C")
## Build-mode zone colours (map highlights, tooltips, the build grid header):
## warm gold inside the walls, field green outside.
const ZONE_INSIDE := Color("#F0C860")
const ZONE_OUTSIDE := Color("#8FD06A")
const ZONE_LOCKED := Color("#B0645A")
const RADIUS := 8
const GAP := 8
const CAPTION_TEXT := 11
const SMALL_TEXT := 13
const GOLD_TEXT := 17
const TOP_BAR_H := 40.0
const PANEL_H := 216.0
const BUTTON := 64.0
## Bottom-left town card width and the bottom-right minimap side.
const CARD_W := 270.0
const MINIMAP := 186.0

## Text fallback per resource when its SVG icon is missing. Every glyph used in
## the UI must exist in the bundled Inter / Cinzel fonts (see test_glyphs.gd).
const RESOURCE_GLYPHS := {"wood": "W", "stone": "S", "iron": "I", "grain": "G", "gold": "$", "pop": "P"}
## Owner banner shapes, distinct per team (colourblind-friendly).
const BANNER_SHAPES := {"player": "▲", "baron": "■", "warlord": "◆", "merchant": "●", "neutral": "▼"}

const BODY_FONT := "res://assets/fonts/Inter.ttf"
const HEADING_FONT := "res://assets/fonts/Cinzel.ttf"
const ICON_DIR := "res://assets/icons/"
## Actions that reuse an existing flat icon (no new binary asset).
const ICON_ALIASES := {"place_trade": "trade"}
## Main menu / pause menu buttons (C4).
const MENU_BUTTON := Vector2(280, 56)
## Crown HUD width and the Place Trade form width.
const STRIP_W := 208.0
const TRADE_PANEL_W := 360.0

static var _theme: Theme
static var _font_sizes: Dictionary = {}
static var _theme_styles: Array[Array] = []
static var _theme_colors: Array[Array] = []
static var _fonts: Dictionary = {}
static var _icon_paths: Dictionary[String, String] = {}
static var _icons: Dictionary[String, Texture2D] = {}


## Inter (body) or Cinzel (headings), OFL, bundled in assets/fonts/. Falls
## back to Godot's default font for glyphs they lack (arrows, symbols).
static func font(heading: bool = false) -> Font:
	var key: String = "h" if heading else "b"
	if _fonts.has(key):
		return _fonts[key]
	var f: Font = load(HEADING_FONT if heading else BODY_FONT) as Font
	var out: Font = ThemeDB.fallback_font
	if f != null:
		var v := FontVariation.new()
		v.base_font = f
		if heading:
			v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
		v.fallbacks = [ThemeDB.fallback_font]
		out = v
	_fonts[key] = out
	return out


## Inter at weight 600 for gold buttons (mockup button labels).
static func semibold() -> Font:
	if _fonts.has("s"):
		return _fonts["s"]
	var out: Font = font(false)
	if out is FontVariation:
		var v := (out as FontVariation).duplicate() as FontVariation
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}
		out = v
	_fonts["s"] = out
	return out


## Rendered inventory art, or the original flat icon for actions and fallbacks.
static func icon_path(id: String) -> String:
	if not _icon_paths.has(id):
		var rendered: String = ICON_DIR + "rendered/" + id + ".png"
		var flat: String = ICON_DIR + String(ICON_ALIASES.get(id, id)) + ".svg"
		_icon_paths[id] = rendered if ResourceLoader.exists(rendered) else (flat if ResourceLoader.exists(flat) else "")
	return _icon_paths[id]


static func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var path: String = icon_path(id)
		_icons[id] = load(path) as Texture2D if path != "" else null
	return _icons[id]


static func icon_rect(id: String, px: int) -> TextureRect:
	var picture := TextureRect.new()
	picture.name = "Icon"
	picture.texture = icon(id)
	picture.visible = picture.texture != null
	picture.custom_minimum_size = Vector2(px, px)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


static func illustrate_tooltip(target: Control, id: String) -> void:
	target.set_script(load("res://scripts/ui/icon_tooltip.gd"))
	target.set("icon_id", id)


## Turn a button into an icon-only button showing assets/icons/<id>.svg (no
## text glyphs: symbol characters outside Inter / Cinzel render as boxes on web).
static func set_button_icon(b: Button, id: String, px: int = 18) -> void:
	b.text = ""
	b.icon = icon(id)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", px)


## A disabled action's reason comes before the details in its tooltip.
static func action_tooltip(reason: String, details: String) -> String:
	return details if reason.is_empty() else reason + "\n" + details


## BBCode inline icon for tooltips and labels.
static func icon_bb(id: String, size: int = 14) -> String:
	var path: String = icon_path(id)
	return "[img=%d]%s[/img]" % [size, path] if path != "" else resource_glyph(id)


static func resource_glyph(r: String) -> String:
	return String(RESOURCE_GLYPHS.get(r, "•"))


static func banner_shape(owner: String) -> String:
	return String(BANNER_SHAPES.get(owner, "●"))


static func box(fill: Color, border: Color = Color(0, 0, 0, 0), width: int = 0, radius: int = RADIUS) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(GAP)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	return sb


static func panel_box() -> StyleBoxFlat:
	var sb := box(PANEL, FRAME, 1, 8)
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_blend = true
	sb.set_content_margin_all(GAP)
	sb.shadow_color = Color(0.02, 0.015, 0.01, 0.55)
	sb.shadow_offset = Vector2(0, 2)
	sb.shadow_size = 5
	return sb


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font(false)
	t.default_font_size = 14
	# Cinzel headings: Label.theme_type_variation = "Heading".
	t.set_type_variation("Heading", "Label")
	t.set_font("font", "Heading", font(true))
	t.set_font_size("font_size", "Heading", 20)
	t.set_color("font_color", "Heading", GOLD)
	t.set_type_variation("Title", "Label")
	t.set_font("font", "Title", font(true))
	t.set_font_size("font_size", "Title", 70)
	t.set_type_variation("TitleCompact", "Title")
	t.set_font_size("font_size", "TitleCompact", 52)
	t.set_color("font_color", "Title", GOLD)
	t.set_color("font_outline_color", "Title", Color(0.05, 0.05, 0.07))
	t.set_constant("outline_size", "Title", 10)
	# Large stacked menu buttons (280x56, Cinzel).
	t.set_type_variation("BigButton", "Button")
	t.set_font("font", "BigButton", font(true))
	t.set_font_size("font_size", "BigButton", 20)
	# Dark glass with a thin gold frame and gold Cinzel text.
	var big := box(Color(PANEL, 0.9), FRAME, 1, 6)
	big.shadow_color = Color(0, 0, 0, 0.4)
	big.shadow_size = 4
	var big_hover := big.duplicate() as StyleBoxFlat
	big_hover.border_color = GOLD
	big_hover.bg_color = Color(0.13, 0.12, 0.1, 0.92)
	var big_pressed := big.duplicate() as StyleBoxFlat
	big_pressed.bg_color = PRESSED
	t.set_stylebox("normal", "BigButton", big)
	t.set_stylebox("hover", "BigButton", big_hover)
	t.set_stylebox("pressed", "BigButton", big_pressed)
	t.set_stylebox("hover_pressed", "BigButton", big_hover)
	t.set_stylebox("disabled", "BigButton", box(Color(PANEL, 0.6), Color(BORDER, 0.6), 1, 6))
	t.set_stylebox("focus", "BigButton", StyleBoxEmpty.new())
	t.set_color("font_color", "BigButton", GOLD)
	t.set_color("font_hover_color", "BigButton", GOLD_LIGHT)
	t.set_color("font_pressed_color", "BigButton", GOLD)
	# The one primary menu action (New Game, Resume, Start): gold fill.
	t.set_type_variation("BigGold", "BigButton")
	t.set_font("font", "BigGold", font(true))
	t.set_font_size("font_size", "BigGold", 20)
	_gold_variation(t, "BigGold")
	# Gold call-to-action buttons (Build card Upgrade / Build, Place, OK).
	t.set_type_variation("GoldButton", "Button")
	t.set_font("font", "GoldButton", semibold())
	t.set_font_size("font_size", "GoldButton", 14)
	_gold_variation(t, "GoldButton")
	# Flat text links (top bar Armies | Diplomacy | Log | Menu).
	t.set_type_variation("TextLink", "Button")
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var e := StyleBoxEmpty.new()
		e.content_margin_left = 6
		e.content_margin_right = 6
		t.set_stylebox(st, "TextLink", e)
	t.set_color("font_color", "TextLink", MUTED)
	t.set_color("font_hover_color", "TextLink", GOLD)
	t.set_color("font_pressed_color", "TextLink", GOLD)
	t.set_font_size("font_size", "TextLink", SMALL_TEXT)
	# Card inside a panel (build cards, town card rows, trade offers).
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", card_box())
	t.set_stylebox("panel", "TabContainer", box(Color(0, 0, 0, 0.15)))
	var selected_tab := box(Color(GOLD, 0.2), GOLD, 1, 6)
	selected_tab.border_width_bottom = 2
	selected_tab.content_margin_bottom = GAP
	t.set_stylebox("tab_selected", "TabContainer", selected_tab)
	t.set_stylebox("tab_unselected", "TabContainer", box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 6))
	t.set_stylebox("tab_hovered", "TabContainer", box(HOVER, GOLD, 1, 6))
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_font("font", "TabContainer", font(true))
	t.set_font_size("font_size", "TabContainer", 15)
	t.set_stylebox("normal", "LineEdit", box(PRESSED, BORDER, 1))
	t.set_stylebox("focus", "LineEdit", box(PRESSED, GOLD, 1))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("normal", "OptionButton", box(FILL, BORDER, 1))
	t.set_stylebox("hover", "OptionButton", box(HOVER, GOLD, 1))
	t.set_stylebox("pressed", "OptionButton", active_box())
	t.set_stylebox("focus", "OptionButton", box(Color.TRANSPARENT, GOLD, 1))
	t.set_stylebox("panel", "PopupMenu", box(Color("#10141B"), BORDER, 1))
	t.set_stylebox("hover", "PopupMenu", active_box())
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_color("font_hover_color", "CheckButton", TEXT)
	t.set_color("font_pressed_color", "CheckButton", TEXT)
	t.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", TEXT)
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", Color(TEXT, 0.4))
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "Panel", panel_box())
	t.set_stylebox("normal", "Button", box(FILL))
	var hover := box(HOVER, GOLD, 1)
	hover.shadow_color = Color(0, 0, 0, 0.4)
	hover.shadow_size = 3
	hover.shadow_offset = Vector2(0, 1)
	hover.expand_margin_top = 1
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", box(PRESSED))
	t.set_stylebox("hover_pressed", "Button", box(Color(GOLD, 0.2), GOLD, 1))
	t.set_stylebox("disabled", "Button", box(Color(FILL, 0.4)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	var tip := box(Color("#10141B"), GOLD, 1)
	tip.set_content_margin_all(GAP)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_type_variation("FocusTooltip", "Panel")
	t.set_stylebox("panel", "FocusTooltip", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 13)
	# Thin gold rule under window titles (mockup BUILD header).
	var rule := StyleBoxLine.new()
	rule.color = Color(FRAME, 0.7)
	rule.thickness = 1
	t.set_stylebox("separator", "HSeparator", rule)
	t.set_constant("separation", "HSeparator", 6)
	t.set_constant("separation", "HBoxContainer", GAP)
	t.set_constant("separation", "VBoxContainer", 4)
	t.set_constant("h_separation", "GridContainer", GAP)
	t.set_constant("v_separation", "GridContainer", GAP)
	t.set_stylebox("background", "ProgressBar", box(PRESSED, BORDER, 1, 4))
	var fill := box(GOLD, Color(0, 0, 0, 0), 0, 4)
	fill.set_content_margin_all(0)
	t.set_stylebox("fill", "ProgressBar", fill)
	# Compact buttons for the 40 px top bar.
	t.set_type_variation("BarButton", "Button")
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var b: StyleBoxFlat = (t.get_stylebox(st, "Button") as StyleBoxFlat).duplicate()
		b.content_margin_left = 8
		b.content_margin_right = 8
		b.content_margin_top = 2
		b.content_margin_bottom = 2
		t.set_stylebox(st, "BarButton", b)
	t.set_font_size("font_size", "BarButton", 13)
	# Toggled bar buttons (1x / 2x / 3x, pause) light up gold like the mockup.
	for st: String in ["pressed", "hover_pressed"]:
		var on := active_box()
		on.content_margin_left = 8
		on.content_margin_right = 8
		on.content_margin_top = 2
		on.content_margin_bottom = 2
		t.set_stylebox(st, "BarButton", on)
	t.set_color("font_pressed_color", "BarButton", GOLD)
	if TouchMap.available():
		for type: String in ["Button", "OptionButton", "GoldButton"]:
			for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
				if t.has_stylebox(state, type):
					var touch_style: StyleBox = t.get_stylebox(state, type)
					touch_style.content_margin_top = 13
					touch_style.content_margin_bottom = 13
	var focus_box := box(Color.TRANSPARENT, Color("#70dcff"), 2, 6)
	focus_box.set_content_margin_all(0)
	for type: String in ["Button", "BigButton", "BigGold", "GoldButton", "TextLink", "CheckButton", "OptionButton"]:
		t.set_stylebox("focus", type, focus_box)
	for type: String in t.get_type_list():
		for item: String in t.get_font_size_list(type):
			_font_sizes[[type, item]] = t.get_font_size(item, type)
		for item: String in t.get_color_list(type):
			var color: Color = t.get_color(item, type)
			if item.begins_with("font_") and color in [TEXT, MUTED]:
				_theme_colors.append([type, item, color])
		for item: String in t.get_stylebox_list(type):
			var style := t.get_stylebox(item, type) as StyleBoxFlat
			if style != null and style != focus_box and style.bg_color.a > 0.0 and style.bg_color.get_luminance() < 0.25:
				_theme_styles.append([style, style.bg_color, style.border_color])
	_theme = t
	apply_accessibility()
	return t


static func text_size(base: int) -> int:
	return roundi(base * Settings.text_scale)


static func apply_accessibility() -> void:
	if _theme == null:
		return
	_theme.default_font_size = text_size(14)
	for key: Array in _font_sizes:
		_theme.set_font_size(key[1], key[0], text_size(_font_sizes[key]))
	for entry: Array in _theme_colors:
		_theme.set_color(entry[1], entry[0], Color.WHITE if Settings.high_contrast else entry[2])
	for entry: Array in _theme_styles:
		var style: StyleBoxFlat = entry[0]
		var base: Color = entry[1]
		style.bg_color = (Color("#252526") if base.get_luminance() >= 0.03 else Color("#101012")) \
			if Settings.high_contrast else base
		style.border_color = Color("#f5e6aa") if Settings.high_contrast else entry[2]


## Gold "active / toggled on" style for a button.
static func active_box() -> StyleBoxFlat:
	return box(Color(GOLD, 0.2), GOLD, 1)


## A card inside a panel: slightly lighter glass.
static func card_box() -> StyleBoxFlat:
	var sb := box(Color(0.11, 0.115, 0.125, 0.92))
	sb.set_content_margin_all(10)
	return sb


## Gold button skin (fill, light rim, dark Cinzel text) for a type variation.
static func _gold_variation(t: Theme, type: String) -> void:
	var normal := box(GOLD_FILL, GOLD_LIGHT, 1, 6)
	normal.border_width_bottom = 2
	normal.border_color = GOLD_LIGHT
	normal.shadow_color = Color(0, 0, 0, 0.45)
	normal.shadow_size = 3
	normal.shadow_offset = Vector2(0, 1)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = GOLD_FILL.lightened(0.15)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = GOLD_DARK
	var disabled := box(Color(0.16, 0.165, 0.175, 0.75), Color(BORDER, 0.8), 1, 6)
	t.set_stylebox("normal", type, normal)
	t.set_stylebox("hover", type, hover)
	t.set_stylebox("pressed", type, pressed)
	t.set_stylebox("hover_pressed", type, hover)
	t.set_stylebox("disabled", type, disabled)
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	t.set_color("font_color", type, INK)
	t.set_color("font_hover_color", type, INK)
	t.set_color("font_pressed_color", type, GOLD_LIGHT)
	t.set_color("font_hover_pressed_color", type, INK)
	t.set_color("font_disabled_color", type, Color(TEXT, 0.45))

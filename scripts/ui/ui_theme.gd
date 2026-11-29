class_name UiTheme
extends RefCounted
## The one Theme for the match UI (docs/PHASE_C_ADDENDUM.md C4): dark slate
## glass panels, gold accent, 8 px radius, 8 px gap. Built in code and set
## on the UI root, so no node carries its own colour overrides.

const PANEL := Color(0.082, 0.102, 0.133, 0.88)
const FILL := Color("#222A36")
const BORDER := Color("#3A4556")
const HOVER := Color("#2E3848")
const PRESSED := Color("#1A2029")
const GOLD := Color("#E2B54A")
const TEXT := Color("#E8E6E1")
const RED := Color("#FF6B5E")
const AMBER := Color("#F0A830")
const GREEN := Color("#7BD88F")
const RADIUS := 8
const GAP := 8
const TOP_BAR_H := 40.0
const PANEL_H := 216.0
const BUTTON := 64.0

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
## Right-edge trade offer strip and its Place Trade panel.
const STRIP_W := 208.0
const TRADE_PANEL_W := 360.0

static var _theme: Theme
static var _fonts: Dictionary = {}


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


## Flat SVG icon for an action or resource id (assets/icons/<id>.svg), or null.
static func icon(id: String) -> Texture2D:
	var key: String = String(ICON_ALIASES.get(id, id))
	var p: String = ICON_DIR + key + ".svg"
	return load(p) as Texture2D if ResourceLoader.exists(p) else null


## Turn a button into an icon-only button showing assets/icons/<id>.svg (no
## text glyphs: symbol characters outside Inter / Cinzel render as boxes on web).
static func set_button_icon(b: Button, id: String, px: int = 18) -> void:
	b.text = ""
	b.icon = icon(id)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", px)


## BBCode inline icon for tooltips and labels.
static func icon_bb(id: String, size: int = 14) -> String:
	var key: String = String(ICON_ALIASES.get(id, id))
	var p: String = ICON_DIR + key + ".svg"
	return "[img=%d]%s[/img]" % [size, p] if ResourceLoader.exists(p) else resource_glyph(id)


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
	var sb := box(PANEL, BORDER, 1, 10)
	sb.set_content_margin_all(GAP)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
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
	t.set_font_size("font_size", "Title", 54)
	t.set_color("font_color", "Title", GOLD)
	t.set_color("font_outline_color", "Title", Color(0.05, 0.05, 0.07))
	t.set_constant("outline_size", "Title", 10)
	# Large stacked menu buttons (280x56, Cinzel).
	t.set_type_variation("BigButton", "Button")
	t.set_font("font", "BigButton", font(true))
	t.set_font_size("font_size", "BigButton", 20)
	t.set_stylebox("panel", "TabContainer", box(Color(0, 0, 0, 0.15), BORDER, 1))
	t.set_stylebox("tab_selected", "TabContainer", box(Color(GOLD, 0.2), GOLD, 1, 6))
	t.set_stylebox("tab_unselected", "TabContainer", box(FILL, BORDER, 1, 6))
	t.set_stylebox("tab_hovered", "TabContainer", box(HOVER, GOLD, 1, 6))
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", TEXT)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_font("font", "TabContainer", font(true))
	t.set_font_size("font_size", "TabContainer", 15)
	t.set_stylebox("normal", "LineEdit", box(PRESSED, BORDER, 1))
	t.set_stylebox("focus", "LineEdit", box(PRESSED, GOLD, 1))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("normal", "OptionButton", box(FILL, BORDER, 1))
	t.set_stylebox("hover", "OptionButton", box(HOVER, GOLD, 1))
	t.set_stylebox("pressed", "OptionButton", box(PRESSED, BORDER, 1))
	t.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PopupMenu", box(Color("#10141B"), BORDER, 1))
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
	t.set_stylebox("normal", "Button", box(FILL, BORDER, 1))
	var hover := box(HOVER, GOLD, 1)
	hover.shadow_color = Color(0, 0, 0, 0.4)
	hover.shadow_size = 3
	hover.shadow_offset = Vector2(0, 1)
	hover.expand_margin_top = 1
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", box(PRESSED, BORDER, 1))
	t.set_stylebox("hover_pressed", "Button", box(Color(GOLD, 0.2), GOLD, 1))
	t.set_stylebox("disabled", "Button", box(Color(FILL, 0.4), Color(BORDER, 0.4), 1))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	var tip := box(Color("#10141B"), GOLD, 1)
	tip.set_content_margin_all(GAP)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 13)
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
	_theme = t
	return t


## Gold "active / toggled on" style for a button.
static func active_box() -> StyleBoxFlat:
	return box(Color(GOLD, 0.2), GOLD, 1)

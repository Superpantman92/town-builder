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

## Small flat glyphs per resource (placeholder, swappable for SVG icons).
const RESOURCE_GLYPHS := {"wood": "♣", "stone": "◆", "iron": "⚒", "grain": "❀", "gold": "●", "pop": "☺"}
## Owner banner shapes, distinct per team (colourblind-friendly).
const BANNER_SHAPES := {"player": "▲", "baron": "■", "warlord": "◆", "merchant": "●", "neutral": "✚"}

static var _theme: Theme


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
	t.default_font_size = 14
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

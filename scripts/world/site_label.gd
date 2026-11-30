class_name SiteLabel
extends Label3D
## Floating site name (town / fort / Exchange). Keeps a constant on-screen
## size (it no longer grows when the camera zooms in) and fades out as the
## camera closes in, so it never covers the town view.

## Fully visible at or beyond this camera distance (m).
const FADE_FAR := 95.0
## Fully hidden at or below this camera distance (m).
const FADE_NEAR := 55.0
## Screen size: fraction-of-view units per font pixel at distance 1.
const SCREEN_PIXEL := 0.00042
const GROUP := &"site_labels"
const GAP := 4.0
const MAX_FONT_PIXELS: Array[float] = [27.0, 22.0, 20.0, 16.0, 13.0]

enum Priority { CAPITAL, FORT, TOWN, LANDMARK, ROAD }

var priority: Priority
var _ink_alpha: float
var _glyph_size: Vector2

## Set by the match UI while the pause menu or a modal is open: every site
## label hides so the names never sit on top of the menu.
static var hidden_by_ui: bool = false


func _init(p_text: String = "", p_font_size: int = 40, p_color: Color = Color.WHITE,
		p_priority: Priority = Priority.TOWN) -> void:
	name = "NameLabel"
	font = UiTheme.font(false)
	text = p_text
	layers = WorldDetail.HUD_LAYER
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fixed_size = true
	pixel_size = SCREEN_PIXEL
	font_size = p_font_size
	outline_size = 8
	modulate = p_color
	_ink_alpha = p_color.a
	priority = p_priority
	no_depth_test = true
	render_priority = 10
	visible = false
	add_to_group(GROUP)
	_glyph_size = Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x,
		font.get_height(font_size)) + Vector2.ONE * outline_size * 2.0


## Issue #209: changes the text and the cached glyph size used by layout.
func set_label_text(p_text: String) -> void:
	if p_text == text:
		return
	text = p_text
	_glyph_size = Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x,
		font.get_height(font_size)) + Vector2.ONE * outline_size * 2.0


## Issue #177: on-screen size multiplier for a camera distance, so names grow
## a little at strategic zoom (data/atmosphere.json "map").
static func scale_for(distance: float) -> float:
	var m: Dictionary = DayNight.section("map")
	var span: Array = m.get("label_scale_distance", [95.0, 240.0])
	var k: float = clampf((distance - float(span[0])) / maxf(float(span[1]) - float(span[0]), 1.0), 0.0, 1.0)
	return lerpf(1.0, float(m.get("label_scale_far", 1.35)), k)


## Alpha for a camera distance: 0 when zoomed in on the site, 1 far out.
static func alpha_for(distance: float) -> float:
	return clampf((distance - FADE_NEAR) / (FADE_FAR - FADE_NEAR), 0.0, 1.0)


## Converts the fixed-size Label3D pixel metric to logical screen pixels.
static func projection_scale(cam: Camera3D) -> float:
	var height: float = cam.get_viewport().get_visible_rect().size.y
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		return height * 0.5
	return absf(cam.get_camera_projection().y.y) * height * 0.5


func layout(cam: Camera3D, zoom: float, screen_scale: float) -> Rect2:
	var distance: float = cam.global_position.distance_to(global_position)
	var alpha: float = alpha_for(distance)
	match priority:
		Priority.ROAD:
			alpha *= smoothstep(145.0, 175.0, zoom) * (1.0 - smoothstep(215.0, 280.0, zoom))
		Priority.LANDMARK:
			alpha *= smoothstep(95.0, 145.0, zoom) * (1.0 - 0.45 * smoothstep(210.0, 275.0, zoom))
		Priority.TOWN:
			alpha *= 1.0 - 0.3 * smoothstep(205.0, 275.0, zoom)
	modulate.a = alpha * _ink_alpha
	outline_modulate.a = modulate.a
	if hidden_by_ui or alpha <= 0.05 or cam.is_position_behind(global_position):
		return Rect2()
	var pixels: float = minf(SCREEN_PIXEL * scale_for(zoom),
		MAX_FONT_PIXELS[priority] / maxf(1.0, font_size * screen_scale))
	pixel_size = pixels * Settings.text_scale
	var bounds: Vector2 = _glyph_size * pixel_size * screen_scale
	return Rect2(cam.unproject_position(global_position) - bounds * 0.5, bounds).grow(GAP)

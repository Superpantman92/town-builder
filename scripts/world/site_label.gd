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

## Set by the match UI while the pause menu or a modal is open: every site
## label hides so the names never sit on top of the menu.
static var hidden_by_ui: bool = false


func _init(p_text: String = "", p_font_size: int = 40, p_color: Color = Color.WHITE) -> void:
	name = "NameLabel"
	font = UiTheme.font(false)
	text = p_text
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fixed_size = true
	pixel_size = SCREEN_PIXEL
	font_size = p_font_size
	outline_size = 8
	modulate = p_color
	no_depth_test = true
	render_priority = 10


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


func _process(_delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if hidden_by_ui:
		visible = false
		return
	if cam == null:
		return
	var dist: float = cam.global_position.distance_to(global_position)
	var a: float = alpha_for(dist)
	# Road-node names (MapOverlay) only show at strategic zoom.
	if has_meta("strategic_only") and not bool(get_meta("allowed", false)):
		a = 0.0
	pixel_size = SCREEN_PIXEL * scale_for(dist) * Settings.text_scale
	modulate.a = a
	outline_modulate.a = a
	visible = a > 0.01

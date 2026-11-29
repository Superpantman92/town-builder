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
	var a: float = alpha_for(cam.global_position.distance_to(global_position))
	modulate.a = a
	outline_modulate.a = a
	visible = a > 0.01

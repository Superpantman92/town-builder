class_name Crosshair
extends Control
## Centred aim marker: two crossed lines with a dark outline.
##
## It shows only while the mouse is captured. The mouse mode is polled because
## the browser can drop pointer lock (Escape on the web build) without the game
## seeing an input event. It never takes mouse input.

@export var arm_length: float = 9.0
@export var gap: float = 3.0
@export var thickness: float = 2.0
@export var color: Color = Color(1.0, 1.0, 1.0, 0.9)
@export var outline_color: Color = Color(0.0, 0.0, 0.0, 0.6)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	show_for_mouse_mode(Input.mouse_mode)


func _process(_delta: float) -> void:
	show_for_mouse_mode(Input.mouse_mode)


func show_for_mouse_mode(mode: Input.MouseMode) -> void:
	visible = mode == Input.MOUSE_MODE_CAPTURED


func _draw() -> void:
	_draw_cross(outline_color, thickness + 2.0, 1.0)
	_draw_cross(color, thickness, 0.0)


func _draw_cross(line_color: Color, width: float, extra: float) -> void:
	var near: float = gap - extra
	var far: float = gap + arm_length + extra
	for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(direction * near, direction * far, line_color, width)

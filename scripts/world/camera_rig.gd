extends Node3D
## 3/4 isometric-style camera: 45 deg yaw (player town at the south of the view), ~40 deg pitch, narrow perspective.
## Arrow keys, screen-edge and middle-drag pan; mouse wheel zoom. Letter
## keys never pan: they are action hotkeys (each key does one thing).

@export var pan_speed: float = 60.0
@export var min_distance: float = 40.0
@export var max_distance: float = 260.0
@export var pitch_deg: float = 40.0
@export var yaw_deg: float = -45.0
@export var bounds: float = 120.0
@export var edge_margin: float = 6.0
@export var edge_pan: bool = true

var distance: float = 110.0
const DEFAULT_DISTANCE := 110.0
var _dragging: bool = false
## Edge-scroll waits for a real mouse move over the view. Before the pointer
## enters the canvas (web) the reported position is (0, 0), which would drag
## the camera to the top-left corner and away from e.g. the stress battle.
var mouse_seen: bool = false

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	camera.fov = 30.0
	camera.far = 1000.0
	_apply()


func focus(target: Vector3) -> void:
	position = Vector3(target.x, 0, target.z)
	_apply()


## Keys that pan the camera (tested against every action hotkey).
const PAN_KEYS: Array[int] = [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]


func _process(delta: float) -> void:
	# Do not pan the world behind a modal, while paused, or while a SpinBox /
	# LineEdit has keyboard focus (arrow keys belong to that control).
	if Game.paused:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus != null and focus.is_visible_in_tree():
		return
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_UP):
		move.y -= 1
	if Input.is_key_pressed(KEY_DOWN):
		move.y += 1
	if Input.is_key_pressed(KEY_LEFT):
		move.x -= 1
	if Input.is_key_pressed(KEY_RIGHT):
		move.x += 1
	if edge_pan and mouse_seen and not _dragging and DisplayServer.window_is_focused():
		var vp: Viewport = get_viewport()
		var m: Vector2 = vp.get_mouse_position()
		var size: Vector2 = vp.get_visible_rect().size
		if Rect2(Vector2.ZERO, size).has_point(m):
			if m.x < edge_margin: move.x -= 1
			elif m.x > size.x - edge_margin: move.x += 1
			if m.y < edge_margin: move.y -= 1
			elif m.y > size.y - edge_margin: move.y += 1
	if move != Vector2.ZERO:
		_pan(move.normalized() * pan_speed * (distance / 110.0) * delta)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse_seen = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		mouse_seen = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom(-0.1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom(0.1)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_pan(-mm.relative * distance * 0.0025)


func zoom(step: float) -> void:
	distance = clampf(distance * (1.0 + step), min_distance, max_distance)
	_apply()


## Smoothly pans to `target` and zooms to `dist` (build mode framing).
func glide(target: Vector3, dist: float, seconds: float = 0.45) -> void:
	var tw: Tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position", Vector3(target.x, 0, target.z), seconds)
	tw.tween_method(_set_distance, distance, clampf(dist, min_distance, max_distance), seconds)


func _set_distance(d: float) -> void:
	distance = d
	_apply()


## Home / camera reset: back to the default zoom (focus is set by main).
func reset_distance() -> void:
	distance = DEFAULT_DISTANCE
	_apply()


## Screen-space pan: x is right, y is down on screen.
func _pan(screen: Vector2) -> void:
	var yaw: float = deg_to_rad(yaw_deg)
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var down := Vector3(sin(yaw), 0, cos(yaw))
	position += right * screen.x + down * screen.y
	position.x = clampf(position.x, -bounds, bounds)
	position.z = clampf(position.z, -bounds, bounds)


func _apply() -> void:
	if camera == null:
		return
	var yaw: float = deg_to_rad(yaw_deg)
	var pitch: float = deg_to_rad(pitch_deg)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.position = back * distance
	camera.look_at(global_position, Vector3.UP)


## Ground point (y = 0) under a screen position.
func ground_at(screen: Vector2) -> Vector3:
	var origin: Vector3 = camera.project_ray_origin(screen)
	var dir: Vector3 = camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return origin
	return origin + dir * (-origin.y / dir.y)

class_name CameraRig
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

const SHAKE_RADIUS := 105.0
const SHAKE_SECONDS := 0.42
const SHAKE_MAX := 0.30
const BATTLE_VIEW_DISTANCE := 85.0
const MEDIUM_SHADOW_DISTANCE := 120.0
const HIGH_SHADOW_DISTANCE := 300.0
const STRATEGIC_SHADOW_DISTANCE := 180.0
const SHADOW_FADE_START := 150.0
const SHADOW_FADE_END := 215.0

var distance: float = 110.0
var sample_web_quality: bool = true
const DEFAULT_DISTANCE := 110.0
var _dragging: bool = false
var presentation_active: bool = false
var _presentation_fov: float
var _presentation_cull_mask: int
var _glide: Tween
var _shake_strength: float = 0.0
var _shake_age: float = SHAKE_SECONDS
var _sun: DirectionalLight3D
## Edge-scroll waits for a real mouse move over the view. Before the pointer
## enters the canvas (web) the reported position is (0, 0), which would drag
## the camera to the top-left corner and away from e.g. the stress battle.
var mouse_seen: bool = false

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	camera.fov = 30.0
	camera.far = 1000.0
	_sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	Settings.changed.connect(_apply_settings)
	_apply()


func focus(target: Vector3) -> void:
	_cancel_glide()
	position = Vector3(target.x, 0, target.z)
	_apply()


## Keys that pan the camera (tested against every action hotkey).
const PAN_KEYS: Array[int] = [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]


func _process(delta: float) -> void:
	if presentation_active:
		return
	_update_shake(delta)
	if sample_web_quality:
		Settings.sample_web_graphics(not Game.paused and DisplayServer.window_is_focused())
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
		_pan(move.normalized() * pan_speed * Settings.camera_speed * (distance / 110.0) * delta)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		mouse_seen = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		mouse_seen = false


func _unhandled_input(event: InputEvent) -> void:
	if presentation_active:
		return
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
		_pan(-mm.relative * distance * Settings.camera_speed * 0.0025)


func zoom(step: float) -> void:
	_cancel_glide()
	distance = clampf(distance * (1.0 + step), min_distance, max_distance)
	_apply()


## Preserve the ground under the fingers as they translate or spread.
func touch_move(from: Vector2, to: Vector2, zoom_factor: float) -> void:
	mouse_seen = false
	_cancel_glide()
	var anchor: Vector3 = ground_at(from)
	if not is_equal_approx(zoom_factor, 1.0):
		_set_distance(clampf(distance * zoom_factor, min_distance, max_distance))
	var target: Vector3 = position + anchor - ground_at(to)
	position.x = clampf(target.x, -bounds, bounds)
	position.z = clampf(target.z, -bounds, bounds)


## Smoothly pans to `target` and zooms to `dist` (build mode framing).
func glide(target: Vector3, dist: float, seconds: float = 0.45) -> void:
	if Settings.reduce_motion:
		focus(target)
		_set_distance(clampf(dist, min_distance, max_distance))
		return
	_cancel_glide()
	_glide = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_glide.tween_property(self, "position", Vector3(target.x, 0, target.z), seconds)
	_glide.tween_method(_set_distance, distance, clampf(dist, min_distance, max_distance), seconds)


func frame_battle(target: Vector3) -> void:
	glide(target, BATTLE_VIEW_DISTANCE)


func _cancel_glide() -> void:
	if _glide != null:
		_glide.kill()
		_glide = null


## Impulses offset the view in camera space. Focus, pan and zoom stay independent.
func shake_at(world_point: Vector3, strength: float) -> void:
	if Settings.reduce_motion:
		return
	var ground_distance: float = position.distance_to(Vector3(world_point.x, 0, world_point.z))
	var falloff: float = 1.0 - smoothstep(0.0, SHAKE_RADIUS, ground_distance)
	var impulse: float = minf(strength, SHAKE_MAX) * falloff * minf(1.0, DEFAULT_DISTANCE / distance)
	var envelope: float = 1.0 - _shake_age / SHAKE_SECONDS
	if impulse > _shake_strength * envelope * envelope:
		_shake_strength = impulse
		_shake_age = 0.0


func _update_shake(delta: float) -> void:
	if _shake_age >= SHAKE_SECONDS:
		return
	_shake_age = SHAKE_SECONDS if Settings.reduce_motion else minf(_shake_age + delta, SHAKE_SECONDS)
	var envelope: float = 1.0 - _shake_age / SHAKE_SECONDS
	var amount: float = _shake_strength * envelope * envelope
	camera.h_offset = sin(_shake_age * 77.0) * amount
	camera.v_offset = sin(_shake_age * 103.0) * amount * 0.55


func _apply_settings() -> void:
	if Settings.reduce_motion:
		_cancel_glide()
		_update_shake(0.0)
	_update_shadow_range()


func _update_shadow_range() -> void:
	if _sun == null:
		return
	var quality: Settings.GraphicsQuality = Settings.graphics_quality
	var high: bool = quality == Settings.GraphicsQuality.HIGH
	var strategic: float = smoothstep(SHADOW_FADE_START, SHADOW_FADE_END, distance)
	_sun.shadow_enabled = Settings.shadows_enabled(strategic >= 1.0)
	if high:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if strategic >= 1.0 \
			else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_sun.directional_shadow_max_distance = lerpf(HIGH_SHADOW_DISTANCE, STRATEGIC_SHADOW_DISTANCE, strategic)
	else:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_max_distance = MEDIUM_SHADOW_DISTANCE


func _set_distance(d: float) -> void:
	distance = d
	_apply()


## Home / camera reset: back to the default zoom (focus is set by main).
func reset_distance() -> void:
	_cancel_glide()
	distance = DEFAULT_DISTANCE
	_apply()


## Screen-space pan: x is right, y is down on screen.
func _pan(screen: Vector2) -> void:
	_cancel_glide()
	var yaw: float = deg_to_rad(yaw_deg)
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var down := Vector3(sin(yaw), 0, cos(yaw))
	position += right * screen.x + down * screen.y
	position.x = clampf(position.x, -bounds, bounds)
	position.z = clampf(position.z, -bounds, bounds)


func _apply() -> void:
	if camera == null or presentation_active:
		return
	var yaw: float = deg_to_rad(yaw_deg)
	var pitch: float = deg_to_rad(pitch_deg)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.position = back * distance
	camera.look_at(global_position, Vector3.UP)
	_update_shadow_range()


## Cinematics and photo mode temporarily drive the existing world camera.
func begin_presentation() -> bool:
	if presentation_active:
		return false
	_cancel_glide()
	_dragging = false
	_shake_age = SHAKE_SECONDS
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	_presentation_fov = camera.fov
	_presentation_cull_mask = camera.cull_mask
	camera.cull_mask &= ~WorldDetail.HUD_LAYER
	presentation_active = true
	return true


func end_presentation() -> void:
	if not presentation_active:
		return
	presentation_active = false
	camera.fov = _presentation_fov
	camera.cull_mask = _presentation_cull_mask
	mouse_seen = false
	_apply()


## Ground point (y = 0) under a screen position.
func ground_at(screen: Vector2) -> Vector3:
	var origin: Vector3 = camera.project_ray_origin(screen)
	var dir: Vector3 = camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return origin
	return origin + dir * (-origin.y / dir.y)

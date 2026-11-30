class_name TouchMap
extends RefCounted
## Converts map-only contacts into the same selection and context commands as the mouse.

signal tapped(at: Vector2)
signal held(at: Vector2)
signal moved(from: Vector2, to: Vector2, zoom_factor: float)

const DRAG_THRESHOLD := 12.0
const HOLD_SECONDS := 0.55
const TOUCH_VIEW := Vector2i(760, 420)
const ACTION_TARGET := 78.0
const CONTROL_TARGET := 48.0

static var _hardware_touch: int = -1

var _fingers: Dictionary[int, Vector2] = {}
var _start: Vector2
var _elapsed: float = 0.0
var _dragging: bool = false
var _handled: bool = false


static func available() -> bool:
	if _hardware_touch < 0:
		var detected: bool = DisplayServer.is_touchscreen_available()
		if OS.has_feature("web"):
			detected = detected or int(JavaScriptBridge.eval("navigator.maxTouchPoints || 0", true)) > 0
		_hardware_touch = int(detected)
	return _hardware_touch == 1


static func configure_view(window: Window) -> void:
	if available():
		window.content_scale_size = TOUCH_VIEW


func active(index: int) -> bool:
	return _fingers.has(index)


func press(index: int, at: Vector2) -> void:
	if _fingers.is_empty():
		_start = at
		_elapsed = 0.0
		_dragging = false
		_handled = false
	else:
		# A pinch must never turn into a tap or hold as the fingers lift.
		_handled = true
		_dragging = true
	_fingers[index] = at


func drag(index: int, at: Vector2) -> void:
	var last: Vector2 = _fingers[index]
	_fingers[index] = at
	if _fingers.size() > 1:
		var first: int = _fingers.keys()[0]
		var second: int = _fingers.keys()[1]
		if index != first and index != second:
			return
		var other: Vector2 = _fingers[second if index == first else first]
		var ratio: float = maxf(1.0, last.distance_to(other)) / maxf(1.0, at.distance_to(other))
		moved.emit((last + other) / 2.0, (at + other) / 2.0, ratio)
	elif _dragging:
		moved.emit(last, at, 1.0)
	elif not _handled and _start.distance_to(at) >= DRAG_THRESHOLD:
		_dragging = true
		_handled = true
		moved.emit(_start, at, 1.0)


func release(index: int, at: Vector2, canceled: bool) -> void:
	_fingers.erase(index)
	if not canceled and not _handled and _start.distance_to(at) < DRAG_THRESHOLD:
		tapped.emit(at)


func tick(delta: float) -> void:
	if _fingers.size() != 1 or _handled:
		return
	_elapsed += delta
	if _elapsed >= HOLD_SECONDS:
		_handled = true
		held.emit(_fingers.values()[0])


func cancel() -> void:
	_fingers.clear()

class_name TradeCardMotion
extends Control
## The outer card holds its list slot while the inner button slides or closes.

const LOCK_TIME := 0.5
const ENTER_TIME := 0.18
const CLOSE_TIME := 0.25
const DEAL_TIME := 0.08
const SLIDE_DISTANCE := 24.0
const LOCKED_ALPHA := 0.72

var button: Button
var dismiss_button: Button
var _deal_flash: Panel
var _remaining: float = 0.0
var _closing: bool = false
var _motion: Tween


func open() -> void:
	_deal_flash = Panel.new()
	_deal_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_deal_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deal_flash.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.GREEN, 0.32), UiTheme.GREEN, 1))
	_deal_flash.hide()
	button.add_child(_deal_flash)
	visibility_changed.connect(_on_visibility_changed)
	_lock(true)


func can_activate() -> bool:
	return not _closing and _remaining <= 0.0 and is_visible_in_tree()


func close(accepted: bool = false) -> void:
	if _closing:
		return
	_closing = true
	set_process(false)
	_set_input_locked(true)
	_stop_motion()
	UiJuice.reset(button)
	if Settings.reduce_motion or not is_visible_in_tree():
		_finish_close()
		return
	button.pivot_offset = button.size / 2.0
	_motion = _tween()
	if accepted:
		button.modulate.a = 1.0
		_deal_flash.show()
		_motion.tween_property(_deal_flash, "modulate:a", 0.0, DEAL_TIME)
	_motion.tween_property(button, "position:x", SLIDE_DISTANCE, CLOSE_TIME)
	_motion.parallel().tween_property(button, "scale", Vector2.ONE * 0.84, CLOSE_TIME)
	_motion.parallel().tween_property(button, "modulate:a", 0.0, CLOSE_TIME)
	_motion.tween_callback(_finish_close)


func _finish_close() -> void:
	# The next visible cards will move under the cursor as this slot disappears.
	var list: Node = get_parent()
	for index: int in range(get_index() + 1, list.get_child_count()):
		var next: TradeCardMotion = list.get_child(index) as TradeCardMotion
		if next != null and next.can_activate():
			next._lock(false)
	hide()
	queue_free()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_remaining = maxf(0.0, _remaining - delta)
	if _remaining <= 0.0:
		_set_input_locked(false)
		button.modulate.a = 1.0
		set_process(false)


func _lock(slide: bool) -> void:
	_remaining = LOCK_TIME
	_set_input_locked(true)
	set_process(true)
	if slide and is_visible_in_tree():
		_slide_in()
	else:
		button.modulate.a = LOCKED_ALPHA


func _on_visibility_changed() -> void:
	if _closing or _remaining <= 0.0:
		return
	_remaining = LOCK_TIME
	if is_visible_in_tree():
		_slide_in()


func _slide_in() -> void:
	_stop_motion()
	if Settings.reduce_motion:
		button.position.x = 0.0
		button.modulate.a = LOCKED_ALPHA
		return
	button.position.x = SLIDE_DISTANCE
	button.modulate.a = 0.0
	_motion = _tween()
	_motion.tween_property(button, "position:x", 0.0, ENTER_TIME)
	_motion.parallel().tween_property(button, "modulate:a", LOCKED_ALPHA, ENTER_TIME)


func _set_input_locked(locked: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if locked else Control.MOUSE_FILTER_IGNORE
	for control: Button in [button, dismiss_button]:
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE if locked else Control.MOUSE_FILTER_STOP
		if locked:
			control.set_meta(UiJuice.INPUT_LOCK, true)
		else:
			control.remove_meta(UiJuice.INPUT_LOCK)


func _tween() -> Tween:
	return create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _stop_motion() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null

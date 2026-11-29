class_name UiMotion
extends RefCounted
## Short, interruptible transitions. Alpha and centred scales leave the
## containers' layout and the viewport's content scale in charge of sizing.

const FADE_TIME := 0.18
const PROGRESS_TIME := 0.20
const SCALE_FADE_TIME := 0.24
const HOVER_SCALE := Vector2(1.03, 1.03)
const PRESS_SCALE := Vector2(0.97, 0.97)
const TWEEN_KEY := &"ui_motion_tween"
const CLOSING_KEY := &"ui_motion_closing"
const PROGRESS_KEY := &"ui_motion_progress"


static func bind_button(button: BaseButton) -> void:
	button.resized.connect(func() -> void: button.pivot_offset = button.size / 2.0)
	button.mouse_entered.connect(func() -> void: _rest_button(button))
	button.mouse_exited.connect(func() -> void: _rest_button(button))
	button.button_down.connect(func() -> void:
		if not button.disabled:
			_scale_button(button, PRESS_SCALE, 0.06))
	button.button_up.connect(func() -> void: _rest_button(button))
	button.visibility_changed.connect(func() -> void:
		if not button.is_visible_in_tree():
			_stop(button)
			button.scale = Vector2.ONE)


static func select_button(button: BaseButton) -> void:
	if button.disabled or not button.is_visible_in_tree():
		return
	var rest: Vector2 = HOVER_SCALE if button.is_hovered() else Vector2.ONE
	button.pivot_offset = button.size / 2.0
	var tween: Tween = _start(button)
	tween.tween_property(button, "scale", rest * 1.025, 0.06)
	tween.tween_property(button, "scale", rest, 0.12).set_trans(Tween.TRANS_BACK)


static func _rest_button(button: BaseButton) -> void:
	if button.is_visible_in_tree():
		var hovered: bool = button.is_hovered() and not button.disabled
		_scale_button(button, HOVER_SCALE if hovered else Vector2.ONE, 0.10)


static func _scale_button(button: BaseButton, target: Vector2, duration: float) -> void:
	button.pivot_offset = button.size / 2.0
	_start(button).tween_property(button, "scale", target, duration)


static func fade_in(control: Control, from_alpha: float = 0.0, delay: float = 0.0,
		from_scale: Vector2 = Vector2.ONE) -> void:
	control.remove_meta(CLOSING_KEY)
	control.modulate.a = from_alpha
	var tween: Tween = _start(control)
	var animate_scale: bool = from_scale != Vector2.ONE
	var duration: float = SCALE_FADE_TIME if animate_scale else FADE_TIME
	tween.tween_property(control, "modulate:a", 1.0, duration).set_delay(delay)
	if animate_scale:
		control.scale = from_scale
		tween.parallel().tween_property(control, "scale", Vector2.ONE, duration).set_delay(delay)


static func fade_in_item(item: Control, index: int) -> void:
	fade_in(item, 0.0, minf(0.06, float(index) * 0.01))


static func is_closing(control: Control) -> bool:
	return control.has_meta(CLOSING_KEY)


static func reveal(control: Control) -> void:
	if control.visible and not is_closing(control):
		return
	var from_alpha: float = control.modulate.a if control.visible else 0.0
	fade_in(control, from_alpha)
	control.show()


static func dismiss(control: Control, on_closed: Callable = Callable(),
		to_scale: Vector2 = Vector2.ONE) -> void:
	if not control.visible or is_closing(control):
		return
	control.set_meta(CLOSING_KEY, true)
	var tween: Tween = _start(control)
	var animate_scale: bool = to_scale != Vector2.ONE
	var duration: float = SCALE_FADE_TIME if animate_scale else FADE_TIME
	tween.tween_property(control, "modulate:a", 0.0, duration)
	if animate_scale:
		tween.parallel().tween_property(control, "scale", to_scale, duration)
	tween.tween_callback(func() -> void:
		control.remove_meta(CLOSING_KEY)
		control.modulate.a = 1.0
		control.hide()
		if animate_scale:
			control.scale = Vector2.ONE
		if on_closed.is_valid():
			on_closed.call())


## Avoid restarting a tween when the simulation is paused or the value is
## refreshed twice in one tick. Assign the initial value before a row fades in.
static func set_progress(bar: ProgressBar, value: float, reset: bool = false) -> void:
	var previous: float = float(bar.get_meta(PROGRESS_KEY, -1.0))
	if reset or not bar.is_visible_in_tree():
		_stop(bar)
		bar.set_value_no_signal(value)
	elif is_equal_approx(previous, value):
		return
	else:
		_start(bar).tween_property(bar, "value", value, PROGRESS_TIME)
	bar.set_meta(PROGRESS_KEY, value)


static func _start(control: Control) -> Tween:
	_stop(control)
	var tween: Tween = control.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	control.set_meta(TWEEN_KEY, tween)
	return tween


static func _stop(control: Control) -> void:
	if control.has_meta(TWEEN_KEY):
		var tween: Tween = control.get_meta(TWEEN_KEY)
		tween.kill()
		control.remove_meta(TWEEN_KEY)

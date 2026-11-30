class_name UiMotion
extends RefCounted
## Short, interruptible transitions. Alpha and centred scales leave the
## containers' layout and the viewport's content scale in charge of sizing.

const FADE_TIME := 0.18
const PROGRESS_TIME := 0.20
const TWEEN_KEY := &"ui_motion_tween"
const CLOSING_KEY := &"ui_motion_closing"
const PROGRESS_KEY := &"ui_motion_progress"


static func select_button(button: BaseButton) -> void:
	UiJuice.emphasize(button)


static func fade_in(control: Control, from_alpha: float = 0.0, delay: float = 0.0) -> void:
	if Settings.reduce_motion:
		_stop(control)
		control.modulate.a = 1.0
		return
	control.modulate.a = from_alpha
	_start(control).tween_property(control, "modulate:a", 1.0, FADE_TIME).set_delay(delay)


static func fade_in_item(item: Control, index: int) -> void:
	fade_in(item, 0.0, minf(0.06, float(index) * 0.01))


static func is_closing(control: Control) -> bool:
	return control.has_meta(CLOSING_KEY)


static func reveal(control: Control) -> void:
	if control.visible and not is_closing(control):
		return
	var from_alpha: float = control.modulate.a if control.visible else 0.0
	control.remove_meta(CLOSING_KEY)
	fade_in(control, from_alpha)
	control.show()


static func dismiss(control: Control, on_closed: Callable = Callable()) -> void:
	if not control.visible or is_closing(control):
		return
	if Settings.reduce_motion:
		_stop(control)
		_finish_dismiss(control, on_closed)
		return
	control.set_meta(CLOSING_KEY, true)
	var tween: Tween = _start(control)
	tween.tween_property(control, "modulate:a", 0.0, FADE_TIME)
	tween.tween_callback(_finish_dismiss.bind(control, on_closed))


static func _finish_dismiss(control: Control, on_closed: Callable) -> void:
	control.remove_meta(CLOSING_KEY)
	control.modulate.a = 1.0
	control.hide()
	if on_closed.is_valid():
		on_closed.call()


## Avoid restarting a tween when the simulation is paused or the value is
## refreshed twice in one tick. Assign the initial value before a row fades in.
static func set_progress(bar: ProgressBar, value: float, reset: bool = false) -> void:
	var previous: float = float(bar.get_meta(PROGRESS_KEY, -1.0))
	if reset or Settings.reduce_motion or not bar.is_visible_in_tree():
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

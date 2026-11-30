class_name UiJuice
extends RefCounted
## Button feedback shared by mouse, keyboard and shortcut actions.

const PRESS_TIME := 0.15
const SHAKE_TIME := 0.15
const SPARKLE_TIME := 0.42
const DOWN_KEY := &"button_feedback_down"
const INPUT_LOCK := &"feedback_input_locked"
const TWEEN_KEY := &"button_feedback_tween"
const SUCCESS_KEY := &"success_feedback_tween"


static func bind(button: BaseButton) -> void:
	button.button_down.connect(func() -> void:
		if not button.disabled and not button.has_meta(INPUT_LOCK):
			button.set_meta(DOWN_KEY, true)
			Sfx.click())
	button.pressed.connect(func() -> void:
		if button.has_meta(INPUT_LOCK):
			return
		if not button.has_meta(DOWN_KEY):
			Sfx.click()
		# Keep the full hit area until the native button confirms the press.
		_punch(button))
	button.button_up.connect(func() -> void: button.remove_meta(DOWN_KEY))
	button.mouse_entered.connect(func() -> void:
		if not button.disabled and not button.has_meta(INPUT_LOCK):
			Sfx.hover())
	button.gui_input.connect(func(event: InputEvent) -> void:
		if button.disabled and not button.has_meta(INPUT_LOCK) 				and event is InputEventMouseButton and event.pressed 				and event.button_index == MOUSE_BUTTON_LEFT:
			reject(button))
	button.resized.connect(func() -> void: button.pivot_offset = button.size / 2.0)
	button.visibility_changed.connect(func() -> void:
		if not button.is_visible_in_tree():
			reset(button)
			button.remove_meta.call_deferred(DOWN_KEY))


static func activate(button: BaseButton) -> void:
	Sfx.click()
	_punch(button)


static func _punch(button: BaseButton) -> void:
	if not _can_animate(button):
		return
	var tween: Tween = _start(button)
	button.scale = Vector2.ONE * 0.92
	tween.tween_property(button, "scale", Vector2.ONE * 1.05, PRESS_TIME * 0.4)
	tween.tween_property(button, "scale", Vector2.ONE, PRESS_TIME * 0.6)


static func reject(button: BaseButton) -> void:
	Sfx.thunk()
	if not _can_animate(button):
		return
	var tween: Tween = _start(button)
	for tilt: float in [-0.045, 0.045, -0.025, 0.0]:
		tween.tween_property(button, "rotation", tilt, SHAKE_TIME / 4.0)


static func emphasize(button: BaseButton) -> void:
	if not _can_animate(button) or button.disabled:
		return
	if button.has_meta(TWEEN_KEY):
		var current: Tween = button.get_meta(TWEEN_KEY)
		if current.is_running():
			return
	var tween: Tween = _start(button)
	tween.tween_property(button, "scale", Vector2.ONE * 1.025, 0.06)
	tween.tween_property(button, "scale", Vector2.ONE, 0.12)


## Success feedback for a confirmation label: a short gold glow and a few
## little coin sparkles. Errors stay still and red (see reject).
static func success(control: Control) -> void:
	if not _can_animate(control):
		return
	if control.has_meta(SUCCESS_KEY):
		var previous: Tween = control.get_meta(SUCCESS_KEY)
		previous.kill()
	var tween: Tween = control.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	control.set_meta(SUCCESS_KEY, tween)
	tween.tween_property(control, "modulate", Color(1.18, 1.12, 0.9), 0.08)
	tween.tween_property(control, "modulate", Color.WHITE, 0.2)
	tween.finished.connect(control.remove_meta.bind(SUCCESS_KEY))
	if Settings.reduce_motion:
		return
	var coin: Texture2D = UiTheme.icon("gold")
	if coin == null:
		return
	for i: int in 3:
		var spark := TextureRect.new()
		spark.texture = coin
		spark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		spark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spark.size = Vector2.ONE * 8.0
		spark.pivot_offset = spark.size / 2.0
		spark.position = Vector2(control.size.x * (0.2 + 0.3 * i) - 4.0, -2.0)
		control.add_child(spark)
		var fly: Tween = spark.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
		fly.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		fly.tween_property(spark, "position", spark.position + Vector2((i - 1) * 9.0, -18.0), SPARKLE_TIME)
		fly.tween_property(spark, "modulate:a", 0.0, SPARKLE_TIME)
		fly.tween_property(spark, "scale", Vector2.ONE * 0.35, SPARKLE_TIME)
		fly.chain().tween_callback(spark.queue_free)


static func reset(button: BaseButton) -> void:
	if button.has_meta(TWEEN_KEY):
		var tween: Tween = button.get_meta(TWEEN_KEY)
		tween.kill()
		button.remove_meta(TWEEN_KEY)
	button.scale = Vector2.ONE
	button.rotation = 0.0


static func _can_animate(button: Control) -> bool:
	return not Settings.reduce_motion and is_instance_valid(button) 		and button.is_inside_tree() and button.is_visible_in_tree() and not button.is_queued_for_deletion()


static func _start(button: BaseButton) -> Tween:
	reset(button)
	button.pivot_offset = button.size / 2.0
	var tween: Tween = button.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	button.set_meta(TWEEN_KEY, tween)
	tween.finished.connect(button.remove_meta.bind(TWEEN_KEY))
	return tween

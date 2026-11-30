extends ScreenPanel
## Shared title and pause settings. Changes apply immediately and persist.

var volume_slider: HSlider
var music_slider: HSlider
var sfx_slider: HSlider
var day_night_check: CheckButton
var mute_check: CheckButton
var graphics_menu: OptionButton
var _sliders: Dictionary[String, HSlider] = {}
var _checks: Dictionary[String, CheckButton] = {}
var _binding_buttons: Dictionary[String, Button] = {}
var _binding_status: Label
var _capturing: String = ""
var _dragging_scale: bool = false


func _init() -> void:
	super("Settings", Vector2(640, 600))
	name = "SettingsPanel"
	add_heading("Graphics")
	graphics_menu = OptionButton.new()
	graphics_menu.name = "GraphicsQuality"
	graphics_menu.tooltip_text = "Auto measures the first web session. Picking a preset restores its graphics defaults."
	graphics_menu.accessibility_name = "Graphics preset"
	graphics_menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for label: String in Settings.GRAPHICS_LABELS:
		graphics_menu.add_item(label)
	graphics_menu.add_item("Auto")
	graphics_menu.item_selected.connect(func(index: int) -> void: Settings.set_option("graphics_quality", index))
	content.add_child(graphics_menu)
	_check("shadows", "Shadows", "Sun shadows. Medium limits them to closer views.")
	_check("particles", "Particles", "Smoke, dust and other cosmetic particles.")
	_slider("scenery_density", "Scenery density", Settings.DENSITY_MIN, 1.0)
	_slider("render_scale", "Render scale", Settings.RENDER_SCALE_MIN, 1.0, "Resolution of the 3D map. The interface stays sharp.")
	day_night_check = _check("day_night", "Day / night cycle")

	add_heading("Audio")
	volume_slider = _slider("volume", "Master volume", 0.0, 1.0)
	volume_slider.name = "Volume"
	music_slider = _slider("music_volume", "Music", 0.0, 1.0)
	sfx_slider = _slider("sfx_volume", "Sound effects", 0.0, 1.0)
	_slider("ambience_volume", "Ambience", 0.0, 1.0, "Environmental sounds such as wind and town activity.")
	mute_check = _check("muted", "Mute sound")
	mute_check.name = "Mute"

	add_heading("Interface and camera")
	var ui_scale: HSlider = _slider("ui_scale", "UI scale", Settings.UI_SCALE_MIN, Settings.UI_SCALE_MAX)
	ui_scale.drag_started.connect(func() -> void: _dragging_scale = true)
	ui_scale.drag_ended.connect(func(changed_value: bool) -> void:
		_dragging_scale = false
		if changed_value:
			Settings.set_option("ui_scale", ui_scale.value))
	_slider("text_scale", "Text size", Settings.TEXT_SCALE_MIN, Settings.TEXT_SCALE_MAX, "Resize text independently of the interface.")
	_check("high_contrast", "High-contrast HUD")
	_check("accessible_palette", "Color-blind palette", "Use distinct lord colors and symbols, plus patterned route markers.")
	_check("wonder_camera", "Wonder completion camera", "Briefly fly to your town when it completes a wonder.")
	_check("reduce_motion", "Reduce motion", "Skip camera transitions and shake and reduce particle effects.")
	_check("edge_scroll", "Edge scroll")
	_slider("camera_speed", "Camera speed", Settings.CAMERA_SPEED_MIN, Settings.CAMERA_SPEED_MAX)
	_check("show_hotkeys", "Show hotkey labels", "Display current shortcuts on the action buttons.")
	_check("tips", "Advisor tips")
	_check("hide_hints", "Don’t show hints", "Hide the first-time hints that link to the encyclopedia.")

	add_heading("Keyboard shortcuts")
	_binding_status = add_text("")
	_binding_status.reparent(scroll.get_parent())
	_binding_status.hide()
	var reset := Button.new()
	reset.text = "Restore default shortcuts"
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(_reset_bindings)
	content.add_child(reset)
	_refresh()


func _ready() -> void:
	super()
	Settings.changed.connect(_refresh)
	scroll.resized.connect(_keep_binding_visible)


func _slider(key: String, title: String, lo: float, hi: float, tooltip: String = "") -> HSlider:
	var row := VBoxContainer.new()
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = 0.05
	slider.custom_minimum_size.y = 24.0
	slider.focus_mode = Control.FOCUS_ALL
	slider.accessibility_name = title
	slider.tooltip_text = tooltip
	slider.value_changed.connect(func(value: float) -> void:
		label.text = "%s  %d%%" % [title, roundi(value * 100.0)]
		if key != "ui_scale" or not _dragging_scale:
			Settings.set_option(key, value))
	slider.set_meta("value_label", label)
	slider.set_meta("title", title)
	row.add_child(label)
	row.add_child(slider)
	content.add_child(row)
	_sliders[key] = slider
	return slider


func _check(key: String, title: String, tooltip: String = "") -> CheckButton:
	var check := CheckButton.new()
	check.name = key.to_pascal_case()
	check.text = title
	check.tooltip_text = tooltip
	check.toggled.connect(func(on: bool) -> void: Settings.set_option(key, on))
	content.add_child(check)
	_checks[key] = check
	return check


func _binding_row(action: String) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = Keybinds.description(action)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var button := Button.new()
	button.name = "Bind_" + action
	button.custom_minimum_size.x = 108.0
	button.accessibility_name = "Change shortcut for " + label.text
	button.disabled = action == "back_out"
	button.tooltip_text = "Escape always goes back." if button.disabled else ""
	button.pressed.connect(_begin_capture.bind(action))
	row.add_child(button)
	_binding_buttons[action] = button
	content.add_child(row)


func _refresh() -> void:
	graphics_menu.select(Settings.graphics_preset)
	graphics_menu.set_item_text(Settings.AUTO, "Auto · %s" % Settings.GRAPHICS_LABELS[Settings.graphics_quality] 		if Settings.graphics_preset == Settings.AUTO else "Auto")
	for key: String in _checks:
		var on: bool
		match key:
			"shadows": on = Settings.shadows_enabled()
			"particles": on = Settings.particles_enabled()
			_: on = bool(Settings.get(key))
		_checks[key].set_pressed_no_signal(on)
	for key: String in _sliders:
		var slider: HSlider = _sliders[key]
		var value: float
		match key:
			"scenery_density": value = Settings.scenery_density()
			"render_scale": value = Settings.render_scale()
			_: value = float(Settings.get(key))
		if key != "ui_scale" or not _dragging_scale:
			slider.set_value_no_signal(value)
		var label: Label = slider.get_meta("value_label")
		label.text = "%s  %d%%" % [slider.get_meta("title"), roundi(slider.value * 100.0)]
	var defaults: Dictionary = Keybinds.defaults()
	for action: String in _binding_buttons:
		var code: int = Keybinds.code_for(action, defaults[action])
		_binding_buttons[action].text = "Press a key" if action == _capturing else OS.get_keycode_string(code)


func _begin_capture(action: String) -> void:
	_capturing = action
	_binding_status.show()
	_binding_status.text = "Press a new key for %s. Escape cancels." % Keybinds.description(action)
	_refresh()


func _keep_binding_visible() -> void:
	if not _capturing.is_empty():
		scroll.ensure_control_visible.call_deferred(_binding_buttons[_capturing])


func _input(event: InputEvent) -> void:
	if _capturing.is_empty() or not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	var key: InputEventKey = event
	if key.keycode == KEY_ESCAPE:
		_finish_capture("Shortcut change canceled.")
		return
	if key.alt_pressed or key.ctrl_pressed or key.meta_pressed or key.shift_pressed:
		_binding_status.text = "Choose a single key without modifiers."
		return
	var error: String = Settings.rebind(_capturing, key.keycode)
	if error.is_empty():
		_finish_capture("Shortcut saved.")
	else:
		_binding_status.text = error


func _finish_capture(message: String) -> void:
	_capturing = ""
	_binding_status.text = message
	_binding_status.visible = not message.is_empty()
	_refresh()


func _reset_bindings() -> void:
	Settings.reset_bindings()
	_finish_capture("Default shortcuts restored.")


func open() -> void:
	if _binding_buttons.is_empty():
		var defaults: Dictionary = Keybinds.defaults()
		for action: String in defaults:
			_binding_row(action)
	_finish_capture("")
	super()


func close() -> void:
	_finish_capture("")
	super()

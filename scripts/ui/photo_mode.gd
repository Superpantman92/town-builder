class_name PhotoMode
extends CanvasLayer
## Owns the pause menu's free camera and captures the viewport after hiding its controls.

const MOVE_SPEED := 48.0
const LOOK_SPEED := 0.004

var active: bool = false
var rig: CameraRig
var atmosphere: Atmosphere
var hud: CanvasLayer
var _panel: PanelContainer
var _phase: HSlider
var _hour: Label
var _status: Label
var _depth: CheckButton
var _original_attributes: CameraAttributes
var _photo_attributes: CameraAttributesPractical
var _hud_was_visible: bool
var _looking: bool
var _touch_index: int = -1
var _saving: bool
var _held_directions: Dictionary[String, Vector3] = {}


func _ready() -> void:
	name = "PhotoMode"
	layer = 20
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	add_child(root)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_top = -14.0
	_panel.offset_bottom = -14.0
	root.add_child(_panel)
	var column := VBoxContainer.new()
	_panel.add_child(column)
	var title := Label.new()
	title.text = "Photo mode"
	title.theme_type_variation = "Heading"
	column.add_child(title)
	var controls := Label.new()
	controls.text = "WASD to fly  ·  Q / E to rise or descend\nRight-drag to look  ·  Scroll to dolly"
	if TouchMap.available():
		controls.text = "Drag to aim  ·  Hold a direction to move"
		_add_touch_controls(column)
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_theme_font_size_override("font_size", 12)
	column.add_child(controls)
	var time_row := HBoxContainer.new()
	column.add_child(time_row)
	var time_label := Label.new()
	time_label.text = "Time of day"
	time_row.add_child(time_label)
	_phase = HSlider.new()
	_phase.name = "TimeOfDay"
	_phase.accessibility_name = "Time of day"
	_phase.max_value = 1439.0
	_phase.step = 1.0
	_phase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_phase.custom_minimum_size.x = 64.0
	_phase.value_changed.connect(_preview_time)
	time_row.add_child(_phase)
	_hour = Label.new()
	_hour.custom_minimum_size.x = 54.0
	time_row.add_child(_hour)
	_depth = CheckButton.new()
	_depth.name = "DepthOfField"
	_depth.text = "Depth of field"
	_depth.disabled = not depth_supported()
	_depth.tooltip_text = "Requires the Forward+ or Mobile renderer." if _depth.disabled else "Soften distant scenery."
	_depth.toggled.connect(_set_depth)
	column.add_child(_depth)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	var back := Button.new()
	back.name = "ExitPhoto"
	back.text = "Back"
	back.pressed.connect(close)
	buttons.add_child(back)
	var save := Button.new()
	save.name = "SavePhoto"
	save.text = "Download PNG" if OS.has_feature("web") else "Save PNG"
	save.theme_type_variation = "GoldButton"
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_png)
	buttons.add_child(save)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 12)
	_status.hide()
	column.add_child(_status)
	root.resized.connect(_fit.bind(root))
	_fit(root)
	hide()


func _fit(root: Control) -> void:
	var half_width: float = clampf(root.size.x * 0.5 - 10.0, 1.0, 195.0)
	_panel.offset_left = -half_width
	_panel.offset_right = half_width


func open() -> void:
	if active or not rig.begin_presentation():
		return
	active = true
	_hud_was_visible = hud.visible
	hud.hide()
	_original_attributes = rig.camera.attributes
	_depth.set_pressed_no_signal(false)
	_status.hide()
	_phase.set_value_no_signal(DayNight.phase(Game.clock) * 1440.0)
	_preview_time(_phase.value)
	show()


func close() -> void:
	if not active or _saving:
		return
	active = false
	_looking = false
	_touch_index = -1
	_held_directions.clear()
	hide()
	rig.camera.attributes = _original_attributes
	rig.end_presentation()
	atmosphere.set_preview_phase(-1.0)
	hud.visible = _hud_was_visible


func _exit_tree() -> void:
	if active and is_instance_valid(atmosphere) and atmosphere.is_inside_tree():
		atmosphere.set_preview_phase(-1.0)


func _preview_time(minutes: float) -> void:
	_hour.text = "%02d:%02d" % [int(minutes) / 60, int(minutes) % 60]
	atmosphere.set_preview_phase(minutes / 1440.0)


static func depth_supported() -> bool:
	return RenderingServer.get_current_rendering_method() in ["forward_plus", "mobile"]


func _set_depth(enabled: bool) -> void:
	if not active or not depth_supported():
		return
	if not enabled:
		rig.camera.attributes = _original_attributes
		return
	if _photo_attributes == null:
		_photo_attributes = CameraAttributesPractical.new()
		_photo_attributes.dof_blur_far_enabled = true
		_photo_attributes.dof_blur_far_distance = 55.0
		_photo_attributes.dof_blur_far_transition = 55.0
		_photo_attributes.dof_blur_amount = 0.18
	rig.camera.attributes = _photo_attributes


func _add_touch_controls(column: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	column.add_child(row)
	var directions: Dictionary[String, Vector3] = {"Left": Vector3.LEFT, "Ahead": Vector3.FORWARD,
		"Back": Vector3.BACK, "Right": Vector3.RIGHT, "Rise": Vector3.UP, "Drop": Vector3.DOWN}
	for label: String in directions:
		var direction: Vector3 = directions[label]
		var button := Button.new()
		button.text = label
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.button_down.connect(func() -> void: _held_directions[label] = direction)
		button.button_up.connect(func() -> void: _held_directions.erase(label))
		row.add_child(button)


func _process(delta: float) -> void:
	if not active or _saving:
		return
	var motion: Vector3 = Vector3.ZERO
	for direction: Vector3 in _held_directions.values():
		motion += direction
	var speed: float = MOVE_SPEED * Settings.camera_speed
	if DisplayServer.window_is_focused():
		motion.x += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		motion.z += float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
		motion.y += float(Input.is_physical_key_pressed(KEY_Q)) - float(Input.is_physical_key_pressed(KEY_E))
		if Input.is_key_pressed(KEY_SHIFT):
			speed *= 2.0
	if motion != Vector3.ZERO:
		var flat_basis := Basis(Vector3.UP, rig.camera.rotation.y)
		_move(flat_basis * motion.normalized() * speed * delta)


func _move(delta: Vector3) -> void:
	var target: Vector3 = rig.camera.global_position + delta
	var edge: float = rig.bounds * 1.55
	rig.camera.global_position = target.clamp(Vector3(-edge, 2.5, -edge), Vector3(edge, rig.max_distance, edge))


func _look(relative: Vector2) -> void:
	var camera: Camera3D = rig.camera
	var rotation: Vector3 = camera.rotation
	rotation.x = clampf(rotation.x - relative.y * LOOK_SPEED, -1.53, 0.83)
	rotation.y -= relative.x * LOOK_SPEED
	camera.rotation = rotation


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_looking = false
	elif event is InputEventScreenTouch and not event.pressed and event.index == _touch_index:
		_touch_index = -1
	elif event is InputEventMouseMotion and _looking:
		_look(event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_look(event.relative)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not active or _saving:
		return
	if event is InputEventScreenTouch and event.pressed and _touch_index < 0:
		_touch_index = event.index
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				_looking = true
			MOUSE_BUTTON_WHEEL_UP:
				_move(-rig.camera.global_basis.z * 6.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				_move(rig.camera.global_basis.z * 6.0)
			_:
				return
	else:
		return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_looking = false
		_touch_index = -1
		_held_directions.clear()


func _save_png() -> void:
	if _saving or not active or DisplayServer.get_name() == "headless":
		return
	_saving = true
	hide()
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	show()
	_saving = false
	if image == null or image.is_empty():
		_show_status("Could not capture the view.")
		return
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-")
	var file_name: String = "Lumbria-%s.png" % stamp
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(image.save_png_to_buffer(), file_name, "image/png")
		_show_status("PNG download started.")
	else:
		var folder: String = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
		var path: String = folder.path_join(file_name) if DirAccess.dir_exists_absolute(folder) else "user://" + file_name
		var result: Error = image.save_png(path)
		if result != OK and not path.begins_with("user://"):
			path = "user://" + file_name
			result = image.save_png(path)
		_show_status("Saved " + ProjectSettings.globalize_path(path) if result == OK else "Could not save the PNG.")


func _show_status(message: String) -> void:
	_status.text = message
	_status.show()

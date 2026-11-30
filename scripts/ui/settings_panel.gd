extends ScreenPanel
## Settings (C3): volume, UI scale 80-150% (scales the whole UI through the
## root window's content scale), edge scroll, show hotkeys on buttons, and
## the keybind list. Changes apply at once and persist (Settings autoload).

var volume_slider: HSlider
var music_slider: HSlider
var sfx_slider: HSlider
var day_night_check: CheckButton
var _music_label: Label
var _sfx_label: Label
var mute_check: CheckButton
var scale_slider: HSlider
var edge_check: CheckButton
var hotkeys_check: CheckButton
var motion_check: CheckButton
var tips_check: CheckButton
var graphics_menu: OptionButton
var _scale_label: Label
var _volume_label: Label
var _dragging: bool = false


func _init() -> void:
	super("Settings", Vector2(640, 600))
	name = "SettingsPanel"
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	content.add_child(grid)
	_volume_label = Label.new()
	volume_slider = _slider(grid, "Volume", 0.0, 1.0, 0.05, Settings.volume, _volume_label)
	volume_slider.name = "Volume"
	volume_slider.tooltip_text = "Master volume for the game and UI sounds"
	volume_slider.value_changed.connect(func(v: float) -> void:
		Settings.set_option("volume", v)
		_refresh_labels())
	_music_label = Label.new()
	music_slider = _slider(grid, "Music", 0.0, 1.0, 0.05, Settings.music_volume, _music_label)
	music_slider.name = "MusicVolume"
	music_slider.tooltip_text = "Adaptive music volume (calm, tension, battle themes)"
	music_slider.value_changed.connect(func(v: float) -> void:
		Settings.set_option("music_volume", v)
		_refresh_labels())
	_sfx_label = Label.new()
	sfx_slider = _slider(grid, "Sound effects", 0.0, 1.0, 0.05, Settings.sfx_volume, _sfx_label)
	sfx_slider.name = "SfxVolume"
	sfx_slider.tooltip_text = "Interface, battle and ambient sound volume"
	sfx_slider.value_changed.connect(func(v: float) -> void:
		Settings.set_option("sfx_volume", v)
		_refresh_labels())
	_scale_label = Label.new()
	scale_slider = _slider(grid, "UI scale", Settings.UI_SCALE_MIN, Settings.UI_SCALE_MAX, 0.05, Settings.ui_scale, _scale_label)
	scale_slider.name = "UiScale"
	scale_slider.tooltip_text = "Size of every panel, button and text (80% to 150%)"
	# Apply on release so the slider doesn't jump under the cursor while dragging.
	scale_slider.drag_started.connect(func() -> void: _dragging = true)
	scale_slider.drag_ended.connect(func(_changed: bool) -> void:
		_dragging = false
		Settings.set_option("ui_scale", scale_slider.value))
	scale_slider.value_changed.connect(func(v: float) -> void:
		_refresh_labels()
		if not _dragging:
			Settings.set_option("ui_scale", v))
	mute_check = CheckButton.new()
	mute_check.name = "Mute"
	mute_check.text = "Mute sound"
	mute_check.tooltip_text = "Mute all sound and keep the volume setting"
	mute_check.button_pressed = Settings.muted
	mute_check.toggled.connect(func(on: bool) -> void: Settings.set_option("muted", on))
	content.add_child(mute_check)
	edge_check = CheckButton.new()
	edge_check.name = "EdgeScroll"
	edge_check.text = "Edge scroll (pan when the mouse touches the screen edge)"
	edge_check.button_pressed = Settings.edge_scroll
	edge_check.focus_mode = Control.FOCUS_NONE
	edge_check.toggled.connect(func(on: bool) -> void: Settings.set_option("edge_scroll", on))
	content.add_child(edge_check)
	hotkeys_check = CheckButton.new()
	hotkeys_check.name = "ShowHotkeys"
	hotkeys_check.text = "Show hotkey letters on buttons (tooltips always show them)"
	hotkeys_check.button_pressed = Settings.show_hotkeys
	hotkeys_check.focus_mode = Control.FOCUS_NONE
	hotkeys_check.toggled.connect(func(on: bool) -> void: Settings.set_option("show_hotkeys", on))
	content.add_child(hotkeys_check)
	motion_check = CheckButton.new()
	motion_check.name = "ReduceMotion"
	motion_check.text = "Reduce motion"
	motion_check.tooltip_text = "Show interface changes immediately and disable battle camera shake"
	motion_check.set_pressed_no_signal(Settings.reduce_motion)
	motion_check.toggled.connect(func(on: bool) -> void: Settings.set_option("reduce_motion", on))
	content.add_child(motion_check)
	tips_check = CheckButton.new()
	tips_check.name = "Tips"
	tips_check.text = "Advisor tips"
	tips_check.tooltip_text = "One-time advisor tips for armies, terrain, the market and more (the grain warning always shows)"
	tips_check.focus_mode = Control.FOCUS_NONE
	tips_check.set_pressed_no_signal(Settings.tips)
	tips_check.toggled.connect(func(on: bool) -> void: Settings.set_option("tips", on))
	content.add_child(tips_check)
	day_night_check = CheckButton.new()
	day_night_check.name = "DayNight"
	day_night_check.text = "Day / night cycle"
	day_night_check.tooltip_text = "Slow cosmetic day and night lighting on the map (no effect on the rules)"
	day_night_check.focus_mode = Control.FOCUS_NONE
	day_night_check.set_pressed_no_signal(Settings.day_night)
	day_night_check.toggled.connect(func(on: bool) -> void: Settings.set_option("day_night", on))
	content.add_child(day_night_check)
	var graphics_label := Label.new()
	graphics_label.text = "Graphics quality"
	grid.add_child(graphics_label)
	graphics_menu = OptionButton.new()
	graphics_menu.name = "GraphicsQuality"
	for label: String in Settings.GRAPHICS_LABELS:
		graphics_menu.add_item(label)
	graphics_menu.select(Settings.graphics_quality)
	graphics_menu.item_selected.connect(func(index: int) -> void: Settings.set_option("graphics_quality", index))
	grid.add_child(graphics_menu)
	add_heading("Keybinds")
	content.add_child(Keybinds.build_grid())
	_refresh_labels()


func _slider(grid: GridContainer, text: String, lo: float, hi: float, step: float, value: float, value_label: Label) -> HSlider:
	var l := Label.new()
	l.text = text
	grid.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(300, 24)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(s)
	value_label.custom_minimum_size = Vector2(56, 0)
	grid.add_child(value_label)
	return s


func _refresh_labels() -> void:
	_volume_label.text = "%d%%" % roundi(volume_slider.value * 100.0)
	_scale_label.text = "%d%%" % roundi(scale_slider.value * 100.0)
	_music_label.text = "%d%%" % roundi(music_slider.value * 100.0)
	_sfx_label.text = "%d%%" % roundi(sfx_slider.value * 100.0)


func open() -> void:
	volume_slider.set_value_no_signal(Settings.volume)
	mute_check.set_pressed_no_signal(Settings.muted)
	music_slider.set_value_no_signal(Settings.music_volume)
	sfx_slider.set_value_no_signal(Settings.sfx_volume)
	day_night_check.set_pressed_no_signal(Settings.day_night)
	scale_slider.set_value_no_signal(Settings.ui_scale)
	edge_check.set_pressed_no_signal(Settings.edge_scroll)
	hotkeys_check.set_pressed_no_signal(Settings.show_hotkeys)
	motion_check.set_pressed_no_signal(Settings.reduce_motion)
	tips_check.set_pressed_no_signal(Settings.tips)
	graphics_menu.select(Settings.graphics_quality)
	_refresh_labels()
	super()

extends Node
## Player options persisted to user://settings.cfg.

signal changed

enum GraphicsQuality { LOW, MEDIUM, HIGH }
const AUTO := 3
const GRAPHICS_LABELS: Array[String] = ["Low", "Medium", "High"]
const MSAA: Array[Viewport.MSAA] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
const ACTOR_CAPS: Array[int] = [1, 2, 3]
const PARTICLE_SCALES: Array[float] = [0.35, 0.7, 1.0]
const SCENERY_DENSITIES: Array[float] = [0.5, 0.75, 1.0]
const RENDER_SCALES: Array[float] = [0.8, 0.9, 1.0]
const GRAPHICS_WARMUP_SECONDS := 1.0
const GRAPHICS_SAMPLE_SECONDS := 3.0
const GRAPHICS_MEDIUM_FPS := 40.0
const GRAPHICS_HIGH_FPS := 55.0
const PATH := "user://settings.cfg"
const MUSIC_BUS := &"Music"
const SFX_BUS := &"SFX"
const AMBIENCE_BUS := &"Ambience"
const UI_SCALE_MIN := 0.8
const UI_SCALE_MAX := 1.5
const TEXT_SCALE_MIN := 0.9
const TEXT_SCALE_MAX := 1.25
const CAMERA_SPEED_MIN := 0.5
const CAMERA_SPEED_MAX := 2.0
const DENSITY_MIN := 0.25
const RENDER_SCALE_MIN := 0.5

var volume: float = 0.8
var music_volume: float = 0.6
var sfx_volume: float = 1.0
var ambience_volume: float = 1.0
var muted: bool = false
var day_night: bool = true
var ui_scale: float = 1.0
var text_scale: float = 1.0
var high_contrast: bool = false
var accessible_palette: bool = false
var edge_scroll: bool = true
var camera_speed: float = 1.0
var show_hotkeys: bool = true
var reduce_motion: bool = false
var wonder_camera: bool = false
var tips: bool = true
var hide_hints: bool = false
var guided_done: bool = false

## The chosen preset and the effective tier are separate when Auto is selected.
var graphics_preset: int = AUTO
var graphics_quality: GraphicsQuality = GraphicsQuality.HIGH
var _auto_quality: int = -1
var _graphics_elapsed: float = 0.0
var _graphics_sample_time: float = 0.0
var _graphics_frames: int = 0
var _graphics_previous_us: int = 0
## Missing keys inherit the preset's values.
var graphics_overrides: Dictionary = {}
var bindings: Dictionary[String, int] = {}
var path: String = PATH
var _accessibility: UiAccessibility


func _ready() -> void:
	load_settings()
	_accessibility = UiAccessibility.new()
	add_child(_accessibility)
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	volume = clampf(float(cfg.get_value("audio", "volume", volume)), 0.0, 1.0)
	muted = bool(cfg.get_value("audio", "muted", false))
	music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	ambience_volume = clampf(float(cfg.get_value("audio", "ambience", 1.0)), 0.0, 1.0)
	day_night = bool(cfg.get_value("graphics", "day_night", day_night))
	ui_scale = clampf(float(cfg.get_value("ui", "scale", ui_scale)), UI_SCALE_MIN, UI_SCALE_MAX)
	text_scale = clampf(float(cfg.get_value("ui", "text_scale", 1.0)), TEXT_SCALE_MIN, TEXT_SCALE_MAX)
	high_contrast = bool(cfg.get_value("ui", "high_contrast", false))
	accessible_palette = bool(cfg.get_value("ui", "accessible_palette", false))
	edge_scroll = bool(cfg.get_value("ui", "edge_scroll", edge_scroll))
	camera_speed = clampf(float(cfg.get_value("ui", "camera_speed", 1.0)), CAMERA_SPEED_MIN, CAMERA_SPEED_MAX)
	show_hotkeys = bool(cfg.get_value("ui", "show_hotkeys", show_hotkeys))
	reduce_motion = bool(cfg.get_value("ui", "reduce_motion", false))
	wonder_camera = bool(cfg.get_value("ui", "wonder_camera", false))
	tips = bool(cfg.get_value("ui", "tips", true))
	hide_hints = bool(cfg.get_value("ui", "hide_hints", false))
	guided_done = bool(cfg.get_value("ui", "guided_done", false))
	# Older files stored an explicit Low/Medium/High quality in this same field.
	graphics_preset = clampi(int(cfg.get_value("graphics", "quality", AUTO)), GraphicsQuality.LOW, AUTO)
	_auto_quality = clampi(int(cfg.get_value("graphics", "auto_quality", -1)), -1, GraphicsQuality.HIGH)
	_resolve_preset()
	_reset_sampler()
	graphics_overrides.clear()
	for key: String in ["shadows", "particles", "scenery_density", "render_scale"]:
		if cfg.has_section_key("graphics", key):
			_set_graphics_override(key, cfg.get_value("graphics", key))
	bindings.clear()
	if cfg.has_section("bindings"):
		var defaults: Dictionary = Keybinds.defaults()
		var saved: Dictionary[String, int] = {}
		for action: String in cfg.get_section_keys("bindings"):
			saved[action] = int(cfg.get_value("bindings", action))
		for action: String in saved:
			if not Keybinds.binding_error(action, saved[action], saved, defaults).is_empty():
				return
		bindings = saved


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "ambience", ambience_volume)
	cfg.set_value("graphics", "day_night", day_night)
	cfg.set_value("graphics", "quality", graphics_preset)
	if _auto_quality >= 0:
		cfg.set_value("graphics", "auto_quality", _auto_quality)
	for key: String in graphics_overrides:
		cfg.set_value("graphics", key, graphics_overrides[key])
	cfg.set_value("ui", "scale", ui_scale)
	cfg.set_value("ui", "text_scale", text_scale)
	cfg.set_value("ui", "high_contrast", high_contrast)
	cfg.set_value("ui", "accessible_palette", accessible_palette)
	cfg.set_value("ui", "edge_scroll", edge_scroll)
	cfg.set_value("ui", "camera_speed", camera_speed)
	cfg.set_value("ui", "show_hotkeys", show_hotkeys)
	cfg.set_value("ui", "reduce_motion", reduce_motion)
	cfg.set_value("ui", "wonder_camera", wonder_camera)
	cfg.set_value("ui", "tips", tips)
	cfg.set_value("ui", "hide_hints", hide_hints)
	cfg.set_value("ui", "guided_done", guided_done)
	for action: String in bindings:
		cfg.set_value("bindings", action, bindings[action])
	cfg.save(path)


func set_option(key: String, value: Variant) -> void:
	match key:
		"volume", "music_volume", "sfx_volume", "ambience_volume":
			set(key, clampf(float(value), 0.0, 1.0))
		"muted", "day_night", "edge_scroll", "show_hotkeys", "reduce_motion", "wonder_camera", "tips", "hide_hints", "guided_done", "high_contrast", "accessible_palette":
			set(key, bool(value))
		"ui_scale":
			ui_scale = clampf(snappedf(float(value), 0.05), UI_SCALE_MIN, UI_SCALE_MAX)
		"text_scale":
			text_scale = clampf(snappedf(float(value), 0.05), TEXT_SCALE_MIN, TEXT_SCALE_MAX)
		"camera_speed":
			camera_speed = clampf(float(value), CAMERA_SPEED_MIN, CAMERA_SPEED_MAX)
		"graphics_quality":
			graphics_preset = clampi(int(value), GraphicsQuality.LOW, AUTO)
			graphics_overrides.clear()
			_resolve_preset()
			_reset_sampler()
		"shadows", "particles", "scenery_density", "render_scale":
			_set_graphics_override(key, value)
		_:
			push_warning("Unknown setting %s" % key)
			return
	apply()
	save_settings()


func _set_graphics_override(key: String, value: Variant) -> void:
	match key:
		"shadows", "particles":
			graphics_overrides[key] = bool(value)
		"scenery_density":
			graphics_overrides[key] = clampf(float(value), DENSITY_MIN, 1.0)
		"render_scale":
			graphics_overrides[key] = clampf(float(value), RENDER_SCALE_MIN, 1.0)


func _resolve_preset() -> void:
	var tier: int = graphics_preset
	if tier == AUTO:
		tier = _auto_quality if _auto_quality >= 0 else GraphicsQuality.HIGH
	graphics_quality = tier as GraphicsQuality


func apply() -> void:
	ensure_buses()
	_apply_volume(&"Master", volume, muted)
	_apply_volume(MUSIC_BUS, music_volume)
	_apply_volume(SFX_BUS, sfx_volume)
	_apply_volume(AMBIENCE_BUS, ambience_volume)
	if is_inside_tree():
		var root: Window = get_tree().root
		root.content_scale_factor = ui_scale
		root.msaa_3d = MSAA[graphics_quality]
		root.scaling_3d_scale = render_scale()
		if _accessibility != null:
			_accessibility.refresh()
	changed.emit()


static func _apply_volume(bus: StringName, level: float, mute: bool = false) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(level, 0.0001)))
	AudioServer.set_bus_mute(index, mute or level <= 0.001)


static func ensure_buses() -> void:
	for bus_name: StringName in [MUSIC_BUS, SFX_BUS, AMBIENCE_BUS]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var i: int = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, &"Master")


func render_scale() -> float:
	return float(graphics_overrides.get("render_scale", RENDER_SCALES[graphics_quality]))


func scenery_density() -> float:
	return float(graphics_overrides.get("scenery_density", SCENERY_DENSITIES[graphics_quality]))


func shadows_enabled(strategic: bool = false) -> bool:
	var from_preset: bool = graphics_quality == GraphicsQuality.HIGH or (graphics_quality == GraphicsQuality.MEDIUM and not strategic)
	return bool(graphics_overrides.get("shadows", from_preset))


func particles_enabled() -> bool:
	return bool(graphics_overrides.get("particles", true))


func ambient_actor_cap() -> int:
	return ACTOR_CAPS[graphics_quality]


func particle_count(full_count: int) -> int:
	var motion_scale: float = 0.5 if reduce_motion else 1.0
	return maxi(1, roundi(full_count * PARTICLE_SCALES[graphics_quality] * motion_scale))


func rebind(action: String, code: int) -> String:
	var defaults: Dictionary = Keybinds.defaults()
	var error: String = Keybinds.binding_error(action, code, bindings, defaults)
	if not error.is_empty():
		return error
	if code == int(defaults[action]):
		bindings.erase(action)
	else:
		bindings[action] = code
	save_settings()
	changed.emit()
	return ""


func reset_bindings() -> void:
	bindings.clear()
	save_settings()
	changed.emit()


static func pick_graphics_quality(fps: float) -> GraphicsQuality:
	if fps < GRAPHICS_MEDIUM_FPS:
		return GraphicsQuality.LOW
	if fps < GRAPHICS_HIGH_FPS:
		return GraphicsQuality.MEDIUM
	return GraphicsQuality.HIGH


func web_graphics_pending() -> bool:
	return OS.has_feature("web") and graphics_preset == AUTO and _auto_quality < 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_graphics_previous_us = 0


## Sample the first active web view. Wall-clock time includes rendering.
func sample_web_graphics(active: bool) -> void:
	if not web_graphics_pending():
		return
	var now: int = Time.get_ticks_usec()
	if active and _graphics_previous_us > 0:
		_sample_graphics_frame((now - _graphics_previous_us) / 1000000.0)
	_graphics_previous_us = now if active else 0


func _sample_graphics_frame(seconds: float) -> void:
	if graphics_preset != AUTO or _auto_quality >= 0 or seconds <= 0.0:
		return
	if _graphics_elapsed < GRAPHICS_WARMUP_SECONDS:
		_graphics_elapsed += seconds
		return
	_graphics_sample_time += seconds
	_graphics_frames += 1
	if _graphics_sample_time >= GRAPHICS_SAMPLE_SECONDS:
		_auto_quality = pick_graphics_quality(_graphics_frames / _graphics_sample_time)
		_resolve_preset()
		apply()
		save_settings()


func _reset_sampler() -> void:
	_graphics_elapsed = 0.0
	_graphics_sample_time = 0.0
	_graphics_frames = 0
	_graphics_previous_us = 0

extends Node
## `Settings` autoload: player options persisted to user://settings.cfg
## (docs/PHASE_C_ADDENDUM.md C3). Volume drives the Master bus, UI scale the
## root window's content_scale_factor (scales every 2D control, menus and
## match UI alike, from 80% to 150%), plus edge scroll and hotkey letters.

signal changed

enum GraphicsQuality { LOW, MEDIUM, HIGH }

const GRAPHICS_LABELS: Array[String] = ["Low", "Medium", "High"]
const MSAA: Array[Viewport.MSAA] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
const ACTOR_CAPS: Array[int] = [1, 2, 3]
const PARTICLE_SCALES: Array[float] = [0.35, 0.7, 1.0]
const GRAPHICS_WARMUP_SECONDS := 1.0
const GRAPHICS_SAMPLE_SECONDS := 3.0
const GRAPHICS_MIN_FPS := 40.0
const PATH := "user://settings.cfg"
const MUSIC_BUS := &"Music"
const SFX_BUS := &"SFX"
const UI_SCALE_MIN := 0.8
const UI_SCALE_MAX := 1.5

var volume: float = 0.8
## Issue #177: Music and SFX bus volumes (both under Master, so Mute and the
## master volume still silence everything).
var music_volume: float = 0.6
var sfx_volume: float = 1.0
## Issue #177: the slow visual day / night cycle (purely cosmetic).
var day_night: bool = true
var muted: bool = false
var ui_scale: float = 1.0
var edge_scroll: bool = true
var show_hotkeys: bool = true
var reduce_motion: bool = false
## Issue #167: contextual advisor tips (the grain warning always shows).
var tips: bool = true
## Issue #167: the guided first match was finished or skipped once.
var guided_done: bool = false
var graphics_quality: GraphicsQuality = GraphicsQuality.HIGH
var _graphics_chosen: bool = false
var _graphics_sample_complete: bool = false
var _graphics_elapsed: float = 0.0
var _graphics_sample_time: float = 0.0
var _graphics_frames: int = 0
var _graphics_previous_us: int = 0
## Where settings are read from / written to (tests point it elsewhere).
var path: String = PATH


func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	volume = clampf(float(cfg.get_value("audio", "volume", volume)), 0.0, 1.0)
	muted = bool(cfg.get_value("audio", "muted", false))
	music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	day_night = bool(cfg.get_value("graphics", "day_night", day_night))
	ui_scale = clampf(float(cfg.get_value("ui", "scale", ui_scale)), UI_SCALE_MIN, UI_SCALE_MAX)
	edge_scroll = bool(cfg.get_value("ui", "edge_scroll", edge_scroll))
	show_hotkeys = bool(cfg.get_value("ui", "show_hotkeys", show_hotkeys))
	reduce_motion = bool(cfg.get_value("ui", "reduce_motion", false))
	tips = bool(cfg.get_value("ui", "tips", true))
	guided_done = bool(cfg.get_value("ui", "guided_done", false))
	_graphics_chosen = cfg.has_section_key("graphics", "quality")
	graphics_quality = clampi(int(cfg.get_value("graphics", "quality", GraphicsQuality.HIGH)),
		GraphicsQuality.LOW, GraphicsQuality.HIGH) as GraphicsQuality


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("graphics", "day_night", day_night)
	cfg.set_value("ui", "scale", ui_scale)
	cfg.set_value("ui", "edge_scroll", edge_scroll)
	cfg.set_value("ui", "show_hotkeys", show_hotkeys)
	cfg.set_value("ui", "reduce_motion", reduce_motion)
	cfg.set_value("ui", "tips", tips)
	cfg.set_value("ui", "guided_done", guided_done)
	if _graphics_chosen:
		cfg.set_value("graphics", "quality", graphics_quality)
	cfg.save(path)


## Sets one option by name, applies it, saves and emits `changed`.
func set_option(key: String, value: Variant) -> void:
	match key:
		"volume":
			volume = clampf(float(value), 0.0, 1.0)
		"muted":
			muted = bool(value)
		"music_volume":
			music_volume = clampf(float(value), 0.0, 1.0)
		"sfx_volume":
			sfx_volume = clampf(float(value), 0.0, 1.0)
		"day_night":
			day_night = bool(value)
		"ui_scale":
			ui_scale = clampf(snappedf(float(value), 0.05), UI_SCALE_MIN, UI_SCALE_MAX)
		"edge_scroll":
			edge_scroll = bool(value)
		"show_hotkeys":
			show_hotkeys = bool(value)
		"reduce_motion":
			reduce_motion = bool(value)
		"tips":
			tips = bool(value)
		"guided_done":
			guided_done = bool(value)
		"graphics_quality":
			graphics_quality = clampi(int(value), GraphicsQuality.LOW, GraphicsQuality.HIGH) as GraphicsQuality
			_graphics_chosen = true
		_:
			push_warning("Unknown setting %s" % key)
			return
	apply()
	save_settings()


func apply() -> void:
	var bus: int = AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(bus, muted or volume <= 0.001)
	ensure_buses()
	for pair: Array in [[MUSIC_BUS, music_volume], [SFX_BUS, sfx_volume]]:
		var i: int = AudioServer.get_bus_index(pair[0])
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(float(pair[1]), 0.0001)))
		AudioServer.set_bus_mute(i, float(pair[1]) <= 0.001)
	if is_inside_tree():
		get_tree().root.content_scale_factor = ui_scale
		get_tree().root.msaa_3d = MSAA[graphics_quality]
	changed.emit()


## Issue #177: the Music and SFX buses, created at runtime, both sending to Master.
static func ensure_buses() -> void:
	for bus_name: StringName in [MUSIC_BUS, SFX_BUS]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var i: int = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, &"Master")


func ambient_actor_cap() -> int:
	return ACTOR_CAPS[graphics_quality]


func particle_count(full_count: int) -> int:
	return maxi(1, roundi(full_count * PARTICLE_SCALES[graphics_quality]))


## Sample the first active match on web. The clock excludes time spent away
## from the tab or in a paused match and includes the time waiting for rendering.
func sample_web_graphics(active: bool) -> void:
	if not OS.has_feature("web") or _graphics_chosen or _graphics_sample_complete:
		return
	var now: int = Time.get_ticks_usec()
	if active and _graphics_previous_us > 0:
		_sample_graphics_frame((now - _graphics_previous_us) / 1000000.0)
	_graphics_previous_us = now if active else 0


func _sample_graphics_frame(seconds: float) -> void:
	if _graphics_elapsed < GRAPHICS_WARMUP_SECONDS:
		_graphics_elapsed += seconds
		return
	_graphics_sample_time += seconds
	_graphics_frames += 1
	if _graphics_sample_time >= GRAPHICS_SAMPLE_SECONDS:
		_graphics_sample_complete = true
		if _graphics_frames / _graphics_sample_time < GRAPHICS_MIN_FPS:
			set_option("graphics_quality", GraphicsQuality.LOW)

extends Node
## `Settings` autoload: player options persisted to user://settings.cfg
## (docs/PHASE_C_ADDENDUM.md C3). Volume drives the Master bus, UI scale the
## root window's content_scale_factor (scales every 2D control, menus and
## match UI alike, from 80% to 150%), plus edge scroll and hotkey letters.

signal changed

const PATH := "user://settings.cfg"
const UI_SCALE_MIN := 0.8
const UI_SCALE_MAX := 1.5

var volume: float = 0.8
var muted: bool = false
var ui_scale: float = 1.0
var edge_scroll: bool = true
var show_hotkeys: bool = true
var reduce_motion: bool = false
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
	ui_scale = clampf(float(cfg.get_value("ui", "scale", ui_scale)), UI_SCALE_MIN, UI_SCALE_MAX)
	edge_scroll = bool(cfg.get_value("ui", "edge_scroll", edge_scroll))
	show_hotkeys = bool(cfg.get_value("ui", "show_hotkeys", show_hotkeys))
	reduce_motion = bool(cfg.get_value("ui", "reduce_motion", false))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("ui", "scale", ui_scale)
	cfg.set_value("ui", "edge_scroll", edge_scroll)
	cfg.set_value("ui", "show_hotkeys", show_hotkeys)
	cfg.set_value("ui", "reduce_motion", reduce_motion)
	cfg.save(path)


## Sets one option by name, applies it, saves and emits `changed`.
func set_option(key: String, value: Variant) -> void:
	match key:
		"volume":
			volume = clampf(float(value), 0.0, 1.0)
		"muted":
			muted = bool(value)
		"ui_scale":
			ui_scale = clampf(snappedf(float(value), 0.05), UI_SCALE_MIN, UI_SCALE_MAX)
		"edge_scroll":
			edge_scroll = bool(value)
		"show_hotkeys":
			show_hotkeys = bool(value)
		"reduce_motion":
			reduce_motion = bool(value)
		_:
			push_warning("Unknown setting %s" % key)
			return
	apply()
	save_settings()


func apply() -> void:
	var bus: int = AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(bus, muted or volume <= 0.001)
	if is_inside_tree():
		get_tree().root.content_scale_factor = ui_scale
	changed.emit()

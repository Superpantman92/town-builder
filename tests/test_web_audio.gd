extends GutTest
## Issue #226: the web build was silent. Buses must exist from the static
## layout (not runtime add_bus), web playback must use the same Stream mixer
## as desktop, the export must inject the AudioContext resume helper, and the
## "Click to enable sound" prompt must show on web only and hide on unlock.

var _unlock: Node
var _js_calls: Array[String] = []
var _js_state: String = "suspended"


func before_each() -> void:
	_js_calls.clear()
	_js_state = "suspended"
	_unlock = load("res://scripts/core/audio_unlock.gd").new()
	add_child_autofree(_unlock)
	_unlock.js_eval = _fake_js


func _fake_js(code: String) -> Variant:
	_js_calls.append(code)
	if code == _unlock.RESUME_JS and _js_state == "suspended":
		return "suspended"
	return _js_state


func _click() -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	return e


func test_buses_come_from_static_layout() -> void:
	assert_eq(String(ProjectSettings.get_setting("audio/buses/default_bus_layout")), "res://default_bus_layout.tres")
	var layout: AudioBusLayout = load("res://default_bus_layout.tres") as AudioBusLayout
	assert_not_null(layout, "bus layout loads")
	for i: int in 4:
		var expected: StringName = [&"Master", Settings.MUSIC_BUS, Settings.SFX_BUS, Settings.AMBIENCE_BUS][i]
		assert_eq(AudioServer.get_bus_name(i), expected, "bus %d exists at startup" % i)
		if i > 0:
			assert_eq(AudioServer.get_bus_send(i), &"Master")
	assert_eq(AudioServer.bus_count, 4, "ensure_buses added no runtime buses")


func test_web_uses_stream_playback() -> void:
	assert_eq(int(ProjectSettings.get_setting("audio/general/default_playback_type.web")), 0,
		"web mixes through the Stream path like desktop, not Web Audio samples")


func test_default_volumes_are_audible() -> void:
	var fresh: Node = load("res://scripts/core/settings.gd").new()
	assert_almost_eq(fresh.volume, 0.8, 0.001)
	assert_almost_eq(fresh.music_volume, 0.6, 0.001)
	assert_almost_eq(fresh.sfx_volume, 1.0, 0.001)
	assert_almost_eq(fresh.ambience_volume, 1.0, 0.001)
	assert_false(fresh.muted)
	fresh.free()
	var saved: Array = [Settings.volume, Settings.music_volume, Settings.sfx_volume, Settings.ambience_volume, Settings.muted]
	Settings.volume = 0.8
	Settings.music_volume = 0.6
	Settings.sfx_volume = 1.0
	Settings.ambience_volume = 1.0
	Settings.muted = false
	Settings.apply()
	for bus: StringName in [&"Master", Settings.MUSIC_BUS, Settings.SFX_BUS, Settings.AMBIENCE_BUS]:
		var i: int = AudioServer.get_bus_index(bus)
		assert_false(AudioServer.is_bus_mute(i), "%s unmuted by default" % bus)
		assert_gt(AudioServer.get_bus_volume_db(i), -20.0, "%s audible by default" % bus)
	Settings.volume = saved[0]
	Settings.music_volume = saved[1]
	Settings.sfx_volume = saved[2]
	Settings.ambience_volume = saved[3]
	Settings.muted = saved[4]
	Settings.apply()


func test_export_injects_resume_helper() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var head: String = String(cfg.get_value("preset.0.options", "html/head_include", ""))
	assert_string_contains(head, "window.lumbriaResumeAudio")
	assert_string_contains(head, "window.lumbriaAudioState")
	assert_string_contains(head, "pointerdown")
	assert_false(bool(cfg.get_value("preset.0.options", "variant/thread_support", true)))


func test_desktop_has_no_prompt() -> void:
	_unlock.configure(false)
	assert_true(_unlock.unlocked)
	assert_false(_unlock.is_prompt_visible())
	_unlock._input(_click())
	assert_eq(_unlock.resume_calls, 0)
	assert_eq(_js_calls.size(), 0, "native builds never call into JavaScript")


func test_autoload_is_desktop_mode_headless() -> void:
	assert_false(AudioUnlock.is_web)
	assert_true(AudioUnlock.unlocked)
	assert_false(AudioUnlock.is_prompt_visible())


func test_web_prompt_hides_after_click_resumes() -> void:
	_unlock.configure(true)
	assert_false(_unlock.unlocked)
	assert_true(_unlock.is_prompt_visible())
	assert_eq(_unlock.label.text, "Click to enable sound")
	_js_state = "running"
	_unlock._input(_click())
	assert_eq(_unlock.resume_calls, 1)
	assert_true(_unlock.unlocked)
	assert_false(_unlock.is_prompt_visible())


func test_web_prompt_stays_until_context_runs() -> void:
	_unlock.configure(true)
	_unlock._input(_click())
	assert_false(_unlock.unlocked, "context still suspended")
	assert_true(_unlock.is_prompt_visible())
	_js_state = "running"
	_unlock._process(0.3)
	assert_true(_unlock.unlocked, "poll picks up the page's own resume")
	assert_false(_unlock.is_prompt_visible())


func test_web_without_helper_hides_after_gesture() -> void:
	_js_state = "none"
	_unlock.configure(true)
	_unlock._process(0.3)
	assert_true(_unlock.is_prompt_visible(), "no gesture yet")
	_unlock._input(_click())
	assert_true(_unlock.unlocked)
	assert_false(_unlock.is_prompt_visible())


func test_unlock_gestures() -> void:
	assert_true(AudioUnlock.is_unlock_gesture(_click()))
	var release := _click()
	release.pressed = false
	assert_false(AudioUnlock.is_unlock_gesture(release))
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	assert_true(AudioUnlock.is_unlock_gesture(tap))
	var key := InputEventKey.new()
	key.pressed = true
	assert_true(AudioUnlock.is_unlock_gesture(key))
	key.echo = true
	assert_false(AudioUnlock.is_unlock_gesture(key))
	assert_false(AudioUnlock.is_unlock_gesture(InputEventMouseMotion.new()))

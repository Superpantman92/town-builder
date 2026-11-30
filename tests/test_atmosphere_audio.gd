extends GutTest
## Issue #177: adaptive music state machine, Music / SFX volume settings,
## procedural bakes.

const TEST_CFG := "user://test_atmosphere_settings.cfg"
var _saved: Array = []


func before_each() -> void:
	_saved = [Settings.path, Settings.music_volume, Settings.sfx_volume, Settings.day_night, Settings.muted]
	Settings.path = TEST_CFG
	Game.new_game(3, "normal", 3)
	Game.paused = true


func after_each() -> void:
	Settings.path = _saved[0]
	Settings.music_volume = _saved[1]
	Settings.sfx_volume = _saved[2]
	Settings.day_night = _saved[3]
	Settings.muted = _saved[4]
	Settings.apply()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))


func test_desired_mood_priorities() -> void:
	assert_eq(MusicDirector.desired_mood({}), "calm")
	assert_eq(MusicDirector.desired_mood({"tension": true}), "tension")
	assert_eq(MusicDirector.desired_mood({"tension": true, "battle": true}), "battle")
	assert_eq(MusicDirector.desired_mood({"battle": true, "over": true, "won": true}), "victory")
	assert_eq(MusicDirector.desired_mood({"over": true}), "defeat")


func test_escalates_at_once_and_calms_after_hold() -> void:
	var d := MusicDirector.new()
	assert_true(d.update({"tension": true}, 0.5), "tension starts at once")
	assert_eq(d.mood, "tension")
	assert_true(d.update({"battle": true}, 0.5))
	assert_eq(d.mood, "battle")
	var hold: float = MusicDirector.num("min_hold_s", 8.0)
	assert_false(d.update({}, hold * 0.5), "the drums hold a while after the battle")
	assert_eq(d.mood, "battle")
	assert_false(d.update({"battle": true}, 0.5), "a fresh battle resets the hold")
	assert_false(d.update({}, hold * 0.6))
	assert_true(d.update({}, hold * 0.6))
	assert_eq(d.mood, "calm")
	assert_eq(d.history.size(), 3)


func test_stinger_moods_are_sticky_and_silence_loops() -> void:
	var d := MusicDirector.new()
	d.update({"over": true, "won": true}, 0.1)
	assert_eq(d.mood, "victory")
	assert_false(d.update({"over": true, "won": true}, 30.0))
	for l: String in MusicDirector.LAYERS:
		assert_eq(float(d.layer_targets()[l]), 0.0, "%s silent under the stinger" % l)
	d.reset()
	assert_eq(d.mood, "calm")


func test_layer_targets_follow_mood_and_winter() -> void:
	var d := MusicDirector.new()
	var t: Dictionary = d.layer_targets()
	assert_gt(float(t["calm"]), 0.0)
	assert_eq(float(t["winter"]), 0.0)
	assert_eq(float(t["battle"]), 0.0)
	d.update({"winter": true}, 0.1)
	t = d.layer_targets()
	assert_eq(float(t["calm"]), 0.0, "winter replaces the calm theme")
	assert_gt(float(t["winter"]), 0.0)
	d.update({"winter": true, "battle": true}, 0.1)
	t = d.layer_targets()
	assert_gt(float(t["battle"]), 0.0)
	assert_lt(float(t["winter"]), float(MusicDirector.music_cfg()["layers"]["winter"]), "the theme ducks under the drums")


func test_crossfade_is_smooth() -> void:
	var cur: Dictionary = {"calm": 0.0}
	var secs: float = 3.0
	cur = MusicDirector.crossfade(cur, {"calm": 1.0}, 1.0, secs)
	assert_almost_eq(float(cur["calm"]), 1.0 / secs, 0.001)
	for i: int in 5:
		cur = MusicDirector.crossfade(cur, {"calm": 1.0}, 1.0, secs)
	assert_eq(float(cur["calm"]), 1.0)


func test_state_reads_battle_tension_winter_and_end() -> void:
	var s: Dictionary = MusicDirector.read_state(Game)
	assert_false(bool(s["battle"]))
	assert_false(bool(s["winter"]))
	Game.world_events.start("winter", Game.clock)
	assert_true(bool(MusicDirector.read_state(Game)["winter"]))
	# A crown rival one step from the target puts the tension layer on.
	Game.crowns.current["warlord"] = Crowns.target() - 1
	assert_true(Game.near_victory("warlord"))
	assert_true(bool(MusicDirector.read_state(Game)["tension"]))
	Game.match_over = true
	Game.match_winner = "warlord"
	s = MusicDirector.read_state(Game)
	assert_eq(MusicDirector.desired_mood(s), "defeat")
	Game.match_over = false
	Game.match_winner = ""


func test_match_end_plays_stinger() -> void:
	var before: int = Music.stingers
	Game.match_ended.emit(true)
	assert_eq(Music.stingers, before + 1)
	assert_eq(Music.last_stinger, "victory")
	assert_eq(Music.director.mood, "victory")
	Game.match_started.emit()
	assert_eq(Music.director.mood, "calm")


func test_layers_bake_in_budgeted_steps_and_loop() -> void:
	for l: String in MusicDirector.LAYERS:
		var bake: SynthBake = Music.compose(l, 3.0)
		assert_gt(bake.events.size(), 0, "%s has notes" % l)
		assert_false(bake.step(500), "a small budget leaves %s unfinished" % l)
		bake.finish()
		assert_true(bake.done())
		assert_gt(bake.peak(), 0.01, "%s makes sound" % l)
		var w: AudioStreamWAV = bake.to_stream()
		assert_eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD)
		assert_eq(w.data.size(), bake.frames * 2)
	var full: SynthBake = Music.compose("calm")
	assert_almost_eq(full.frames / float(full.rate), Music.loop_seconds(), 0.01)
	var sting: SynthBake = Music.compose_stinger(false).finish()
	assert_eq(sting.to_stream().loop_mode, AudioStreamWAV.LOOP_DISABLED)
	assert_gt(sting.peak(), 0.01)


func test_music_and_sfx_volumes_persist_on_their_buses() -> void:
	Settings.set_option("music_volume", 0.3)
	Settings.set_option("sfx_volume", 0.7)
	Settings.set_option("day_night", false)
	var music_bus: int = AudioServer.get_bus_index(Settings.MUSIC_BUS)
	var sfx_bus: int = AudioServer.get_bus_index(Settings.SFX_BUS)
	assert_gt(music_bus, 0)
	assert_gt(sfx_bus, 0)
	assert_almost_eq(AudioServer.get_bus_volume_db(music_bus), linear_to_db(0.3), 0.01)
	assert_almost_eq(AudioServer.get_bus_volume_db(sfx_bus), linear_to_db(0.7), 0.01)
	assert_eq(AudioServer.get_bus_send(music_bus), &"Master", "Mute on Master silences the music too")
	Settings.music_volume = 1.0
	Settings.sfx_volume = 1.0
	Settings.day_night = true
	Settings.load_settings()
	assert_almost_eq(Settings.music_volume, 0.3, 0.001)
	assert_almost_eq(Settings.sfx_volume, 0.7, 0.001)
	assert_false(Settings.day_night)
	Settings.set_option("music_volume", 0.0)
	assert_true(AudioServer.is_bus_mute(music_bus))
	for p: AudioStreamPlayer in Music.get_children():
		assert_eq(p.bus, Settings.MUSIC_BUS)


func test_settings_panel_has_music_and_sfx_sliders() -> void:
	var panel: ScreenPanel = preload("res://scripts/ui/settings_panel.gd").new()
	add_child_autofree(panel)
	panel.music_slider.value = 0.4
	assert_almost_eq(Settings.music_volume, 0.4, 0.001)
	panel.sfx_slider.value = 0.55
	assert_almost_eq(Settings.sfx_volume, 0.55, 0.001)
	panel.day_night_check.button_pressed = not Settings.day_night
	assert_eq(Settings.day_night, panel.day_night_check.button_pressed)


func test_music_files_slots_match_the_artlist_brief() -> void:
	var expect := {"calm": "music_peace_1.ogg", "winter": "music_peace_2.ogg", "tension": "music_tension.ogg",
		"battle": "music_battle.ogg", "victory": "sting_victory.ogg", "defeat": "sting_defeat.ogg"}
	for slot: String in expect:
		assert_eq(Music.track_path(slot), "res://assets/music/lumbria_music/" + String(expect[slot]))
	assert_eq(Music.track_path("nope"), "")
	# No licensed files are committed yet, so every slot falls back to procedural music.
	for slot: String in expect:
		if not ResourceLoader.exists(Music.track_path(slot)):
			assert_null(Music.track_stream(slot))


func test_licensed_tracks_crossfade_instead_of_layering() -> void:
	var d := MusicDirector.new()
	d.update({"battle": true, "tension": false, "winter": false, "over": false, "won": false}, 1.0)
	var layered: Dictionary = d.layer_targets()
	assert_gt(float(layered["calm"]), 0.0, "procedural score layers drums over the calm theme")
	assert_gt(float(layered["battle"]), 0.0)
	d.exclusive = true
	var swapped: Dictionary = d.layer_targets()
	assert_eq(float(swapped["calm"]), 0.0, "licensed tracks: only the battle track plays")
	assert_eq(float(swapped["tension"]), 0.0)
	assert_gt(float(swapped["battle"]), 0.0)
	assert_false(Music.uses_licensed_tracks(), "no licensed files are committed yet")

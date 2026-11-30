extends GutTest
## Issue #177: day / night parameters, winter visuals, ambient soundscape pool.

var _saved: Array = []


func before_each() -> void:
	_saved = [Settings.graphics_quality, Settings.day_night, Settings.reduce_motion]
	Game.new_game(3, "normal", 3)
	Game.paused = true


func after_each() -> void:
	Settings.graphics_quality = _saved[0]
	Settings.day_night = _saved[1]
	Settings.reduce_motion = _saved[2]


func test_day_night_cycles_with_the_clock() -> void:
	var cycle: float = float(DayNight.section("day_night")["cycle_s"])
	assert_almost_eq(DayNight.phase(0.0), float(DayNight.section("day_night")["start_phase"]), 0.0001)
	assert_almost_eq(DayNight.phase(cycle), DayNight.phase(0.0), 0.0001, "the cycle wraps")
	var noon: Dictionary = DayNight.params(0.5)
	var midnight: Dictionary = DayNight.params(0.0)
	assert_gt(float(noon["sun"]), float(midnight["sun"]), "the sun is brighter at noon")
	assert_true((noon["sky_top"] as Color).v > (midnight["sky_top"] as Color).v, "the sky darkens at night")
	# Continuous across the wrap point.
	var before: Dictionary = DayNight.params(0.9999)
	var after: Dictionary = DayNight.params(0.0001)
	assert_almost_eq(float(before["sun"]), float(after["sun"]), 0.01)
	Settings.day_night = true
	var nights: Array[float] = []
	for i: int in 20:
		nights.append(DayNight.night_amount(cycle * i / 20.0))
	assert_almost_eq(nights.max(), 1.0, 0.05)
	assert_almost_eq(nights.min(), 0.0, 0.05)
	Settings.day_night = false
	assert_eq(DayNight.night_amount(cycle * 0.7), 0.0, "turned off: always day")


func test_atmosphere_lights_sun_and_night_lights() -> void:
	var scene: Node3D = autofree(preload("res://scenes/main.tscn").instantiate())
	add_child(scene)
	var atmo: Atmosphere = scene.get("atmosphere")
	assert_not_null(atmo)
	Settings.day_night = true
	Settings.graphics_quality = Settings.GraphicsQuality.HIGH
	var cycle: float = float(DayNight.section("day_night")["cycle_s"])
	var start: float = float(DayNight.section("day_night")["start_phase"])
	Game.clock = cycle * fposmod(0.5 - start, 1.0)
	atmo.apply_now()
	var day_sun: float = float(atmo.applied["sun"])
	assert_false(bool(atmo.applied["lights"]), "no lit windows at noon")
	Game.clock = cycle * fposmod(1.0 - start, 1.0)
	atmo.apply_now()
	assert_lt(float(atmo.applied["sun"]), day_sun)
	assert_true(bool(atmo.applied["lights"]), "windows and torches glow at night")
	assert_gt(atmo.lights.multimesh.instance_count, 0)
	assert_true(bool(atmo.applied["sky_changed"]))
	Settings.graphics_quality = Settings.GraphicsQuality.LOW
	atmo.apply_now()
	assert_false(bool(atmo.applied["lights"]), "Low draws no night lights")
	assert_false(bool(atmo.applied["sky_changed"]), "Low leaves the sky alone")
	assert_eq(Atmosphere.light_count(Settings.GraphicsQuality.LOW), 0)
	assert_lt(Atmosphere.light_count(Settings.GraphicsQuality.MEDIUM), Atmosphere.light_count(Settings.GraphicsQuality.HIGH))


func test_winter_visuals_follow_the_event() -> void:
	var scene: Node3D = autofree(preload("res://scenes/main.tscn").instantiate())
	add_child(scene)
	var atmo: Atmosphere = scene.get("atmosphere")
	var grass: StandardMaterial3D = MeshKit.material(Palette.GRASS)
	var green: Color = grass.albedo_color
	Settings.reduce_motion = true
	var e: Dictionary = Game.world_events.start("winter", Game.clock)
	Game.world_event_started.emit(e)
	assert_eq(atmo.winter_amount, 1.0, "reduce motion: snow at once")
	assert_gt(grass.albedo_color.b, green.b, "the grass is snowy")
	assert_gt(MeshKit.material(Palette.ROOF_TILE).albedo_color.g, Palette.ROOF_TILE.g, "the roofs are snowy")
	Game.world_events.active.clear()
	Game.world_event_ended.emit(e)
	assert_eq(atmo.winter_amount, 0.0)
	assert_eq(grass.albedo_color, green, "the thaw restores the grass")
	Settings.reduce_motion = false
	Game.world_events.start("winter", Game.clock)
	Game.world_event_started.emit(e)
	assert_eq(atmo.winter_amount, 0.0, "without reduce motion the snow fades in")
	atmo._process(1.0)
	assert_gt(atmo.winter_amount, 0.0)
	assert_lt(atmo.winter_amount, 1.0)
	scene.remove_child(atmo)
	assert_eq(grass.albedo_color, green, "leaving the match never leaves shared materials snowy")
	scene.add_child(atmo)


func test_soundscape_emitters_and_pool() -> void:
	var list: Array[Dictionary] = Soundscape.emitters(Game, 0.0)
	var kinds: Dictionary = {}
	for e: Dictionary in list:
		kinds[e["kind"]] = true
	for k: String in ["bustle", "wind", "river", "market"]:
		assert_true(kinds.has(k), "%s emitter on the map" % k)
	var home: Vector3 = Game.roads.position_of(Game.PLAYER_TOWN)
	list.append_array(Soundscape.beds(home, 0.0))
	var mix: Array[Dictionary] = Soundscape.pick(list, home, 60.0, 8)
	assert_eq(String(mix[0]["kind"]), "bustle", "the home town is loudest at home")
	var seen: Dictionary = {}
	for m: Dictionary in mix:
		assert_false(seen.has(m["kind"]), "one voice per kind")
		seen[m["kind"]] = true
	assert_true(seen.has("birds"), "birds by day")
	assert_false(seen.has("crickets"), "no crickets at noon")
	var night_mix: Array[Dictionary] = Soundscape.pick(Soundscape.beds(home, 1.0), home, 60.0, 8)
	assert_eq(String(night_mix[0]["kind"]), "crickets")
	assert_eq(night_mix.size(), 1, "no birds at night")
	assert_lte(Soundscape.pick(list, home, 60.0, 2).size(), 2, "the pool caps the voices")
	# Bigger towns bustle louder.
	var t: Town = Game.player_town()
	var quiet: float = float(Soundscape.emitters(Game, 0.0)[0]["gain"])
	t.population += 10
	assert_gt(float(Soundscape.emitters(Game, 0.0)[0]["gain"]), quiet)
	var far: float = Soundscape.heard({"kind": "bustle", "pos": home, "gain": 0.5}, home, 250.0)
	var near: float = Soundscape.heard({"kind": "bustle", "pos": home, "gain": 0.5}, home, 40.0)
	assert_lt(far, near, "zoomed out, the world is quieter")


func test_soundscape_pool_follows_the_preset() -> void:
	assert_lt(Soundscape.pool_size(0), Soundscape.pool_size(1))
	assert_lt(Soundscape.pool_size(1), Soundscape.pool_size(2))
	var s := Soundscape.new()
	Settings.graphics_quality = Settings.GraphicsQuality.LOW
	add_child_autofree(s)
	assert_eq(s.voices.size(), Soundscape.pool_size(0))
	Settings.set_option("graphics_quality", Settings.GraphicsQuality.HIGH)
	assert_eq(s.voices.size(), Soundscape.pool_size(2), "the pool grows on High")
	Settings.set_option("graphics_quality", _saved[0])
	var home: Vector3 = Game.roads.position_of(Game.PLAYER_TOWN)
	s.refresh(home, 60.0, 0.0)
	assert_gt(s.mix.size(), 0)
	assert_lte(s.mix.size(), s.voices.size())
	assert_gt(s.voice_kind.count(""), -1)
	assert_true(s.voice_kind.has(String(s.mix[0]["kind"])), "the loudest kind has a voice")


func test_ambient_loops_bake() -> void:
	for k: String in ["bustle", "forge", "market", "wind", "river", "battle", "birds", "crickets"]:
		var b: SynthBake = Soundscape.compose(k, 1.0).finish()
		assert_gt(b.peak(), 0.005, "%s makes sound" % k)
		assert_eq(b.to_stream().loop_mode, AudioStreamWAV.LOOP_FORWARD)

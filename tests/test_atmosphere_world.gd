extends GutTest
## Issue #177: day / night parameters, winter visuals, ambient soundscape pool.

var _saved: Array = []


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	_saved = [Settings.graphics_quality, Settings.day_night, Settings.reduce_motion]
	Game.new_game(3, "normal", 3)
	Game.paused = true


func after_each() -> void:
	MapGen.set_forts_enabled(false)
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
	assert_false(["bustle", "wind", "river", "market"].has(String(mix[0]["kind"])), "muted noise layers (gain 0) are never the loudest bed")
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


func test_map_overlay_territory_icons_and_labels() -> void:
	var scene: Node3D = autofree(preload("res://scenes/main.tscn").instantiate())
	add_child(scene)
	var overlay: MapOverlay = scene.get("map_overlay")
	assert_not_null(overlay)
	for id: String in ["player", "baron", "warlord", "merchant", "fort_west", "fort_east"]:
		assert_true(overlay.territories.has(id), "%s has a territory tint" % id)
	var tint: Color = (overlay.territories["player"].material_override as StandardMaterial3D).albedo_color
	assert_almost_eq(tint.b, MapOverlay.owner_color("player").b, 0.01, "the home territory is player blue")
	assert_gt(tint.a, 0.0)
	# Capture recolours the territory.
	Game.site("fort_west").owner = "warlord"
	Game.site_captured.emit("fort_west", "warlord")
	var fort_tint: Color = (overlay.territories["fort_west"].material_override as StandardMaterial3D).albedo_color
	assert_almost_eq(fort_tint.r, MapOverlay.owner_color("warlord").r, 0.01)
	# One icon per terrain feature, all four kinds present.
	var types: Dictionary = {}
	for mk: Dictionary in MapOverlay.terrain_markers(Game.roads):
		types[mk["type"]] = true
	for t: String in MapOverlay.ICON_TYPES:
		assert_true(types.has(t), "%s icon on the map" % t)
		assert_not_null(UiTheme.icon("terrain_" + t), "%s icon svg" % t)
	assert_eq(overlay.icons.size(), MapOverlay.terrain_markers(Game.roads).size())
	overlay.set_strategic(false)
	assert_false(overlay.icons[0].visible, "no terrain icons when zoomed in")
	overlay.set_strategic(true)
	assert_true(overlay.icons[0].visible, "terrain icons at strategic zoom")
	assert_true(MapOverlay.icons_visible(250.0))
	assert_false(MapOverlay.icons_visible(60.0))
	assert_gt(overlay.node_labels.size(), 0, "road nodes get names")
	assert_eq(MapOverlay.node_name("wp_s_in"), "South Ford")
	assert_gt(SiteLabel.scale_for(260.0), SiteLabel.scale_for(60.0), "names grow at strategic zoom")
	assert_eq(SiteLabel.scale_for(60.0), 1.0)


func test_hover_card_data() -> void:
	assert_true(HoverCard.data_for("player").is_empty(), "no card over your own town")
	assert_true(HoverCard.data_for("exchange").is_empty())
	var d: Dictionary = HoverCard.data_for("warlord")
	assert_eq(String(d["name"]), Game.town("warlord").display_name)
	assert_eq(String(d["owner_name"]), Game.owner_name("warlord"))
	assert_eq(int(d["crowns"]), Game.crowns_of("warlord"))
	assert_eq(int(d["garrison"]), -1, "no intel: the garrison is unknown")
	assert_string_contains("\n".join(HoverCard.lines(d)), "unknown")
	assert_eq(String(d["treaty"]), "No treaty")
	Game.treaties.make("ceasefire", "player", "warlord", {}, Game.clock)
	assert_string_contains(String(HoverCard.data_for("warlord")["treaty"]), Treaties.kind_name("ceasefire"))
	var fort: Dictionary = HoverCard.data_for("fort_west")
	assert_true(bool(fort["fort"]))
	assert_eq(int(fort["crowns"]), -1, "neutral forts have no crowns")
	assert_eq(String(fort["treaty"]), "Neutral")
	# L4 intel reveals the garrison.
	var level: int = int(Intel.config()["inspect_level"])
	Game.player_town().levels["watchtower"] = level
	for p: Dictionary in Game.player_town().plots:
		if String(p["building"]) == "":
			p["building"] = "watchtower"
			p["level"] = level
			break
	if Game.intel_level("player") >= level:
		var seen: Dictionary = HoverCard.data_for("warlord")
		assert_eq(int(seen["garrison"]), Game.town("warlord").unit_count())
	var card := HoverCard.new()
	add_child_autofree(card)
	assert_true(card.show_for("warlord", Vector2(100, 100)))
	assert_true(card.visible)
	assert_false(card.show_for("player", Vector2(100, 100)))
	assert_false(card.visible)


func test_minimap_legend_lists_lords_and_markers() -> void:
	var rows: Array[Dictionary] = preload("res://scripts/ui/minimap.gd").legend_entries()
	var labels: Array[String] = []
	for r: Dictionary in rows:
		labels.append(String(r["label"]))
	assert_true(labels.has("You"))
	assert_true(labels.has(Game.owner_name("warlord")))
	for l: String in ["Raid", "Capture", "Returning", "Battle"]:
		assert_true(labels.has(l), "legend explains %s" % l)


func test_overlapping_names_follow_map_priority_and_roads_fade_at_wide_zoom() -> void:
	var main: Node3D = preload("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	var rig: CameraRig = main.camera_rig
	rig.distance = 178.0
	rig.focus(Vector3.ZERO)
	var overlay: MapOverlay = main.map_overlay
	for existing: SiteLabel in get_tree().get_nodes_in_group(SiteLabel.GROUP):
		if main.is_ancestor_of(existing):
			existing.remove_from_group(SiteLabel.GROUP)
	var labels: Array[SiteLabel] = []
	var names: Array[String] = ["Road", "Landmark", "Town", "Fort", "Capital"]
	for i: int in names.size():
		var priority: SiteLabel.Priority = (names.size() - 1 - i) as SiteLabel.Priority
		var label := SiteLabel.new(names[i], 30, Color.WHITE, priority)
		label.position = Vector3(0, 26, 0)
		main.add_child(label)
		labels.append(label)
	for index: int in range(labels.size() - 1, -1, -1):
		overlay._layout_labels(rig.distance)
		assert_true(labels[index].visible, "%s has priority" % names[index])
		for lower_priority: int in index:
			assert_false(labels[lower_priority].visible, "%s collides" % names[lower_priority])
		if index > 0:
			labels[index].free()
	var road: SiteLabel = labels[0]
	var alpha: float = road.modulate.a
	rig.distance = 260.0
	rig.focus(Vector3.ZERO)
	overlay._layout_labels(rig.distance)
	assert_lt(road.modulate.a, alpha)

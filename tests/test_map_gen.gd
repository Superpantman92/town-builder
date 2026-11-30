extends GutTest
## The preview, simulation and saves all use the same generated layout.

const SLOT := "map_gen_test"


func after_each() -> void:
	MapGen.set_forts_enabled(false)
	SaveGame.delete_slot(SLOT)
	Game.new_game(186, "normal", 3)
	Game.loaded_from_save = false


func test_presets_and_classic_layout() -> void:
	assert_eq(MapGen.STYLES, ["classic", "riverlands", "highlands", "crossroads"])
	assert_eq(MapGen.SIZES, ["small", "normal", "large"])
	var classic: Dictionary = MapGen.generate(42, MapGen.CLASSIC, "large", 1)
	assert_eq((classic.get("forts", []) as Array).size(), 0)
	for node: Dictionary in classic["nodes"]:
		assert_ne(String(node.get("kind", "")), "fort")
	assert_eq(MapGen.generate(87, MapGen.CLASSIC, "small", 2), classic)
	Game.new_game(42, "normal", 1)
	assert_eq(Game.map_data, classic)
	assert_eq(Game.forts.size(), 0)
	assert_eq(Game.ai.size(), 1)
	assert_eq(Game.town_victory_target(), 3)
	assert_eq(Terrain.of_edge("wp_w", "exchange", Game.roads), "bridge")


func test_every_generated_style_is_deterministic_and_varies_with_seed() -> void:
	for style: String in MapGen.STYLES.slice(1):
		var first: Dictionary = MapGen.generate(42, style)
		var repeat: Dictionary = MapGen.generate(42, style)
		assert_eq(var_to_bytes(first), var_to_bytes(repeat), style)
		var next: Dictionary = MapGen.generate(43, style)
		assert_ne(first["nodes"], next["nodes"], style + " moves its sites")
		assert_ne(first["landmarks"], next["landmarks"], style + " moves its landmarks")


func test_generated_sizes_and_active_rivals() -> void:
	for rivals: int in [1, 2, 3]:
		for map_size: String in MapGen.SIZES:
			Game.new_game(42, "normal", rivals, MapGen.CROSSROADS, map_size)
			var expected: int = rivals + 1
			if map_size == "normal":
				expected = mini(expected + 1, 4)
			elif map_size == "large":
				expected += 2
			assert_eq(Game.town_order.size(), expected, "%s with %d rivals" % [map_size, rivals])
			assert_eq(Game.ai.size(), rivals)
			assert_eq(Game.lords().size(), rivals + 1)
			assert_eq(Game.town_victory_target(), ceili(expected * 0.75))
			assert_eq(Game.trade_offer_limit(1), TradeBoard.max_offers_per_owner(1) + 1)
			assert_eq(Game.trade_offer_limit(0), 0)


func test_reachability_and_resource_distance_across_layouts() -> void:
	var failures: Array[String] = []
	var field_count: int = int(Defs.econ("plots")["outside"])
	for style: String in MapGen.STYLES.slice(1):
		for map_size: String in MapGen.SIZES:
			for rivals: int in [1, 2, 3]:
				for seed_value: int in range(0, 36, 3):
					var data: Dictionary = MapGen.generate(seed_value, style, map_size, rivals)
					var roads: RoadGraph = RoadGraph.from_dict(data)
					var key: String = "%s/%s/%d/%d" % [style, map_size, rivals, seed_value]
					var seen: Dictionary = roads.nodes_within(["player"], roads.nodes.size())
					if seen.size() != roads.nodes.size():
						failures.append(key + ": disconnected road node")
					var exchange_distances: Array[float] = []
					var furthest_field: Dictionary = {}
					var fields_per_town: Dictionary = {}
					for field: Dictionary in data["outskirts"]:
						var id: String = field["town"]
						fields_per_town[id] = int(fields_per_town.get(id, 0)) + 1
						var distance: float = roads.position_of(id).distance_to(MapGen.point(field["pos"]))
						furthest_field[id] = maxf(float(furthest_field.get(id, 0.0)), distance)
					for id: String in roads.ids_of_kind("town"):
						exchange_distances.append(roads.path_length(roads.shortest_path(id, "exchange")))
						if fields_per_town.get(id, 0) != field_count:
							failures.append(key + ": missing resource plots at " + id)
					_check_distance_spread(exchange_distances, key + ": Exchange access", failures)
					_check_distance_spread(furthest_field.values(), key + ": outskirts access", failures)
	assert_eq(failures, [])


func _check_distance_spread(distances: Array, key: String, failures: Array[String]) -> void:
	var total: float = 0.0
	for distance: float in distances:
		total += distance
	var average: float = total / distances.size()
	for distance: float in distances:
		if absf(distance - average) > average * 0.15:
			failures.append("%s has distance %.2f with mean %.2f" % [key, distance, average])


func test_styles_have_distinct_roads_and_river_crossings() -> void:
	for map_size: String in MapGen.SIZES:
		for seed_value: int in range(8):
			var riverlands: Dictionary = MapGen.generate(seed_value, MapGen.RIVERLANDS, map_size)
			var highlands: Dictionary = MapGen.generate(seed_value, MapGen.HIGHLANDS, map_size)
			var crossroads: Dictionary = MapGen.generate(seed_value, MapGen.CROSSROADS, map_size)
			assert_gt(crossroads["edges"].size(), riverlands["edges"].size())
			assert_gt(riverlands["edges"].size(), highlands["edges"].size())
			assert_true((highlands["terrain"]["edges"] as Dictionary).values().has("pass"))
			assert_true(Terrain.valid("pass"))
			var roads: RoadGraph = RoadGraph.from_dict(riverlands)
			var river: Dictionary = riverlands["river"]
			var along: Vector3 = (MapGen.point(river["to"]) - MapGen.point(river["from"])).normalized()
			var normal: Vector3 = Vector3.UP.cross(along)
			for edge: Array in roads.edges:
				var a: float = normal.dot(roads.position_of(edge[0]))
				var b: float = normal.dot(roads.position_of(edge[1]))
				if minf(a, b) < 0.01 and maxf(a, b) > -0.01:
					assert_eq(Terrain.of_edge(edge[0], edge[1], roads), "bridge", str(edge))


func test_landmarks_stay_clear_of_sites_roads_and_outskirts() -> void:
	for style: String in MapGen.STYLES.slice(1):
		var data: Dictionary = MapGen.generate(42, style)
		var roads: RoadGraph = RoadGraph.from_dict(data)
		assert_eq(data["landmarks"].size(), MapGen.LANDMARKS.size())
		for entry: Dictionary in data["landmarks"]:
			var p: Vector3 = MapGen.point(entry["pos"])
			for id: String in roads.ids_of_kind("town"):
				assert_gt(p.distance_to(roads.position_of(id)), Outskirts.outer_radius())
			for id: String in roads.ids_of_kind("fort") + roads.ids_of_kind("exchange"):
				assert_gt(p.distance_to(roads.position_of(id)), 20.0)
			for edge: Array in roads.edges:
				var near: Vector3 = Geometry3D.get_closest_point_to_segment(p, roads.position_of(edge[0]), roads.position_of(edge[1]))
				assert_gte(p.distance_to(near), 12.0)


func test_generated_map_save_restores_layout_and_terrain() -> void:
	Game.new_game(370, "hard", 2, MapGen.RIVERLANDS, "large")
	Game.step(2.0)
	var data: Dictionary = Game.map_data.duplicate(true)
	var hash_before: int = SaveGame.state_hash(Game)
	assert_eq(SaveGame.save_to(Game, SLOT), "")
	Game.new_game(4, "easy", 3, MapGen.HIGHLANDS, "small")
	assert_eq(Game.load_match(SLOT), "")
	assert_eq(SaveGame.state_hash(Game), hash_before)
	assert_eq(Game.map_data, data)
	assert_eq(Game.map_style, MapGen.RIVERLANDS)
	assert_eq(Game.map_size, "large")
	assert_eq(Game.match_seed, 370)
	assert_eq(Game.ai.size(), 2)
	assert_eq(Terrain.of_node("exchange", Game.roads), "bridge")
	assert_string_contains(SaveLoadPanel.slot_summary(SLOT), "Riverlands (Large)")


func test_v1_file_loads_as_classic_over_a_generated_map() -> void:
	Game.new_game(811, "normal", 3)
	var snapshot: Dictionary = SaveGame.snapshot(Game)
	for key: String in ["map_style", "map_size", "map_data"]:
		snapshot["root"].erase(key)
	for entry: Dictionary in snapshot["objects"]:
		if entry.get("class") == "RoadGraph":
			entry["props"].erase("terrain")
	DirAccess.make_dir_recursive_absolute(SaveGame.DIR)
	var file := FileAccess.open(SaveGame.slot_path(SLOT), FileAccess.WRITE)
	file.store_var({"magic": SaveGame.MAGIC, "version": 1, "info": {"seed": 811}})
	file.store_var(snapshot)
	file.close()
	Game.new_game(42, "normal", 2, MapGen.CROSSROADS, "large")
	assert_eq(Game.load_match(SLOT), "")
	assert_eq(Game.match_seed, 811)
	assert_eq(Game.map_style, MapGen.CLASSIC)
	assert_eq(Game.map_size, MapGen.NORMAL)
	assert_eq(Game.map_data, MapGen.generate(0, MapGen.CLASSIC))
	assert_eq(Terrain.of_edge("wp_w", "exchange", Game.roads), "bridge")


func test_new_game_preview_matches_the_requested_layout() -> void:
	var panel: ScreenPanel = preload("res://scripts/ui/new_game_panel.gd").new()
	add_child_autofree(panel)
	watch_signals(panel)
	panel.map_style.select(MapGen.STYLES.find(MapGen.RIVERLANDS))
	panel.map_style.item_selected.emit(panel.map_style.selected)
	panel.map_size.select(MapGen.SIZES.find("large"))
	panel.map_size.item_selected.emit(panel.map_size.selected)
	panel.ai_count.select(0)
	panel.ai_count.item_selected.emit(0)
	panel.seed_edit.text = "42"
	panel.seed_edit.text_changed.emit("42")
	assert_false(panel.map_size.disabled)
	assert_eq(panel.preview.get("_map"), MapGen.generate(42, MapGen.RIVERLANDS, "large", 1))
	panel.start()
	assert_signal_emitted_with_parameters(panel, "start_requested", [42, "normal", 1, MapGen.RIVERLANDS, "large"])


func test_generated_match_draws_landmarks_and_fits_the_minimap() -> void:
	Game.new_game(187, "normal", 1, MapGen.RIVERLANDS, "large")
	var scene: Node3D = autofree(preload("res://scenes/main.tscn").instantiate())
	add_child(scene)
	await wait_process_frames(2)
	var world: Node3D = scene.get_node("World")
	var minimap: Control = scene.ui.minimap
	var rect := Rect2(Vector2.ZERO, minimap.size)
	assert_eq(world.sites.size(), Game.town_order.size() + Game.forts.size() + 1)
	assert_gte(scene.camera_rig.bounds, Game.map_extent())
	for marker: Dictionary in Game.map_data["landmarks"]:
		var landmark: Node3D = world.get_node("Landmark_" + String(marker["id"]))
		assert_eq(landmark.position, MapGen.point(marker["pos"]))
		assert_true(rect.has_point(minimap.world_to_map(landmark.position)))


func test_diplomacy_lists_only_lords_in_the_generated_match() -> void:
	Game.new_game(187, "normal", 1, MapGen.CROSSROADS, "large")
	var panel: PanelContainer = preload("res://scripts/ui/diplomacy_panel.gd").new()
	add_child_autofree(panel)
	assert_eq(panel.get("_rivals"), ["baron"])
	assert_eq((panel.get("_offer_to") as OptionButton).item_count, 1)
	assert_eq(Game.alliance_block_reason("player", "neutral"), "No such rival")


func test_classic_scenery_keeps_roads_and_town_plots_clear() -> void:
	Game.new_game(190, "normal", 3)
	var roads: RoadGraph = Game.roads
	var props: Array[Dictionary] = ClassicScenery.features(roads, Game.map_data)
	var authored: Array = Game.map_data["landmarks"] + Game.map_data["scenery"]
	for prop: Dictionary in authored:
		assert_true(props.has(prop), "authored prop %s at %s fits" % [prop["id"], prop["pos"]])
	var kinds: Dictionary = {}
	for prop: Dictionary in props:
		kinds[prop["id"]] = true
		var p: Vector3 = MapGen.point(prop["pos"])
		var radius: float = float(prop["radius"])
		for edge: Array in roads.edges:
			var a: Vector3 = roads.position_of(edge[0])
			var b: Vector3 = roads.position_of(edge[1])
			assert_gte(MapScenery.segment_distance(p, a, b), radius + 2.5)
		for id: String in Game.town_order:
			var town: Town = Game.town(id)
			for plot: int in town.outside_plots():
				var at: Vector3 = Outskirts.field_position(roads.position_of(id), town, plot)
				assert_gt(p.distance_to(at), radius + 4.0)
	assert_true(kinds.has("signpost"))
	assert_true(kinds.has("milestone"))

	var world: Node3D = load("res://scripts/world/map_builder.gd").new()
	add_child_autofree(world)
	assert_not_null(world.get_node_or_null("ClassicScenery"))
	assert_not_null(world.get_node_or_null("ClassicRoads"))
	var trees: int = 0
	var rocks: int = 0
	for batch: MultiMeshInstance3D in world._foliage:
		trees += batch.multimesh.instance_count
		assert_gt(batch.visibility_range_end, batch.visibility_range_begin)
	for batch: MultiMeshInstance3D in world._rocks:
		rocks += batch.multimesh.instance_count
		assert_eq(batch.visibility_range_end, WorldDetail.SMALL_PROP_RANGE)
		assert_eq(batch.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_eq(trees, ClassicScenery.TREE_COUNT, "each tree has one position across the distance-culled batches")
	assert_eq(rocks, ClassicScenery.ROCK_COUNT)
	for prop: String in ["Signpost", "Milestone"]:
		var batch: MultiMeshInstance3D = world.get_node(prop)
		assert_gt(batch.multimesh.instance_count, 1, "repeated roadside props share a batch")
		assert_gt(batch.visibility_range_end, 0.0)
	var instances: Dictionary = ClassicScenery.scatter(roads, Game.map_data, props, Game.map_extent())
	var river: Dictionary = Game.map_data["river"]
	var points: Array[Vector3] = MapScenery.river_points(river)
	var width: float = float(river["width"])
	var footprints_clear: bool = true
	for kind: String in instances:
		for xf: Transform3D in instances[kind]:
			var radius: float = (0.96 if kind == "rocks" else 1.65) * xf.basis.x.length()
			footprints_clear = footprints_clear and ClassicScenery.is_clear(roads, xf.origin, radius, points, width)
	assert_true(footprints_clear, "instance footprints clear of roads, towns, and riverbanks")


func test_classic_tracks_are_charted_on_the_minimap_after_scouting() -> void:
	Game.new_game(190, "normal", 3)
	Game.player_town().set_level("watchtower", 0)
	var minimap: Control = preload("res://scripts/ui/minimap.gd").new()
	add_child_autofree(minimap)
	minimap.size = Vector2(260, 260)
	var edge: Array = ["player", "ashwood"]
	var midpoint: Vector3 = Game.roads.position_of("player").lerp(Game.roads.position_of("ashwood"), 0.5)
	assert_false(minimap._route_visible(edge))
	assert_false(minimap._get_tooltip(minimap.world_to_map(midpoint)).contains("Forest track"))
	var a := Army.create(1, "player", "player", "ashwood", Army.Mode.RAID, {"footman": 1}, Game.roads)
	Game._advance_on_roads(a, 0.1)
	assert_true(minimap._route_visible(edge))
	assert_string_contains(minimap._get_tooltip(minimap.world_to_map(midpoint)), "Forest track")
	assert_false(minimap._route_visible(["ashwood", "crossroads"]))
	var snap: Dictionary = SaveGame.snapshot(Game)
	Game.new_game(193)
	assert_false(minimap._route_visible(edge))
	assert_eq(SaveGame.restore(Game, snap), "")
	assert_true(minimap._route_visible(edge))
	Game.player_town().set_level("watchtower", 3)
	assert_true(minimap._route_visible(["ashwood", "crossroads"]))


func test_classic_river_roads_have_fords_or_bridges() -> void:
	Game.new_game(190, "normal", 3)
	var roads: RoadGraph = Game.roads
	var counts: Dictionary = {"bridge": 0, "ford": 0}
	for e: Array in roads.edges:
		var from: Vector3 = roads.position_of(e[0])
		var to: Vector3 = roads.position_of(e[1])
		var crossing: Array[Vector3] = MapScenery.river_crossing(from, to, Game.map_data["river"])
		if crossing.is_empty():
			continue
		var type: String = Terrain.route_type(e[0], e[1], roads)
		assert_true(counts.has(type), "%s crosses water" % str(e))
		counts[type] = int(counts.get(type, 0)) + 1
	assert_eq(counts["bridge"], 4)
	assert_eq(counts["ford"], 4)


func test_forts_can_be_reenabled() -> void:
	MapGen.set_forts_enabled(true)
	var classic: Dictionary = MapGen.generate(42, MapGen.CLASSIC)
	assert_gt((classic["forts"] as Array).size(), 0)
	var kinds: PackedStringArray = PackedStringArray()
	for node: Dictionary in classic["nodes"]:
		kinds.append(String(node.get("kind", "")))
	assert_true("fort" in kinds)
	Game.new_game(42, "normal", 3)
	assert_gt(Game.forts.size(), 0)
	MapGen.set_forts_enabled(false)
	Game.new_game(42, "normal", 3)
	assert_eq(Game.forts.size(), 0)


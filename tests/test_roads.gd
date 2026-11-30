extends GutTest

var roads: RoadGraph


func before_each() -> void:
	# default: forts off

	roads = RoadGraph.from_dict(MapGen.generate(1, MapGen.CLASSIC))



func after_each() -> void:
	MapGen.set_forts_enabled(false)

func test_map_has_towns_and_exchange_but_no_forts() -> void:
	assert_eq(roads.ids_of_kind("town").size(), 4)
	assert_eq(roads.ids_of_kind("fort").size(), 0)
	assert_eq(roads.ids_of_kind("exchange").size(), 1)
	assert_true(roads.nodes.has("fort_west"), "old fort nodes stay as waypoints")
	assert_eq(String(roads.nodes["fort_west"].get("kind", "")), "waypoint")


func test_forts_return_when_reenabled() -> void:
	MapGen.set_forts_enabled(true)
	var with_forts := RoadGraph.from_dict(MapGen.generate(1, MapGen.CLASSIC))
	assert_eq(with_forts.ids_of_kind("fort").size(), 2)
	MapGen.set_forts_enabled(false)


func test_one_town_per_quadrant_player_south_west() -> void:
	var quadrants: Dictionary = {}
	for id: String in roads.ids_of_kind("town"):
		var p: Vector3 = roads.position_of(id)
		quadrants[Vector2i(signi(int(p.x)), signi(int(p.z)))] = id
	assert_eq(quadrants.size(), 4)
	var player: Vector3 = roads.position_of("player")
	assert_lt(player.x, 0.0)
	assert_gt(player.z, 0.0)


func test_every_town_reaches_every_town_and_the_exchange() -> void:
	var towns: Array[String] = roads.ids_of_kind("town")
	for a: String in towns:
		var p: Array[String] = roads.shortest_path(a, "exchange")
		assert_false(p.is_empty(), "%s -> exchange" % a)
		for b: String in towns:
			if a == b:
				continue
			var path: Array[String] = roads.shortest_path(a, b)
			assert_false(path.is_empty(), "%s -> %s" % [a, b])
			assert_eq(path[0], a)
			assert_eq(path[path.size() - 1], b)


func test_dijkstra_picks_shortest() -> void:
	var g := RoadGraph.new()
	g.add_node("a", Vector3(0, 0, 0))
	g.add_node("b", Vector3(10, 0, 0))
	g.add_node("c", Vector3(5, 0, 20))
	g.add_node("d", Vector3(20, 0, 0))
	g.add_edge("a", "c")
	g.add_edge("c", "d")
	g.add_edge("a", "b")
	g.add_edge("b", "d")
	var path: Array[String] = g.shortest_path("a", "d")
	assert_eq(path, ["a", "b", "d"] as Array[String])
	assert_almost_eq(g.path_length(path), 20.0, 0.001)
	g.add_node("x", Vector3(99, 0, 99))
	assert_eq(g.shortest_path("a", "x"), [] as Array[String])


func test_position_along_path() -> void:
	var g := RoadGraph.new()
	g.add_node("a", Vector3(0, 0, 0))
	g.add_node("b", Vector3(10, 0, 0))
	g.add_node("c", Vector3(10, 0, 10))
	g.add_edge("a", "b")
	g.add_edge("b", "c")
	var path: Array[String] = ["a", "b", "c"]
	assert_eq(g.position_along(path, 5.0), Vector3(5, 0, 0))
	assert_eq(g.position_along(path, 15.0), Vector3(10, 0, 5))
	assert_eq(g.position_along(path, 99.0), Vector3(10, 0, 10))
	assert_eq(g.position_along(path, -3.0), Vector3(0, 0, 0))


func test_classic_capitals_keep_three_edge_disjoint_routes() -> void:
	var capitals: Array[String] = roads.ids_of_kind("town")
	for i: int in capitals.size():
		for j: int in range(i + 1, capitals.size()):
			# By the edge form of Menger's theorem, every pair of removed
			# edges must leave a path between any two capitals.
			var connected: bool = true
			for x: int in roads.edges.size():
				var a: Array = roads.edges[x]
				for y: int in range(x + 1, roads.edges.size()):
					var b: Array = roads.edges[y]
					var excluded: Dictionary = {
						RoadGraph.edge_key(a[0], a[1]): true,
						RoadGraph.edge_key(b[0], b[1]): true,
					}
					if roads.shortest_path(capitals[i], capitals[j], excluded).is_empty():
						connected = false
						break
				if not connected:
					break
			assert_true(connected, "%s to %s survives removal of any two edges" % [capitals[i], capitals[j]])


func test_every_classic_node_is_reachable() -> void:
	assert_eq(roads.nodes_within(["player"], roads.nodes.size()).size(), roads.nodes.size())


func test_classic_ford_slows_marching_and_eta_across_edge_boundaries() -> void:
	Game.new_game(190)
	var a := Army.create(1, "player", "crossroads", "wp_s_in", Army.Mode.RAID, {"footman": 6}, Game.roads)
	var path: Array[String] = ["crossroads", "wp_s_in", "east_cross"]
	var ford_length: float = roads.edge_length("crossroads", "wp_s_in")
	a.follow({"path": path, "length": roads.path_length(path), "travelled": ford_length - 3.0})
	assert_eq(Terrain.route_type("wp_s_in", "crossroads", roads), "ford")
	assert_almost_eq(Game.army_eta(a), (4.0 + roads.edge_length("wp_s_in", "east_cross")) / a.speed, 0.001)
	assert_false(Game._advance_on_roads(a, 7.0 / a.speed))
	assert_almost_eq(a.travelled, ford_length + 3.0, 0.001)
	assert_true(Game._advance_on_roads(a, Game.army_eta(a)))


func test_classic_ford_and_pass_apply_combat_modifiers() -> void:
	Game.new_game(190)
	for site: String in ["wp_s_in", "grey_pass"]:
		var a := Army.create(1, "player", "player", "player", Army.Mode.RAID, {"bowman": 1}, Game.roads)
		var b := Army.create(2, "baron", "baron", "baron", Army.Mode.INTERCEPT, {"bowman": 1}, Game.roads)
		a.station(site)
		b.station(site)
		var p: Vector3 = Game.roads.position_of(site)
		var e: Engagement = Game._start_engagement(a, p, b, p)
		assert_eq(e.terrain, "ford" if site == "wp_s_in" else "pass")
		assert_almost_eq(e.sim.front_half, 3.0, 0.001)
		for soldier: BattleSim.Soldier in e.sim.soldiers:
			var expected: float = 1.0
			if site == "wp_s_in" and soldier.team == BattleSim.ATTACKER:
				expected = 0.95
			if site == "grey_pass" and soldier.team == BattleSim.DEFENDER:
				expected = 1.15
			assert_almost_eq(soldier.mod_dealt, expected, 0.001)

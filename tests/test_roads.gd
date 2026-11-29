extends GutTest

var roads: RoadGraph


func before_each() -> void:
	roads = RoadGraph.from_dict(Defs.map)


func test_map_has_towns_forts_and_exchange() -> void:
	assert_eq(roads.ids_of_kind("town").size(), 4)
	assert_eq(roads.ids_of_kind("fort").size(), 2)
	assert_eq(roads.ids_of_kind("exchange").size(), 1)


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

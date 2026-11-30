extends GutTest
## Challenge 2: road graph A*, LRU cache and invalidation.

const STYLES: Array[String] = [MapGen.CLASSIC, MapGen.RIVERLANDS, MapGen.HIGHLANDS, MapGen.CROSSROADS]


func _graph(style: String, seed_value: int) -> RoadGraph:
	return RoadGraph.from_dict(MapGen.generate(seed_value, style, "normal", 3))


func _path_cost(roads: RoadGraph, path: Array[String]) -> float:
	return roads.march_length(path) if not path.is_empty() else INF


func _random_query(roads: RoadGraph, rng: RandomNumberGenerator) -> Array[String]:
	var ids: Array = roads.nodes.keys()
	return [ids[rng.randi_range(0, ids.size() - 1)], ids[rng.randi_range(0, ids.size() - 1)]]


func test_astar_equals_dijkstra_on_200_random_queries_per_map_style() -> void:
	for style: String in STYLES:
		for map_seed: int in [11, 29]:
			var roads: RoadGraph = _graph(style, map_seed)
			var rng := RandomNumberGenerator.new()
			rng.seed = 7000 + map_seed
			var checked: int = 0
			while checked < 200:
				var query: Array = _random_query(roads, rng)
				var from: String = query[0]
				var to: String = query[1]
				roads.use_astar = false
				roads.route_cache_size = 0
				var dijkstra: Array[String] = roads.shortest_path(from, to)
				roads.use_astar = true
				roads.route_cache_size = 512
				roads.invalidate_routes()
				var astar: Array[String] = roads.shortest_path(from, to)
				assert_almost_eq(_path_cost(roads, astar), _path_cost(roads, dijkstra), 0.001,
					"%s/%d: A* cost matches Dijkstra %s -> %s" % [style, map_seed, from, to])
				assert_eq(astar.size(), dijkstra.size(), "%s/%d: same hop count" % [style, map_seed])
				if not dijkstra.is_empty():
					assert_eq(astar[0], from)
					assert_eq(astar[astar.size() - 1], to)
				checked += 1


func test_cache_invalidation_and_key_separation() -> void:
	var g := RoadGraph.new()
	for i: int in 6:
		g.add_node("n%d" % i, Vector3(float(i) * 10.0, 0.0, 0.0))
	for i: int in 5:
		g.add_edge("n%d" % i, "n%d" % (i + 1))
	var path: Array[String] = g.shortest_path("n0", "n5")
	assert_eq(path, ["n0", "n1", "n2", "n3", "n4", "n5"] as Array[String])
	assert_eq(g.route_cache_hits, 0)
	assert_eq(g.route_cache_misses, 1)
	assert_eq(g.shortest_path("n0", "n5"), path)
	assert_eq(g.route_cache_hits, 1)

	# Owner preference and terrain mask are separate cache buckets.
	g.shortest_path("n0", "n5", {}, {}, "baron", 0)
	g.shortest_path("n0", "n5", {}, {}, "baron", 1)
	assert_eq(g.shortest_path("n0", "n5", {}, {}, "baron", 1), path)
	assert_eq(g.route_cache_hits, 2)
	assert_eq(g.route_cache_misses, 3)

	# Mutating a returned route must not poison the cached one.
	path.push_back("junk")
	assert_eq(g.shortest_path("n0", "n5"), ["n0", "n1", "n2", "n3", "n4", "n5"] as Array[String])

	# Invalidate on ownership / embargo / scouting maintenance.
	var before: int = g.route_cache_misses
	var invalidations_before: int = g.route_cache_invalidations
	g.invalidate_routes("ownership")
	assert_true(g.route_cache.is_empty())
	g.shortest_path("n0", "n5")
	assert_eq(g.route_cache_misses, before + 1)
	assert_eq(g.route_cache_invalidations, invalidations_before + 1)
	assert_false(g.shortest_path("n0", "n5").is_empty())

	# Topology changes clear stale routes too.
	g.add_node("n6", Vector3(50.0, 0.0, 0.0))
	g.add_edge("n5", "n6")
	assert_true(g.route_cache.is_empty())
	assert_eq(g.shortest_path("n0", "n6").back(), "n6")


func test_astar_query_perf_upper_bound_headless() -> void:
	var roads: RoadGraph = _graph(MapGen.CROSSROADS, 1000)
	var ids: Array = roads.nodes.keys()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var started: int = Time.get_ticks_usec()
	var queries: int = 200
	for i: int in queries:
		# Cold query: the regression guard must not depend on cache hits.
		roads.invalidate_routes()
		roads.shortest_path(ids[i % ids.size()], ids[(i * 37 + 11) % ids.size()])
	var elapsed_us: int = Time.get_ticks_usec() - started
	var per_query_ms: float = float(elapsed_us) / 1000.0 / float(queries)
	# Generous 25 ms/query ceiling: slow CI hosts still pass, a return to a
	# pathological scan (or an accidental O(n^2) blow-up) fails.
	assert_lt(per_query_ms, 25.0, "cold A* averaged %.3f ms/query" % per_query_ms)
	gut.p("cold A*: %d queries, %.3f ms/query" % [queries, per_query_ms])

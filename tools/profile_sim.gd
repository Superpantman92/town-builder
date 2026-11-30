extends SceneTree
## Tiny headless profiler for the simulation hot path (Challenge 2).
##
##   godot --headless --script res://tools/profile_sim.gd -- \
##     --map crossroads --size large --minutes 45 --seed 1000 --mode before
##
## `before` forces the original Dijkstra + no route cache; `after` uses A* and
## the LRU cache. Both use the same seeded match, so the step tables and road
## query counts are directly comparable. Prints the top 10 costs and a markdown
## table. Nested rows (road queries inside AI/army steps) are labelled.

const SimProfilerScript := preload("res://scripts/core/sim_profiler.gd")


func _process(_delta: float) -> bool:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: float = 45.0
	var seed_value: int = 1000
	var map_style: String = "crossroads"
	var map_size: String = "large"
	var mode: String = "after"
	var i: int = 0
	while i < args.size():
		var arg: String = args[i]
		var value: String = ""
		if arg.contains("="):
			value = arg.substr(arg.find("=") + 1)
			arg = arg.substr(0, arg.find("="))
		if value == "" and i + 1 < args.size() and not args[i + 1].begins_with("--"):
			value = args[i + 1]
			i += 1
		match arg:
			"--minutes", "-m": minutes = maxf(1.0, float(value))
			"--seed": seed_value = int(value)
			"--map": map_style = value.to_lower()
			"--size": map_size = value.to_lower()
			"--mode": mode = value.to_lower()
		i += 1

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var game: Node = tree.root.get_node("Game")
	game.new_game(seed_value, "normal", 3, map_style, map_size)
	game.paused = true
	game.ai_enabled = true
	game.arc_enabled = true
	game.time_limit_min = int(minutes)
	if not game.ai.has("player"):
		game.ai["player"] = load("res://scripts/ai/ai_controller.gd").new("player", "player")
	game.roads.use_astar = mode != "before"
	game.roads.route_cache_size = 0 if mode == "before" else 512
	game.roads.invalidate_routes("profile_start")

	SimProfilerScript.begin()
	var started: int = Time.get_ticks_usec()
	var steps: int = int(round(minutes * 60.0))
	for _step: int in steps:
		if game.match_over:
			break
		game.step(1.0)
	var elapsed_us: int = Time.get_ticks_usec() - started
	SimProfilerScript.end()

	var graph = game.roads
	var sim_ms: float = float(elapsed_us) / 1000.0
	var per_min: float = sim_ms / maxf(float(minutes), 1.0)
	print("=== profile_sim: %s, %s/%s, seed %d, %.0f min ===" % [
		mode, map_style, map_size, seed_value, minutes])
	print("Sim CPU: %.1f ms total, %.1f ms per game-minute, %.1f s wall" % [
		sim_ms, per_min, sim_ms / 1000.0])
	print("Road queries: %d (%d hit, %d miss, %d cache entries, %d invalidations)" % [
		graph.route_cache_hits + graph.route_cache_misses, graph.route_cache_hits,
		graph.route_cache_misses, graph.route_cache.size(), graph.route_cache_invalidations])
	print("")
	print("| Rank | Sub-step | Total (ms) | Calls | Avg (ms) |")
	print("| ---: | --- | ---: | ---: | ---: |")
	var rows: Array[Dictionary] = SimProfilerScript.top(10)
	for rank: int in rows.size():
		var row: Dictionary = rows[rank]
		print("| %d | %s | %.1f | %d | %.4f |" % [
			rank + 1, row["label"], float(row["ms"]), int(row["count"]), float(row["avg_ms"])])
	if rows.is_empty():
		print("| – | (no samples) | – | – | – |")
	quit(0)
	return false

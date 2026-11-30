class_name RoadGraph
extends RefCounted
## Road network: nodes (town / fort / exchange / waypoint) and undirected edges.

## id -> {"id", "pos": Vector3, "kind", "name"}
var nodes: Dictionary = {}
## id -> Array[String] neighbour ids
var adjacency: Dictionary = {}
## Each edge as [a, b].
var edges: Array = []
## Generated terrain assignments. An empty dictionary uses Classic terrain.
var terrain: Dictionary = {}
## Explicit route types and their cached march speeds, keyed by undirected edge.
var routes: Dictionary = {}
var march_speeds: Dictionary = {}

## LRU shortest-path cache. Key: from|to|owner-preference|terrain-mask|
## excluded-edges|blocked-nodes. Values are the cached node id arrays.
var route_cache_size: int = 512
## Tests and the before profile can force the original Dijkstra scan.
var use_astar: bool = true
var route_cache: Dictionary = {}
var route_cache_order: Array[String] = []
var route_cache_hits: int = 0
var route_cache_misses: int = 0
var route_cache_invalidations: int = 0
var _max_speed_cache: float = -1.0


static func from_dict(data: Dictionary) -> RoadGraph:
	var g := RoadGraph.new()
	g.terrain = (data.get("terrain", {}) as Dictionary).duplicate(true)
	for n: Dictionary in data.get("nodes", []):
		var p: Array = n["pos"]
		g.add_node(n["id"], Vector3(float(p[0]), float(p[1]), float(p[2])), n.get("kind", "waypoint"), n.get("name", ""))
	for e: Array in data.get("edges", []):
		g.add_edge(e[0], e[1])
	for key: String in data.get("routes", {}):
		var ab: PackedStringArray = key.split("|")
		var id: String = edge_key(ab[0], ab[1])
		var type: String = data["routes"][key]
		g.routes[id] = type
		var speed: float = Terrain.route_speed(type)
		if speed != 1.0:
			g.march_speeds[id] = speed
	g._max_speed_cache = -1.0
	g.invalidate_routes()
	return g


static func edge_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


func add_node(id: String, pos: Vector3, kind: String = "waypoint", display_name: String = "") -> void:
	nodes[id] = {"id": id, "pos": pos, "kind": kind, "name": display_name}
	if not adjacency.has(id):
		adjacency[id] = []


func add_edge(a: String, b: String) -> void:
	if not nodes.has(a) or not nodes.has(b):
		push_error("RoadGraph: edge %s-%s has an unknown node" % [a, b])
		return
	(adjacency[a] as Array).append(b)
	(adjacency[b] as Array).append(a)
	edges.append([a, b])
	invalidate_routes()


func position_of(id: String) -> Vector3:
	return nodes[id]["pos"]


func ids_of_kind(kind: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in nodes:
		if nodes[id]["kind"] == kind:
			out.append(id)
	return out


func edge_length(a: String, b: String) -> float:
	return position_of(a).distance_to(position_of(b))


## All nodes reachable from any of the given nodes within the hop limit.
func nodes_within(origins: Array[String], hops: int) -> Dictionary:
	var seen: Dictionary = {}
	var frontier: Array[String] = origins
	for id: String in frontier:
		seen[id] = true
	for _hop: int in hops:
		var next: Array[String] = []
		for id: String in frontier:
			for neighbor: String in adjacency.get(id, []):
				if not seen.has(neighbor):
					seen[neighbor] = true
					next.append(neighbor)
		frontier = next
	return seen


## A* with an admissible straight-line / max-march-speed heuristic. Returns
## node ids from `from` to `to`, or [] if unreachable. Results are cached in an
## LRU keyed on the endpoints plus every input that can change the route.
## `owner_pref` and `terrain_mask` are reserved route filters: when non-empty
## they separate cache entries so callers cannot mix owner/terrain variants.
func shortest_path(from: String, to: String, excluded: Dictionary = {}, blocked: Dictionary = {},
		owner_pref: String = "", terrain_mask: int = 0) -> Array[String]:
	var t0: int = SimProfiler.now()
	var result: Array[String] = []
	if not nodes.has(from) or not nodes.has(to):
		return result
	var key: String = _route_cache_key(from, to, excluded, blocked, owner_pref, terrain_mask)
	if route_cache.has(key):
		route_cache_hits += 1
		_lru_touch(key)
		result.assign(route_cache[key])
		if SimProfiler.enabled:
			SimProfiler.lap("road_shortest_path", t0)
		return result
	route_cache_misses += 1
	var goal: Vector3 = position_of(to)
	var max_speed: float = _max_march_speed()
	var dist: Dictionary = {from: 0.0}
	var f: Dictionary = {from: goal.distance_to(position_of(from)) / max_speed}
	var prev: Dictionary = {}
	var open: Array[String] = [from]
	var closed: Dictionary = {}
	while not open.is_empty():
		var best: int = 0
		for i: int in open.size():
			if use_astar:
				var fi: float = float(f[open[i]])
				var fb: float = float(f[open[best]])
				if fi < fb or (is_equal_approx(fi, fb) and float(dist[open[i]]) < float(dist[open[best]])):
					best = i
			elif float(dist[open[i]]) < float(dist[open[best]]):
				best = i
		var cur: String = open[best]
		open.remove_at(best)
		if cur == to:
			break
		closed[cur] = true
		for nb: String in adjacency[cur]:
			if closed.has(nb) or blocked.has(nb) or (not excluded.is_empty() and excluded.has(edge_key(cur, nb))):
				continue
			var d: float = float(dist[cur]) + edge_length(cur, nb) / march_speed(cur, nb)
			if not dist.has(nb) or d < float(dist[nb]):
				dist[nb] = d
				prev[nb] = cur
				f[nb] = d + goal.distance_to(position_of(nb)) / max_speed
				if not open.has(nb):
					open.append(nb)
	if not dist.has(to):
		_store_route(key, result)
		if SimProfiler.enabled:
			SimProfiler.lap("road_shortest_path", t0)
		return result
	var node: String = to
	result.append(node)
	while node != from:
		node = prev[node]
		result.push_front(node)
	_store_route(key, result)
	if SimProfiler.enabled:
		SimProfiler.lap("road_shortest_path", t0)
	return result


## Drops every cached route. Call on ownership changes, embargo changes and
## newly scouted tracks: each can change which roads a caller may use.
func invalidate_routes(_reason: String = "") -> void:
	route_cache.clear()
	route_cache_order.clear()
	route_cache_invalidations += 1
	_max_speed_cache = -1.0


func _route_cache_key(from: String, to: String, excluded: Dictionary, blocked: Dictionary,
		owner_pref: String, terrain_mask: int) -> String:
	var ex: Array = excluded.keys()
	var bl: Array = blocked.keys()
	ex.sort()
	bl.sort()
	return "%s|%s|%s|%d|%s|%s" % [from, to, owner_pref, terrain_mask,
		",".join(ex), ",".join(bl)]


func _store_route(key: String, path: Array[String]) -> void:
	if route_cache_size <= 0:
		return
	route_cache[key] = path.duplicate()
	_lru_touch(key)
	while route_cache_order.size() > route_cache_size:
		var old: String = route_cache_order.pop_front()
		route_cache.erase(old)


func _lru_touch(key: String) -> void:
	route_cache_order.erase(key)
	route_cache_order.append(key)


func _max_march_speed() -> float:
	if _max_speed_cache > 0.0:
		return _max_speed_cache
	var best: float = 1.0
	for key: String in march_speeds:
		best = maxf(best, float(march_speeds[key]))
	_max_speed_cache = best
	return best


## A detour from a node or a point on a road. The first edge can be partly walked.
func route_via(edge: Array[String], position: Vector3, via: String, to: String) -> Dictionary:
	var best: Dictionary = {}
	var best_cost: float = INF
	var between_nodes: bool = edge[0] != edge[1]
	for i: int in (2 if between_nodes else 1):
		var start: String = edge[i]
		var behind: String = edge[1 - i]
		if start == to:
			continue
		var blocked: Dictionary = {to: true}
		if between_nodes:
			blocked[behind] = true
		var first: Array[String] = shortest_path(start, via, {}, blocked)
		if first.is_empty():
			continue
		blocked.erase(to)
		for j: int in range(first.size() - 1):
			blocked[first[j]] = true
		var finish: Array[String] = shortest_path(via, to, {}, blocked)
		if finish.is_empty():
			continue
		finish.pop_front()
		first.append_array(finish)
		var walked: float = 0.0
		if between_nodes:
			first.push_front(behind)
			walked = position.distance_to(position_of(behind))
		var cost: float = march_length(first, walked)
		if cost < best_cost:
			best_cost = cost
			best = {"path": first, "length": path_length(first), "travelled": walked}
	return best


func path_length(path: Array[String]) -> float:
	var total: float = 0.0
	for i: int in range(1, path.size()):
		total += edge_length(path[i - 1], path[i])
	return total


func march_speed(a: String, b: String) -> float:
	return 1.0 if march_speeds.is_empty() else float(march_speeds.get(edge_key(a, b), 1.0))


## Remaining march distance expressed in metres at full speed.
func march_length(path: Array[String], travelled: float = 0.0) -> float:
	var total: float = 0.0
	for i: int in range(1, path.size()):
		var length: float = edge_length(path[i - 1], path[i])
		if travelled < length:
			total += (length - travelled) / march_speed(path[i - 1], path[i])
		travelled = maxf(travelled - length, 0.0)
	return total


## Converts a full-speed movement budget to physical distance along the route.
func march_distance(path: Array[String], travelled: float, budget: float) -> float:
	var distance: float = 0.0
	for i: int in range(1, path.size()):
		var length: float = edge_length(path[i - 1], path[i])
		if travelled < length:
			var speed: float = march_speed(path[i - 1], path[i])
			var step: float = minf(budget * speed, length - travelled)
			distance += step
			budget -= step / speed
			if budget <= 0.0:
				break
		travelled = maxf(travelled - length, 0.0)
	return distance


## World position after walking `distance` metres along `path` (clamped).
func position_along(path: Array[String], distance: float) -> Vector3:
	if path.is_empty():
		return Vector3.ZERO
	var left: float = maxf(distance, 0.0)
	for i: int in range(1, path.size()):
		var a: Vector3 = position_of(path[i - 1])
		var b: Vector3 = position_of(path[i])
		var seg: float = a.distance_to(b)
		if left <= seg:
			return a.lerp(b, left / seg) if seg > 0.0 else a
		left -= seg
	return position_of(path[path.size() - 1])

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


static func from_dict(data: Dictionary) -> RoadGraph:
	var g := RoadGraph.new()
	g.terrain = (data.get("terrain", {}) as Dictionary).duplicate(true)
	for n: Dictionary in data.get("nodes", []):
		var p: Array = n["pos"]
		g.add_node(n["id"], Vector3(float(p[0]), float(p[1]), float(p[2])), n.get("kind", "waypoint"), n.get("name", ""))
	for e: Array in data.get("edges", []):
		g.add_edge(e[0], e[1])
	return g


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


## Dijkstra. Returns node ids from `from` to `to`, or [] if unreachable.
func shortest_path(from: String, to: String) -> Array[String]:
	var result: Array[String] = []
	if not nodes.has(from) or not nodes.has(to):
		return result
	var dist: Dictionary = {from: 0.0}
	var prev: Dictionary = {}
	var open: Array[String] = [from]
	var closed: Dictionary = {}
	while not open.is_empty():
		var best: int = 0
		for i: int in open.size():
			if float(dist[open[i]]) < float(dist[open[best]]):
				best = i
		var cur: String = open[best]
		open.remove_at(best)
		if cur == to:
			break
		closed[cur] = true
		for nb: String in adjacency[cur]:
			if closed.has(nb):
				continue
			var d: float = float(dist[cur]) + edge_length(cur, nb)
			if not dist.has(nb) or d < float(dist[nb]):
				dist[nb] = d
				prev[nb] = cur
				if not open.has(nb):
					open.append(nb)
	if not dist.has(to):
		return result
	var node: String = to
	result.append(node)
	while node != from:
		node = prev[node]
		result.push_front(node)
	return result


func path_length(path: Array[String]) -> float:
	var total: float = 0.0
	for i: int in range(1, path.size()):
		total += edge_length(path[i - 1], path[i])
	return total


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

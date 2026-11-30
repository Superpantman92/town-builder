class_name Terrain
extends RefCounted
## Combat v3 (issue #161): terrain at battle sites, from data/terrain.json
## (Defs.terrain). Pure lookups: the type of a road node or edge, its modifiers
## and display names. BattleSim applies the modifiers (`apply_terrain`).

const OPEN := "open"


static func cfg() -> Dictionary:
	return Defs.terrain


static func valid(type_id: String) -> bool:
	return cfg().get("types", {}).has(type_id)


static func def(type_id: String) -> Dictionary:
	var types: Dictionary = cfg().get("types", {})
	return types.get(type_id, types.get(OPEN, {}))


static func display_name(type_id: String) -> String:
	return String(def(type_id).get("name", type_id.capitalize()))


static func short(type_id: String) -> String:
	return String(def(type_id).get("short", ""))


static func value(type_id: String, key: String, fallback: float = 1.0) -> float:
	return float(def(type_id).get(key, fallback))


static func default_type() -> String:
	return String(cfg().get("default", OPEN))


## Terrain at a road node (town, fort, waypoint).
static func of_node(node_id: String) -> String:
	return String(cfg().get("nodes", {}).get(node_id, default_type()))


## Terrain on the road edge a-b (either order).
static func of_edge(a: String, b: String) -> String:
	if a == b:
		return of_node(a)
	var edges: Dictionary = cfg().get("edges", {})
	if edges.has(a + "|" + b):
		return String(edges[a + "|" + b])
	return String(edges.get(b + "|" + a, default_type()))


## Where an army stands: its node when stopped on one (or within `node_snap`
## m of it on its edge), else the edge it walks.
static func of_army(a: Army, roads: RoadGraph, node_snap: float = 4.0) -> String:
	if a == null:
		return default_type()
	if a.off_road or a.path.size() < 2:
		return of_node(a.location())
	var e: Array[String] = a.current_edge()
	if e[0] == e[1]:
		return of_node(e[0])
	var p: Vector3 = a.position(roads)
	for n: String in e:
		if roads.nodes.has(n) and roads.position_of(n).distance_to(p) <= node_snap:
			return of_node(n)
	return of_edge(e[0], e[1])


## Terrain along a path: [{"from", "to", "terrain"}] for every non-open edge,
## plus the end node when it is not open (pre-attack preview).
static func along(path: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in range(1, path.size()):
		var t: String = of_edge(String(path[i - 1]), String(path[i]))
		if t != OPEN:
			out.append({"from": String(path[i - 1]), "to": String(path[i]), "terrain": t})
	return out

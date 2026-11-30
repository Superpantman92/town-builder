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


static func route_def(type_id: String) -> Dictionary:
	return cfg().get("routes", {}).get(type_id, {})


static func route_speed(type_id: String) -> float:
	return float(route_def(type_id).get("march_speed", 1.0))


static func route_type(a: String, b: String, roads: RoadGraph) -> String:
	var key: String = RoadGraph.edge_key(a, b)
	if roads.routes.has(key):
		return roads.routes[key]
	var terrain: String = of_edge(a, b, roads)
	return terrain if terrain in ["ford", "pass", "bridge"] else "road"


static func route_name(type_id: String) -> String:
	return String(route_def(type_id).get("name", "Main road"))


static func route_details(a: String, b: String, roads: RoadGraph) -> String:
	return "%d%% march speed\n%s" % [roundi(roads.march_speed(a, b) * 100.0), short(of_edge(a, b, roads))]


## Terrain at a road node (town, fort, waypoint).
static func of_node(node_id: String, roads: RoadGraph = null) -> String:
	var sites: Dictionary = roads.terrain if roads != null and not roads.terrain.is_empty() else cfg()
	return String(sites.get("nodes", {}).get(node_id, default_type()))


## Terrain on the road edge a-b (either order).
static func of_edge(a: String, b: String, roads: RoadGraph = null) -> String:
	if a == b:
		return of_node(a, roads)
	var sites: Dictionary = roads.terrain if roads != null and not roads.terrain.is_empty() else cfg()
	var edges: Dictionary = sites.get("edges", {})
	if edges.has(a + "|" + b):
		return String(edges[a + "|" + b])
	return String(edges.get(b + "|" + a, default_type()))


## Where an army stands: its node when stopped on one (or within `node_snap`
## m of it on its edge), else the edge it walks.
static func of_army(a: Army, roads: RoadGraph, node_snap: float = 4.0) -> String:
	if a == null:
		return default_type()
	if a.off_road or a.path.size() < 2:
		return of_node(a.location(), roads)
	var e: Array[String] = a.current_edge()
	if e[0] == e[1]:
		return of_node(e[0], roads)
	var p: Vector3 = a.position(roads)
	for n: String in e:
		if roads.nodes.has(n) and roads.position_of(n).distance_to(p) <= node_snap:
			return of_node(n, roads)
	return of_edge(e[0], e[1], roads)


## Terrain along a path: [{"from", "to", "terrain"}] for every non-open edge,
## plus the end node when it is not open (pre-attack preview).
static func along(path: Array, roads: RoadGraph = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in range(1, path.size()):
		var t: String = of_edge(String(path[i - 1]), String(path[i]), roads)
		if t != OPEN:
			out.append({"from": String(path[i - 1]), "to": String(path[i]), "terrain": t})
	return out

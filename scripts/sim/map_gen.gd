class_name MapGen
extends RefCounted
## Seeded layouts in the same format as the hand-made map. Each town has a
## ring of identical build-anywhere resource plots and an approach to the
## Exchange. The generator's RNG never advances the match RNG.

const CLASSIC := "classic"
const RIVERLANDS := "riverlands"
const HIGHLANDS := "highlands"
const CROSSROADS := "crossroads"
const STYLES: Array[String] = [CLASSIC, RIVERLANDS, HIGHLANDS, CROSSROADS]
const SIZES: Array[String] = ["small", "normal", "large"]
const NORMAL := "normal"
const BASE_EXTENT := 120.0
const TOWN_RADII := {"small": 96.0, "normal": 112.0, "large": 136.0}
const RIVER_WIDTH := 12.0
const BANK := 8.0
const LANDMARKS := {
	"stones": "Standing Stones",
	"tower": "Ruined Tower",
	"mill": "Windmill Hill",
	"shrine": "Lake Shrine",
}
const NEUTRAL_NAMES: Array[String] = ["Briarholt", "Rook's Rest"]

## When false (data/map.json `forts_enabled`), generated and classic maps keep
## the old fort road nodes as waypoints but spawn no fort sites. The placement
## and capture code stays in place so forts can be turned back on later.
static func forts_enabled() -> bool:
	return bool(Defs.map.get("forts_enabled", true))


static func set_forts_enabled(on: bool) -> void:
	Defs.map["forts_enabled"] = on


static func apply_fort_flag(map: Dictionary) -> Dictionary:
	if forts_enabled():
		return map
	map["forts"] = []
	for node: Dictionary in map.get("nodes", []):
		if String(node.get("kind", "")) == "fort":
			node["kind"] = "waypoint"
	return map


static func generate(seed_value: int, style: String = CLASSIC, map_size: String = NORMAL,
		ai_count: int = 3, roster: Dictionary = {}) -> Dictionary:
	if style == CLASSIC or style not in STYLES:
		var classic: Dictionary = Defs.map.duplicate(true)
		if not roster.is_empty():
			for t: Dictionary in classic["towns"]:
				if t["owner"] != "player" and not roster.has(t["owner"]):
					t["owner"] = "neutral"
					t["capital"] = false
					t["color"] = "#a79a79"
		return apply_fort_flag(classic)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var radius: float = float(TOWN_RADII.get(map_size, TOWN_RADII[NORMAL])) + rng.randf_range(-4.0, 4.0)
	var rotation: float = rng.randf_range(0.0, TAU)
	var extent: float = radius + 52.0
	var map: Dictionary = {
		"towns": _towns(map_size, ai_count, roster), "forts": Defs.map["forts"].duplicate(true),
		"owners": Defs.map["owners"].duplicate(true), "nodes": [], "edges": [],
		"terrain": {"nodes": {}, "edges": {}}, "terrain_tiles": [], "outskirts": [],
		"landmarks": [], "extent": extent,
		"extra_trade_offers": 1 if style == CROSSROADS else 0,
	}
	var river: bool = style == RIVERLANDS
	var exchange: String = "exchange"
	_add_node(map, exchange, Vector2.ZERO, rotation, "exchange", "Lumbria Exchange")
	if river:
		map["river"] = {"from": _pos(Vector2(-extent, 0.0), rotation),
			"to": _pos(Vector2(extent, 0.0), rotation), "width": RIVER_WIDTH}
		map["terrain"]["nodes"][exchange] = "bridge"
		for side: int in [-1, 1]:
			var bank: String = _bank_id(side)
			_add_node(map, bank, Vector2(0.0, BANK * side), rotation, "waypoint", "Exchange Bridge")
			_link(map, bank, exchange, "bridge")

	var town_sites: Array[Vector2] = []
	var approaches: Array[Vector2] = []
	var towns: Array = map["towns"].duplicate()
	for i: int in range(towns.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var town: Dictionary = towns[i]
		towns[i] = towns[j]
		towns[j] = town
	var count: int = towns.size()
	for i: int in count:
		var angle: float = (float(i) + 0.25) * TAU / count + rng.randf_range(-0.045, 0.045)
		var town: Vector2 = Vector2.from_angle(angle) * (radius + rng.randf_range(-3.0, 3.0))
		if river:
			town.y = signf(town.y) * maxf(absf(town.y), 44.0)
		var approach: Vector2 = town * rng.randf_range(0.52, 0.61)
		var town_id: String = towns[i]["id"]
		var approach_id: String = _approach_id(i)
		var terrain: String
		match style:
			HIGHLANDS:
				terrain = "pass"
			RIVERLANDS:
				terrain = "forest" if rng.randf() < 0.65 else "hill"
			_:
				terrain = "hill" if rng.randf() < 0.35 else "forest"
		_add_node(map, town_id, town, rotation, "town", towns[i]["name"])
		_add_node(map, approach_id, approach, rotation, "waypoint",
			"%s Pass" % towns[i]["name"] if terrain == "pass" else "")
		map["terrain"]["nodes"][approach_id] = terrain
		_link(map, town_id, approach_id, terrain if terrain != "pass" else "hill")
		_link(map, approach_id, _bank_id(signf(approach.y)) if river else exchange, terrain)
		_add_outskirts(map, town_id, town.rotated(rotation))
		town_sites.append(town)
		approaches.append(approach)

	# Crossroads has roads both around the outskirts and around the inner
	# junctions. Riverlands connects its inner ring only at bridge crossings.
	if count > 2 and style != HIGHLANDS:
		for i: int in count:
			var next: int = (i + 1) % count
			if river:
				_link_river(map, i, next, approaches, rotation)
			else:
				_link(map, _approach_id(i), _approach_id(next))
				var bypass: String = "bypass_%d" % i
				var mid: Vector2 = (town_sites[i] + town_sites[next]).normalized() * radius
				_add_node(map, bypass, mid, rotation)
				_link(map, towns[i]["id"], bypass)
				_link(map, bypass, towns[next]["id"])
	elif count == 2 and river:
		_link_river(map, 0, 1, approaches, rotation)
	elif count == 2 and style == CROSSROADS:
		# Two parallel bypasses give even a duel a choice of routes.
		for i: int in 2:
			var bypass: String = "bypass_%d" % i
			var direction: Vector2 = town_sites[0].normalized().orthogonal()
			_add_node(map, bypass, direction * radius * (1.0 if i == 0 else -1.0), rotation)
			_link(map, towns[0]["id"], bypass)
			_link(map, bypass, towns[1]["id"])

	if forts_enabled():
		_add_forts(map, approaches, radius, rotation)
	else:
		map["forts"] = []
	_add_scenery(map, rng, approaches, rotation)
	return apply_fort_flag(map)


static func _towns(map_size: String, ai_count: int, roster: Dictionary) -> Array:
	var count: int = clampi(ai_count, 1, 3) + 1
	var templates: Array = Defs.map["towns"]
	var list: Array = templates.slice(0, count).duplicate(true)
	if not roster.is_empty():
		list = templates.filter(func(t: Dictionary) -> bool:
			return t["owner"] == "player" or roster.has(t["owner"])).duplicate(true)
		count = list.size()
	var extras: int = 0
	match map_size:
		"normal":
			extras = 1 if count < 4 else 0
		"large":
			extras = 2
	for i: int in extras:
		list.append({"id": "neutral_%d" % (i + 1), "name": NEUTRAL_NAMES[i],
			"owner": "neutral", "color": "#a79a79", "capital": false})
	return list


static func _pos(local: Vector2, rotation: float) -> Array:
	var p: Vector2 = local.rotated(rotation)
	return [p.x, 0.0, p.y]


static func point(pos: Array) -> Vector3:
	return Vector3(float(pos[0]), float(pos[1]), float(pos[2]))


static func _add_node(map: Dictionary, id: String, local: Vector2, rotation: float,
		kind: String = "waypoint", label: String = "") -> void:
	map["nodes"].append({"id": id, "kind": kind, "name": label, "pos": _pos(local, rotation)})


static func _approach_id(i: int) -> String:
	return "approach_%d" % i


static func _bank_id(side: float) -> String:
	return "bridge_north" if side < 0.0 else "bridge_south"


static func _link(map: Dictionary, a: String, b: String, terrain: String = "open") -> void:
	map["edges"].append([a, b])
	if terrain != "open":
		map["terrain"]["edges"][a + "|" + b] = terrain


static func _link_river(map: Dictionary, i: int, next: int, approaches: Array[Vector2],
		rotation: float) -> void:
	var a: Vector2 = approaches[i]
	var b: Vector2 = approaches[next]
	if signf(a.y) == signf(b.y):
		_link(map, _approach_id(i), _approach_id(next), "forest")
		return
	# Route between the banks via an actual bridge span with its own road edge.
	var x: float = lerpf(a.x, b.x, -a.y / (b.y - a.y))
	# Keep the outer crossings apart from the Exchange bridge.
	x = maxf(x, 32.0) if x >= 0.0 else minf(x, -32.0)
	var first: String = "crossing_%d_a" % i
	var second: String = "crossing_%d_b" % i
	_add_node(map, first, Vector2(x, BANK * signf(a.y)), rotation, "waypoint", "River Bridge")
	_add_node(map, second, Vector2(x, BANK * signf(b.y)), rotation)
	_link(map, _approach_id(i), first)
	_link(map, first, second, "bridge")
	_link(map, second, _approach_id(next))


static func _add_forts(map: Dictionary, approaches: Array[Vector2], radius: float,
		rotation: float) -> void:
	# The sites lie between pairs of towns, outside their outskirts. A short
	# spur to an approach keeps a fort off the main road and on its own bank.
	var count: int = approaches.size()
	for i: int in 2:
		var slot: int = i * floori(count * 0.5)
		var angle: float = (slot + 0.75) * TAU / count
		var fort: Vector2 = Vector2.from_angle(angle) * radius * 0.78
		var nearest: int = 0
		var best: float = INF
		for j: int in count:
			if map.has("river") and signf(approaches[j].y) != signf(fort.y):
				continue
			var distance: float = approaches[j].distance_squared_to(fort)
			if distance < best:
				nearest = j
				best = distance
		var id: String = map["forts"][i]["id"]
		_add_node(map, id, fort, rotation, "fort", "Westmarch Fort" if i == 0 else "Eastmarch Fort")
		_link(map, id, _approach_id(nearest))


static func _add_outskirts(map: Dictionary, town: String, center: Vector2) -> void:
	var count: int = int(Defs.econ("plots")["outside"])
	var inside: int = int(Defs.econ("plots")["inside"])
	var yaw: float = Outskirts.site_yaw(Vector3(center.x, 0.0, center.y))
	var radius: float = float(Defs.mil("field_ring"))
	for i: int in count:
		var angle: float = Outskirts.ring_angle(i, count) + yaw
		var p: Vector2 = center + Vector2(sin(angle), cos(angle)) * radius
		map["outskirts"].append({"town": town, "plot": i + inside, "pos": _pos(p, 0.0)})


static func _add_scenery(map: Dictionary, rng: RandomNumberGenerator,
		approaches: Array[Vector2], rotation: float) -> void:
	var graph: RoadGraph = RoadGraph.from_dict(map)
	var river: bool = map.has("river")
	for i: int in approaches.size():
		var approach: Vector2 = approaches[i]
		var terrain: String = map["terrain"]["edges"][_approach_id(i) + "|" +
			(_bank_id(signf(approach.y)) if river else "exchange")]
		var reach: float = rng.randf_range(10.0, 15.0)
		for side: int in [-1, 1]:
			var local: Vector2 = approach * 0.68 + approach.normalized().orthogonal() * reach * side
			var p: Vector2 = local.rotated(rotation)
			if _is_clear(graph, p, 8.0) and (not river or absf(local.y) >= RIVER_WIDTH * 0.5 + 8.0):
				map["terrain_tiles"].append({"type": "hill" if terrain == "pass" else terrain,
					"pos": _pos(p, 0.0), "radius": 8.0})
	var extent: float = float(map["extent"]) - 12.0
	for id: String in LANDMARKS:
		for _try: int in 180:
			var local := Vector2(rng.randf_range(-extent, extent), rng.randf_range(-extent, extent))
			var p: Vector2 = local.rotated(rotation)
			# Sample a disc so rotating the terrain keeps it within the map.
			if local.length() > extent or (river and absf(local.y) < RIVER_WIDTH * 0.5 + 12.0):
				continue
			if not _is_clear(graph, p, 12.0):
				continue
			if _near_scenery(map["landmarks"], p, 28.0) or _near_scenery(map["terrain_tiles"], p, 22.0):
				continue
			map["landmarks"].append({"id": id, "name": LANDMARKS[id], "pos": _pos(p, 0.0),
				"yaw": rng.randf_range(0.0, TAU)})
			break


static func _near_scenery(features: Array, p: Vector2, clearance: float) -> bool:
	for feature: Dictionary in features:
		var pos: Vector3 = point(feature["pos"])
		if p.distance_to(Vector2(pos.x, pos.z)) < clearance:
			return true
	return false


static func _is_clear(roads: RoadGraph, p: Vector2, clearance: float) -> bool:
	var pos := Vector3(p.x, 0.0, p.y)
	for id: String in roads.nodes:
		var kind: String = roads.nodes[id]["kind"]
		var radius: float = Outskirts.outer_radius() if kind == "town" else (17.0 if kind != "waypoint" else 0.0)
		if pos.distance_to(roads.position_of(id)) < radius + clearance:
			return false
	for edge: Array in roads.edges:
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(pos,
			roads.position_of(edge[0]), roads.position_of(edge[1]))
		if pos.distance_to(closest) < clearance:
			return false
	return true

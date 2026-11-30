class_name ClassicScenery
extends RefCounted
## Hand-placed landmarks and terrain. The placement checks also protect the
## debug map, which adds a town to the same layout.

const SITE_CLEARANCE := 16.0
const TOWN_CLEARANCE := 40.0
const ROAD_CLEARANCE := 2.6
const BANK_CLEARANCE := 2.0
const TREE_COUNT := 440
const ROCK_COUNT := 105
const SIGN_JUNCTIONS: Array[String] = ["crossroads", "north_cross", "east_cross", "east_north"]
const MILESTONE_JUNCTIONS: Array[String] = ["wp_s", "wp_n", "wp_w", "wp_e"]


static func is_clear(roads: RoadGraph, p: Vector3, radius: float,
		river: Array[Vector3], water_width: float) -> bool:
	if MapScenery.river_distance(river, p) < water_width * 0.5 + BANK_CLEARANCE + radius:
		return false
	for e: Array in roads.edges:
		if MapScenery.segment_distance(p, roads.position_of(e[0]), roads.position_of(e[1])) < ROAD_CLEARANCE + radius:
			return false
	for id: String in roads.nodes:
		var kind: String = roads.nodes[id]["kind"]
		if kind == "waypoint":
			continue
		var clearance: float = TOWN_CLEARANCE if kind == "town" else SITE_CLEARANCE
		if p.distance_to(roads.position_of(id)) < clearance + radius:
			return false
	return true


static func features(roads: RoadGraph, data: Dictionary) -> Array[Dictionary]:
	var river: Dictionary = data.get("river", {})
	var points: Array[Vector3] = MapScenery.river_points(river)
	var width: float = float(river.get("width", 0.0))
	var props: Array[Dictionary] = []
	for feature: Dictionary in data.get("landmarks", []) + data.get("scenery", []):
		if is_clear(roads, MapGen.point(feature["pos"]), float(feature["radius"]), points, width):
			props.append(feature)
	for id: String in SIGN_JUNCTIONS + MILESTONE_JUNCTIONS:
		var center: Vector3 = roads.position_of(id)
		for i: int in 12:
			var angle: float = i * TAU / 12.0
			var p: Vector3 = center + Vector3(cos(angle), 0, sin(angle)) * 6.0
			if not is_clear(roads, p, 1.1, points, width) or overlaps(props, p, 1.1):
				continue
			props.append({"id": "signpost" if id in SIGN_JUNCTIONS else "milestone",
				"pos": [p.x, 0.0, p.z], "radius": 1.1, "yaw": -angle})
			break
	return props


static func overlaps(features_on_map: Array, p: Vector3, radius: float) -> bool:
	for feature: Dictionary in features_on_map:
		if p.distance_to(MapGen.point(feature["pos"])) < float(feature["radius"]) + radius:
			return true
	return false


## Deterministic instance transforms for the pines, broadleaves, and rocks.
static func scatter(roads: RoadGraph, data: Dictionary, props: Array[Dictionary], extent: float) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var woods: Array = data["woodlands"]
	var river: Dictionary = data["river"]
	var points: Array[Vector3] = MapScenery.river_points(river)
	var width: float = float(river["width"])
	var pines: Array[Transform3D] = []
	var broadleaves: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	for i: int in 6000:
		if pines.size() + broadleaves.size() >= TREE_COUNT and rocks.size() >= ROCK_COUNT:
			break
		var p := Vector3(rng.randf_range(-extent, extent), 0.0, rng.randf_range(-extent, extent))
		if i % 4 != 0:
			var grove: Dictionary = woods[rng.randi_range(0, woods.size() - 1)]
			var angle: float = rng.randf_range(0.0, TAU)
			var radius: float = sqrt(rng.randf()) * float(grove["radius"])
			p = MapGen.point(grove["pos"]) + Vector3(cos(angle), 0.0, sin(angle)) * radius
		var scale_factor: float = rng.randf_range(0.68, 1.48)
		var is_rock: bool = rocks.size() < ROCK_COUNT and (i % 5 == 0 or pines.size() + broadleaves.size() >= TREE_COUNT)
		var footprint: float = scale_factor * (1.0 if is_rock else 1.7)
		if not is_clear(roads, p, footprint, points, width) or overlaps(props, p, footprint):
			continue
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		var shape := Vector3(scale_factor, scale_factor * rng.randf_range(0.8, 1.24), scale_factor)
		var xf := Transform3D(basis.scaled(shape), p)
		if is_rock:
			rocks.append(xf)
		elif pines.size() + broadleaves.size() < TREE_COUNT:
			if rng.randf() < 0.33:
				broadleaves.append(xf)
			else:
				pines.append(xf)
	return {"pines": pines, "broadleaves": broadleaves, "rocks": rocks}


static func build(parent: Node3D, props: Array[Dictionary]) -> void:
	var pieces := Node3D.new()
	var roadside := {"signpost": [], "milestone": []}
	for entry: Dictionary in props:
		var kind: String = entry["id"]
		if roadside.has(kind):
			var xf := Transform3D(Basis(Vector3.UP, float(entry["yaw"])), MapGen.point(entry["pos"]))
			roadside[kind].append(xf)
			continue
		if kind in ["mill", "shrine", "tower", "stones"]:
			MapScenery.landmark(pieces, entry)
			continue
		var model := Node3D.new()
		model.position = MapGen.point(entry["pos"])
		model.rotation.y = float(entry["yaw"])
		pieces.add_child(model)
		var radius: float = float(entry["radius"])
		match kind:
			"hill", "cliff":
				_hillside(model, radius, kind == "cliff")
			"field":
				_field(model, radius)
			"hamlet":
				_hamlet(model)
			"watchtower":
				_watchtower(model)
	MeshKit.bake_primitives(parent, pieces, "ClassicScenery")
	for kind: String in roadside:
		if roadside[kind].is_empty():
			continue
		var prop := Node3D.new()
		if kind == "signpost":
			MeshKit.box(prop, Vector3(0.17, 2.4, 0.17), Vector3.UP * 1.2, Palette.WOOD_DARK)
			MeshKit.box(prop, Vector3(1.65, 0.36, 0.15), Vector3(0.25, 1.95, 0), Palette.TIMBER)
			MeshKit.box(prop, Vector3(1.32, 0.32, 0.15), Vector3(-0.17, 1.48, 0), Palette.TIMBER, 1.3)
		else:
			MeshKit.cylinder(prop, 0.46, 1.08, Vector3.UP * 0.54, Palette.STONE, 5, 0.34)
			MeshKit.cone(prop, 0.36, 0.36, Vector3.UP * 1.26, Palette.STONE.lightened(0.22), 5)
		var batch: MultiMeshInstance3D = WorldDetail.batch(MeshKit.primitive_mesh(prop), roadside[kind])
		batch.name = kind.capitalize()
		batch.visibility_range_end = WorldDetail.SMALL_PROP_RANGE
		parent.add_child(batch)
		prop.free()


static func _hillside(model: Node3D, radius: float, cliff: bool) -> void:
	var h: float = radius * (0.84 if cliff else 0.44)
	var color := Color("#788177") if cliff else Color("#76824f")
	MeshKit.cylinder(model, radius, h, Vector3.UP * h * 0.5, color, 7, radius * 0.62)
	MeshKit.cylinder(model, radius * 0.62, h * 0.48, Vector3.UP * h * 1.24,
		color.lightened(0.12), 7, radius * (0.49 if cliff else 0.25))
	if cliff:
		MeshKit.cylinder(model, radius * 0.27, h * 0.8, Vector3(radius * 0.59, h * 0.4, 0),
			Color("#8f9385"), 5, radius * 0.22)


static func _field(model: Node3D, radius: float) -> void:
	MeshKit.box(model, Vector3(radius * 1.6, 0.025, radius * 1.12), Vector3.UP * 0.03, Color("#775a39"))
	var stagger: int = roundi(absf(model.position.x + model.position.z)) % 3
	for i: int in 6:
		var color: Color = [Color("#c2a365"), Color("#a88d4c"), Color("#8c9953")][(i + stagger) % 3]
		MeshKit.box(model, Vector3(radius * 0.17, 0.10, radius * 0.94),
			Vector3(radius * (i - 2.5) * 0.24, 0.075, 0), color)
	MeshKit.box(model, Vector3(radius * 1.45, 0.26, 0.29), Vector3(0, 0.13, radius * 0.55), Palette.STONE)


static func _hamlet(model: Node3D) -> void:
	var cottages: Array[Vector3] = [Vector3(-2.45, 0, 0.4), Vector3(1.25, 0, -2.15), Vector3(2.15, 0, 2.0)]
	for i: int in cottages.size():
		var p: Vector3 = cottages[i]
		var yaw: float = i * 0.39
		var roof: Color = [Palette.ROOF_TILE, Palette.ROOF_ORANGE, Palette.WOOD_DARK][i]
		MeshKit.box(model, Vector3(2.1, 1.6, 1.9), p + Vector3.UP * 0.8, Color("#d4c2a1"), yaw)
		MeshKit.roof(model, Vector3(2.5, 1.05, 2.3), p + Vector3.UP * 2.06, roof, yaw)
		MeshKit.box(model, Vector3(0.38, 1.12, 0.15), p + Vector3(0, 0.56, 0.91).rotated(Vector3.UP, yaw), Palette.WOOD_DARK)
		MeshKit.box(model, Vector3(0.34, 1.24, 0.34), p + Vector3(0.65, 2.0, 0), Palette.STONE)


static func _watchtower(model: Node3D) -> void:
	MeshKit.cylinder(model, 1.45, 4.0, Vector3.UP * 2.0, Palette.STONE, 7, 1.1)
	MeshKit.box(model, Vector3(2.7, 0.28, 2.7), Vector3.UP * 4.0, Palette.TIMBER)
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			MeshKit.box(model, Vector3(0.19, 1.45, 0.19), Vector3(x * 1.12, 4.8, z * 1.12), Palette.WOOD_DARK)
	MeshKit.roof(model, Vector3(3.2, 1.2, 3.2), Vector3.UP * 5.94, Palette.ROOF_TILE)

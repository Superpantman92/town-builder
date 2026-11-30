extends Node3D
## Builds the world map from Game.roads: terrain, dirt roads, towns, forts,
## the Exchange, and pines and rocks scattered off-road (MultiMesh so the
## web build stays cheap). The tree and rock models come from scenes/art/.

const TOWN_SCENE: PackedScene = preload("res://scenes/art/town.tscn")
const FORT_SCENE: PackedScene = preload("res://scenes/art/fort.tscn")
const EXCHANGE_SCENE: PackedScene = preload("res://scenes/art/exchange.tscn")
const PINE_SCENE: PackedScene = preload("res://scenes/art/pine_tree.tscn")
const BROADLEAF_SCENE: PackedScene = preload("res://scenes/art/broadleaf_tree.tscn")
const ROCK_SCENE: PackedScene = preload("res://scenes/art/rock.tscn")
const ROAD_WIDTH := 3.2
const TREE_COUNT := 260
const ROCK_COUNT := 70

## Node id -> spawned Node3D for towns, forts and the Exchange.
var sites: Dictionary = {}


func _ready() -> void:
	build()


## Rebuild the map after the debug scenario replaces its initial sites.
func rebuild() -> void:
	for child: Node in get_children():
		child.free()
	sites.clear()
	build()


func build() -> void:
	var roads: RoadGraph = Game.roads
	var extent: float = Game.map_extent()
	MeshKit.box(self, Vector3(extent * 6.0, 1.0, extent * 6.0), Vector3(0, -0.5, 0), Palette.GRASS)
	MapScenery.build(self, Game.map_data)
	var classic: bool = Game.map_data.has("classic_revision")
	var props: Array[Dictionary] = []
	if classic:
		_build_classic_roads(roads)
		props = ClassicScenery.features(roads, Game.map_data)
		ClassicScenery.build(self, props)
	else:
		_build_roads(roads)
	for id: String in roads.nodes:
		var n: Dictionary = roads.nodes[id]
		var site: Node3D = null
		match n["kind"]:
			"town":
				site = TOWN_SCENE.instantiate()
				site.set("town_id", id)
			"fort":
				site = FORT_SCENE.instantiate()
				site.set("display_name", n["name"])
				site.set("fort_id", id)
			"exchange":
				site = EXCHANGE_SCENE.instantiate()
		if site == null:
			continue
		site.name = id
		var pos: Vector3 = n["pos"]
		site.position = pos
		# Face the gate (+Z) toward the map centre.
		if pos.length() > 0.1:
			site.rotation.y = atan2(-pos.x, -pos.z)
		add_child(site)
		sites[id] = site
	if classic:
		_scatter_classic(roads, props)
	else:
		_scatter(roads)


func _build_classic_roads(roads: RoadGraph) -> void:
	var pieces := Node3D.new()
	var river: Dictionary = Game.map_data["river"]
	var points: Array[Vector3] = MapScenery.river_points(river)
	for e: Array in roads.edges:
		var a: Vector3 = roads.position_of(e[0])
		var b: Vector3 = roads.position_of(e[1])
		var type: String = Terrain.route_type(e[0], e[1], roads)
		var ink: Color = Palette.ROAD
		match type:
			"track":
				ink = Color("#7f794d")
			"pass":
				ink = Color("#8d8176")
			"ford":
				ink = Color("#8f9176")
		var d: Vector3 = b - a
		MeshKit.box(pieces, Vector3(RoadStyle.WIDTHS[type], 0.04, d.length()),
			(a + b) * 0.5 + Vector3.UP * 0.02, ink, atan2(d.x, d.z))
		if type == "bridge" or type == "ford":
			var crossing: Array[Vector3] = MapScenery.river_crossing(a, b, river)
			if not crossing.is_empty():
				if type == "bridge":
					MapScenery.bridge(pieces, crossing[0], crossing[1])
				else:
					MapScenery.ford(pieces, crossing[0], crossing[1])
	for id: String in roads.ids_of_kind("waypoint"):
		if MapScenery.river_distance(points, roads.position_of(id)) < float(river["width"]) * 0.5:
			continue
		var t: String = Terrain.of_node(id, roads)
		var color: Color = Palette.ROAD if t not in ["pass", "forest", "ford"] else RoadStyle.color("track" if t == "forest" else t).darkened(0.22)
		MeshKit.cylinder(pieces, 1.6, 0.04, roads.position_of(id) + Vector3.UP * 0.021, color, 8)
	MeshKit.bake_primitives(self, pieces, "ClassicRoads")


func _build_roads(roads: RoadGraph) -> void:
	for e: Array in roads.edges:
		var a: Vector3 = roads.position_of(e[0])
		var b: Vector3 = roads.position_of(e[1])
		if Game.map_data.has("river") and Terrain.of_edge(e[0], e[1], roads) == "bridge":
			MapScenery.bridge(self, a, b)
			continue
		var d: Vector3 = b - a
		var mid: Vector3 = (a + b) / 2.0
		MeshKit.box(self, Vector3(ROAD_WIDTH, 0.06, d.length()), mid + Vector3(0, 0.03, 0), Palette.ROAD, atan2(d.x, d.z))
	for id: String in roads.nodes:
		if roads.nodes[id]["kind"] == "waypoint":
			MeshKit.cylinder(self, ROAD_WIDTH * 0.6, 0.06, roads.position_of(id) + Vector3(0, 0.035, 0), Palette.ROAD, 8)


static func distance_to_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab: Vector3 = b - a
	var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## True if a point is clear of roads and sites, so scenery can go there.
static func is_clear(roads: RoadGraph, p: Vector3) -> bool:
	for e: Array in roads.edges:
		if distance_to_segment(p, roads.position_of(e[0]), roads.position_of(e[1])) < ROAD_WIDTH + 2.5:
			return false
	for id: String in roads.nodes:
		var kind: String = roads.nodes[id]["kind"]
		var r: float = 40.0 if kind == "town" else (16.0 if kind != "waypoint" else 0.0)
		if p.distance_to(roads.position_of(id)) < r:
			return false
	return true


func _scatter(roads: RoadGraph) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 if Game.map_style == MapGen.CLASSIC else Game.match_seed
	var extent: float = Game.map_extent()
	var scenery: Array = Game.map_data.get("landmarks", []) + Game.map_data.get("terrain_tiles", [])
	var river: Dictionary = Game.map_data.get("river", {})
	var tree_xf: Array[Transform3D] = []
	var rock_xf: Array[Transform3D] = []
	var tries: int = 0
	while (tree_xf.size() < TREE_COUNT or rock_xf.size() < ROCK_COUNT) and tries < 6000:
		tries += 1
		var p := Vector3(rng.randf_range(-extent, extent), 0, rng.randf_range(-extent, extent))
		if not is_clear(roads, p):
			continue
		if not river.is_empty() and distance_to_segment(p, MapGen.point(river["from"]),
				MapGen.point(river["to"])) < float(river["width"]) * 0.5 + 3.0:
			continue
		if scenery.any(func(feature: Dictionary) -> bool: return p.distance_to(MapGen.point(feature["pos"])) < 10.0):
			continue
		var s: float = rng.randf_range(0.7, 1.4)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), p)
		if tree_xf.size() < TREE_COUNT and (rock_xf.size() >= ROCK_COUNT or rng.randf() < 0.8):
			tree_xf.append(xf)
		elif rock_xf.size() < ROCK_COUNT:
			rock_xf.append(xf)
	_multimesh_from(PINE_SCENE, tree_xf)
	_multimesh_from(ROCK_SCENE, rock_xf)


func _scatter_classic(roads: RoadGraph, props: Array[Dictionary]) -> void:
	var instances: Dictionary = ClassicScenery.scatter(roads, Game.map_data, props, Game.map_extent())
	_multimesh_from(PINE_SCENE, instances["pines"])
	_multimesh_from(BROADLEAF_SCENE, instances["broadleaves"])
	_multimesh_from(ROCK_SCENE, instances["rocks"])


## One MultiMeshInstance3D per mesh part of the art scene.
func _multimesh_from(scene: PackedScene, transforms: Array[Transform3D]) -> void:
	var model: Node3D = scene.instantiate()
	for child: Node in model.get_children():
		var part := child as MeshInstance3D
		if part == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part.mesh
		mm.instance_count = transforms.size()
		for i: int in transforms.size():
			mm.set_instance_transform(i, transforms[i] * part.transform)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = part.material_override
		add_child(mmi)
	model.free()


## Nearest site (town / fort / exchange id) within `radius` of a ground point.
func site_at(p: Vector3, radius: float = 24.0) -> String:
	var best: String = ""
	var best_d: float = radius
	for id: String in sites:
		var d: float = Vector2(p.x, p.z).distance_to(Vector2(sites[id].position.x, sites[id].position.z))
		if d < best_d:
			best_d = d
			best = id
	return best

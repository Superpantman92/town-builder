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
const SCENERY_CELL := 112.0
const FOLIAGE_RANGE: Array[float] = [260.0, 310.0, 380.0]
const FOLIAGE_DETAIL: Array[float] = [0.0, 85.0, 155.0]

var _foliage: Array[MultiMeshInstance3D] = []
var _detailed_foliage: Array[MultiMeshInstance3D] = []
var _rocks: Array[MultiMeshInstance3D] = []
var _ground: MeshInstance3D
var _river: MeshInstance3D
var _verges: MeshInstance3D
var _shallows: MeshInstance3D
var _ground_finish: ShaderMaterial
var _water_finish: ShaderMaterial
var _lake_sites: Array[Dictionary] = []
var _fords: Array[Array] = []
var _snow_mix: float = 0.0

## Node id -> spawned Node3D for towns, forts and the Exchange.
var sites: Dictionary = {}


func _ready() -> void:
	Settings.changed.connect(_apply_scenery_quality)
	build()


## Rebuild the map after the debug scenario replaces its initial sites.
func rebuild() -> void:
	for child: Node in get_children():
		child.free()
	sites.clear()
	_foliage.clear()
	_detailed_foliage.clear()
	_rocks.clear()
	_verges = null
	_shallows = null
	_lake_sites.clear()
	_fords.clear()
	build()


func build() -> void:
	var roads: RoadGraph = Game.roads
	var extent: float = Game.map_extent()
	_ground = MeshKit.box(self, Vector3(extent * 6.0, 1.0, extent * 6.0), Vector3(0, -0.5, 0), Palette.GRASS)
	_ground.name = "Ground"
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_river = MapScenery.build(self, Game.map_data)
	var classic: bool = Game.map_data.has("classic_revision")
	var props: Array[Dictionary] = []
	if classic:
		_build_classic_roads(roads)
		props = ClassicScenery.features(roads, Game.map_data)
		ClassicScenery.build(self, props)
	else:
		_build_roads(roads)
	var landmarks: Array = props if classic else Game.map_data.get("landmarks", [])
	for feature: Dictionary in landmarks:
		if feature["id"] == "shrine":
			_lake_sites.append(feature)
		var caption: String = feature.get("name", "")
		if caption != "":
			var label := SiteLabel.new(caption, 26, Color("#e8d5a6"), SiteLabel.Priority.LANDMARK)
			label.position = MapGen.point(feature["pos"]) + Vector3.UP * 7.5
			add_child(label)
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
	_apply_scenery_quality()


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
					_fords.append(crossing)
	for id: String in roads.ids_of_kind("waypoint"):
		if MapScenery.river_distance(points, roads.position_of(id)) < float(river["width"]) * 0.5:
			continue
		var t: String = Terrain.of_node(id, roads)
		var color: Color = Palette.ROAD
		if t in ["pass", "forest", "ford"]:
			var route_type: String = "track" if t == "forest" else t
			color = (RoadStyle.COLORS[route_type] as Color).darkened(0.22)
		MeshKit.cylinder(pieces, 1.6, 0.04, roads.position_of(id) + Vector3.UP * 0.021, color, 8)
	MeshKit.bake_primitives(self, pieces, "ClassicRoads")


func _build_roads(roads: RoadGraph) -> void:
	for e: Array in roads.edges:
		var a: Vector3 = roads.position_of(e[0])
		var b: Vector3 = roads.position_of(e[1])
		var route: String = Terrain.of_edge(e[0], e[1], roads)
		if Game.map_data.has("river"):
			if route == "bridge":
				MapScenery.bridge(self, a, b)
				continue
			if route == "ford":
				var crossing: Array[Vector3] = MapScenery.river_crossing(a, b, Game.map_data["river"])
				if not crossing.is_empty():
					MapScenery.ford(self, crossing[0], crossing[1])
					_fords.append(crossing)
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
	_scatter_type(PINE_SCENE, tree_xf)
	_scatter_type(ROCK_SCENE, rock_xf)


func _scatter_classic(roads: RoadGraph, props: Array[Dictionary]) -> void:
	var instances: Dictionary = ClassicScenery.scatter(roads, Game.map_data, props, Game.map_extent())
	_scatter_type(PINE_SCENE, instances["pines"])
	_scatter_type(BROADLEAF_SCENE, instances["broadleaves"])
	_scatter_type(ROCK_SCENE, instances["rocks"])


func _scatter_type(scene: PackedScene, transforms: Array[Transform3D]) -> void:
	var model: Node3D = scene.instantiate()
	var mesh: Mesh = MeshKit.primitive_mesh(model)
	model.free()
	var lod: CylinderMesh
	if scene != ROCK_SCENE:
		lod = CylinderMesh.new()
		lod.radial_segments = 5
		lod.rings = 0
		lod.height = 3.6
		lod.bottom_radius = 1.5
		lod.top_radius = 0.85 if scene == BROADLEAF_SCENE else 0.0
		lod.material = MeshKit.material(Color("#647f37") if scene == BROADLEAF_SCENE else Palette.PINE)
	var cells: Dictionary[Vector2i, Array] = {}
	for xf: Transform3D in transforms:
		var cell := Vector2i(floori(xf.origin.x / SCENERY_CELL), floori(xf.origin.z / SCENERY_CELL))
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(xf)
	for cell: Vector2i in cells:
		var center := Vector3((cell.x + 0.5) * SCENERY_CELL, 0.0, (cell.y + 0.5) * SCENERY_CELL)
		var batch: MultiMeshInstance3D = WorldDetail.batch(mesh, cells[cell], center)
		if lod == null:
			_rocks.append(batch)
		else:
			_detailed_foliage.append(batch)
			var simplified: MultiMeshInstance3D = WorldDetail.batch(lod, cells[cell], center)
			simplified.position.y = 1.8
			_foliage.append(simplified)
			add_child(simplified)
		add_child(batch)


func _apply_scenery_quality() -> void:
	var quality: int = Settings.graphics_quality
	_apply_surface_quality(quality > Settings.GraphicsQuality.LOW)
	var density: float = Settings.scenery_density()
	var detail: float = FOLIAGE_DETAIL[quality]
	for batch: MultiMeshInstance3D in _foliage:
		batch.visibility_range_begin = detail
		batch.visibility_range_end = FOLIAGE_RANGE[quality]
		batch.multimesh.visible_instance_count = ceili(batch.multimesh.instance_count * density)
	for batch: MultiMeshInstance3D in _detailed_foliage:
		batch.visible = detail > 0.0
		batch.visibility_range_end = detail
		batch.multimesh.visible_instance_count = ceili(batch.multimesh.instance_count * density)
	for batch: MultiMeshInstance3D in _rocks:
		batch.visibility_range_end = WorldDetail.SMALL_PROP_RANGE
		batch.multimesh.visible_instance_count = ceili(batch.multimesh.instance_count * density)


func _apply_surface_quality(detailed: bool) -> void:
	if detailed:
		if _ground_finish == null:
			_ground_finish = TerrainFinish.ground()
			_ground_finish.set_shader_parameter("snow_mix", _snow_mix)
			_water_finish = TerrainFinish.water()
		if _verges == null:
			_verges = TerrainFinish.shoulders(Game.roads, Game.map_data.has("classic_revision"), self)
			_shallows = TerrainFinish.shallows(self, _lake_sites, _fords, _water_finish)
		_water_finish.set_shader_parameter("flow_speed", 0.0 if Settings.reduce_motion else 1.0)
	_ground.material_override = _ground_finish if detailed else MeshKit.material(Palette.GRASS)
	if _river != null:
		_river.material_override = _water_finish if detailed else null
	for detail: MeshInstance3D in [_verges, _shallows]:
		if detail != null:
			detail.visible = detailed


func set_snow_mix(value: float) -> void:
	_snow_mix = value
	if _ground_finish != null:
		_ground_finish.set_shader_parameter("snow_mix", value)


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

class_name YardDressing
extends Node3D
## A visual layer for the player yard. Updates when its built layout changes.

const GROUND_SHADER: Shader = preload("res://scripts/yard_ground.gdshader")
const PROP_MESHES: GDScript = preload("res://scripts/yard_prop_meshes.gd")

@export var scatter_seed: int = 4127

var paths: YardPaths
var _town: Town
var _walls: PerimeterWalls
var _grass: MultiMesh
var _flowers: MultiMesh
var _pebbles: MultiMesh
var _barrels: MultiMesh
var _noise: FastNoiseLite = FastNoiseLite.new()
var _exclusions: Array[Rect2] = []
var _worker_lanes: Array[PackedVector2Array] = []
var _yardside_resources: Array[Node3D] = []
var _prop_positions: PackedVector3Array = PackedVector3Array()


func bind(town: Town, island: MeshInstance3D) -> void:
	_town = town
	_walls = town.perimeter
	global_position = _walls.global_position
	_apply_ground(island)
	_noise.seed = scatter_seed
	_noise.frequency = 0.27
	paths = YardPaths.new()
	paths.name = "WornPaths"
	add_child(paths)
	_grass = _add_batch(&"Grass", PROP_MESHES.grass(), true)
	_flowers = _add_batch(&"Flowers", PROP_MESHES.flowers(), true)
	_pebbles = _add_batch(&"Pebbles", PROP_MESHES.pebble(), false)
	_barrels = _add_batch(&"Barrels", PROP_MESHES.barrel(), false)
	for node: Node in get_tree().get_nodes_in_group(Interactable.GROUP):
		if (node is MineableRock or node is HarvestableTree) and _walls.is_inside_perimeter((node as Node3D).global_position):
			_yardside_resources.append(node as Node3D)
	town.construction_started.connect(_rebuild.unbind(1))
	town.building_finished.connect(_rebuild.unbind(1))
	_rebuild()


## The positions uploaded to the four render batches, also available headless.
func prop_positions() -> PackedVector3Array:
	return _prop_positions


func _apply_ground(island: MeshInstance3D) -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = GROUND_SHADER
	material.set_shader_parameter("field_green", (island.material_override as StandardMaterial3D).albedo_color)
	material.set_shader_parameter("yard_centre", _xz(global_position))
	material.set_shader_parameter("gate_outward", _xz(_walls.global_basis * _walls.gate_outward))
	material.set_shader_parameter("wall_radius", _walls.inner_radius)
	island.material_override = material


func _rebuild() -> void:
	var forecourt: Rect2 = _town.hall.keep_out_rect()
	var obstacles: Array[Rect2] = _town.army_obstacles()
	# The stone and iron meshes extend past their routing boxes. Keep their
	# surroundings clear even while deposits are dormant or progression-locked.
	for resource: Node3D in _yardside_resources:
		var radius: float = Town.TREE_CLEARANCE if resource is HarvestableTree else Town.ROCK_CLEARANCE
		obstacles.append(_rect_at(resource.global_position, Vector2.ONE * radius))
	for child: Node in _town.get_children():
		if child is CaravanBoard:
			obstacles.append(_rect_at((child as Node3D).global_position, Vector2(1.3, 0.53)))
	for building: Node3D in _town.buildings:
		if building is Barracks:
			obstacles.append(_town.building_rect(building))
	if _town.rally_point != null:
		obstacles.append(_rect_at(_town.rally_point.global_position, Town.RALLY_HALF_SIZE))

	var console: Vector3 = _town.hall.delivery_position()
	var branches: Array[PackedVector2Array] = []
	for building: Node3D in _town.buildings:
		branches.append(_route_to_building(console, building, obstacles))
	paths.rebuild(_xz(_walls.gate_point(0.0)), _xz(console), forecourt, branches, obstacles, scatter_seed)
	_exclusions = obstacles.duplicate()
	_exclusions.append(forecourt)
	_exclusions.append(_town._gate_lane_rect())
	_update_worker_lanes(console)

	_prop_positions.clear()
	var barrels: Array[Transform3D] = _barrel_poses()
	_fill_batch(_barrels, barrels, 0.25)
	for pose: Transform3D in barrels:
		_exclusions.append(_rect_at(to_global(pose.origin), Vector2.ONE * 0.35))
	var grass: Array[Transform3D] = _plant_poses(1080, 0.27, scatter_seed + 1)
	grass.append_array(_plant_poses(230, 0.36, scatter_seed + 2, true))
	_fill_batch(_grass, grass, 0.43)
	_fill_batch(_flowers, _plant_poses(148, 0.26, scatter_seed + 3), 0.16)
	_fill_batch(_pebbles, _plant_poses(143, 0.20, scatter_seed + 4), 0.38)


func _route_to_building(console: Vector3, building: Node3D, obstacles: Array[Rect2]) -> PackedVector2Array:
	var front: Vector3 = building.global_basis.z.normalized()
	var half_size: Vector2 = _town.building_rect(building).size * 0.5
	var front_edge: float = half_size.dot(_xz(front).abs())
	var end: Vector3 = building.global_position + front * (front_edge + 0.65)
	var marker: Marker3D = building.get_node_or_null("DeliveryPoint") as Marker3D
	if building is Refinery:
		marker = (building as Refinery).worker_spot
	if marker != null:
		end = marker.global_position
		var distance: float = (end - building.global_position).dot(front)
		end += front * maxf(0.0, front_edge + 0.48 - distance)

	# Branches leave from the open side of the console and join the forecourt.
	var departure: Vector3 = console + _walls.global_basis * Vector3(0.0, 0.0, 0.95)
	var route: Array[Vector3] = []
	var planner: ArmyYardRoutes = ArmyYardRoutes.new(_town.sim)
	# Widen turns where there is room, with a narrower pass for tight plots.
	for margin: float in [0.42, 0.0, -0.13]:
		var expanded: Array[Rect2] = []
		for rect: Rect2 in obstacles:
			expanded.append(rect.grow(margin) if not rect.grow(0.74).has_point(_xz(end)) else rect)
		planner.set_obstacles(expanded)
		route = planner.plan(departure, end)
		if not route.is_empty():
			break
	if route.is_empty():
		route = _town.sim.plan_route(departure, end)

	var points: PackedVector2Array = PackedVector2Array([_xz(console), _xz(departure)])
	for point: Vector3 in route:
		if not _xz(point).is_equal_approx(points[-1]):
			points.append(_xz(point))
	return points


func _update_worker_lanes(console: Vector3) -> void:
	_worker_lanes.clear()
	var lumber: Lumberhouse = _town.lumberhouse()
	var mason: Masonhouse = _town.masonhouse()
	var gate: Vector3 = _walls.gate_point(-_town.gate_inside_depth)
	for resource: Node3D in _yardside_resources:
		var start: Vector3 = console
		if resource is HarvestableTree and lumber != null:
			start = lumber.delivery_position()
		elif resource is MineableRock and mason != null:
			start = mason.delivery_position()
		_add_worker_lane(start, resource.global_position)
	for site: ConstructionSite in _town.sites:
		_add_worker_lane(console, site.record.work_position)
	if lumber != null:
		_add_worker_lane(gate, lumber.delivery_position())


func _add_worker_lane(start: Vector3, finish: Vector3) -> void:
	var points: PackedVector2Array = PackedVector2Array([_xz(start)])
	for point: Vector3 in _town.sim.plan_route(start, finish):
		points.append(_xz(point))
	_worker_lanes.append(points)


func _add_batch(batch_name: StringName, shape: Mesh, two_sided: bool) -> MultiMesh:
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = shape
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	if two_sided:
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var view: MultiMeshInstance3D = MultiMeshInstance3D.new()
	view.name = batch_name
	view.multimesh = batch
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return batch


func _plant_poses(attempts: int, margin: float, roll_seed: int, tall: bool = false) -> Array[Transform3D]:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = roll_seed
	var poses: Array[Transform3D] = []
	for index: int in attempts:
		var angle: float = random.randf_range(0.0, TAU)
		var depth: float = _walls.inner_radius - (random.randf_range(0.51, 1.31) if tall else 1.22)
		var radius: float = depth if tall else sqrt(random.randf()) * depth
		var local: Vector2 = Vector2.from_angle(angle) * radius
		var size: float = random.randf_range(0.65, 1.2)
		var yaw: float = random.randf_range(0.0, TAU)
		var roll: float = random.randf()
		var spot: Vector2 = _xz(global_position) + local
		var density: float = _noise.get_noise_2dv(spot) * 0.45 + (0.91 if tall else 0.77)
		if roll > density or not _allows_prop(spot, margin, tall):
			continue
		var proportions: Vector3 = Vector3(size, size, size)
		if tall:
			proportions *= Vector3(1.19, 2.05, 1.19)
		poses.append(Transform3D(Basis(Vector3.UP, yaw).scaled(proportions), Vector3(local.x, 0.0, local.y)))
	return poses


func _barrel_poses() -> Array[Transform3D]:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = scatter_seed + 5
	var poses: Array[Transform3D] = []
	for group: int in 7:
		var angle: float = (float(group) + random.randf_range(0.28, 0.70)) * TAU / 7.0
		var outward: Vector2 = Vector2.from_angle(angle)
		var centre: Vector2 = outward * (_walls.inner_radius - 0.97)
		for index: int in random.randi_range(2, 3):
			var offset: Vector2 = outward.orthogonal() * ((index - 1) * 0.72)
			var local: Vector2 = centre + offset - outward * random.randf_range(0.0, 0.48)
			var size: float = random.randf_range(0.76, 1.12)
			var yaw: float = random.randf_range(0.0, TAU)
			if _allows_prop(_xz(global_position) + local, 0.36, true):
				poses.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size),
					Vector3(local.x, 0.0, local.y)))
	return poses


func _allows_prop(point: Vector2, margin: float, edge_prop: bool) -> bool:
	for rect: Rect2 in _exclusions:
		if rect.grow(margin).has_point(point):
			return false
	if paths.covers(point, margin):
		return false
	if edge_prop:
		for lane: PackedVector2Array in _worker_lanes:
			if YardPaths.near_line(lane, point, 1.0 + margin):
				return false
	return true


func _fill_batch(batch: MultiMesh, poses: Array[Transform3D], variation: float) -> void:
	batch.instance_count = poses.size()
	for index: int in poses.size():
		var pose: Transform3D = poses[index]
		var world_position: Vector3 = to_global(pose.origin)
		var tone: float = _noise.get_noise_2dv(_xz(world_position) * 5.1) * 0.5 + 0.5
		_prop_positions.append(world_position)
		batch.set_instance_transform(index, pose)
		batch.set_instance_color(index, Color.WHITE.lerp(Color(0.66, 0.73, 0.62), tone * variation))


static func _rect_at(position: Vector3, half_size: Vector2) -> Rect2:
	return Rect2(_xz(position) - half_size, half_size * 2.0)


static func _xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

@tool
class_name ScatteredProps
extends Node3D
## Jittered woodland grouped into patches for render culling and static collision.

const BROADLEAF: PackedScene = preload("res://assets/models/nature/tree_broadleaf.glb")
const CELL_SIZE: float = 7.0
const PATCH_CELLS: int = 5
const TREE_SCALE: float = 4.2
# Scaled mesh dimensions. The trunk cylinder fits the main shaft inside the flared roots.
const TRUNK_HEIGHT: float = 2.65
const TRUNK_RADIUS: float = 0.68
const CANOPY_RADIUS: float = 3.85
const ROCK_RADIUS: float = 0.9
const ROCK_CENTER_HEIGHT: float = 0.42
const ISLAND_CENTRE: Vector2 = Vector2(LumbriaMap.WORLD_CENTRE.x, LumbriaMap.WORLD_CENTRE.z)
const OUTER_RING_DENSITY: float = 0.96

@export var scatter_seed: int = 23019
@export var scatter_radius: float = 117.0
@export var clearing_radius: float = LumbriaMap.SITE_CLEARING_RADIUS
@export var gate_lane_half_width: float = 3.2
## Optional paved area to keep free in addition to the clearing and gate lane.
@export var plaza_surface: MeshInstance3D
@export var rock_mesh: Mesh

var walk_obstacles: Array[Rect2] = []
var _plaza_rect: Rect2
var _rival_centres: PackedVector2Array = []


func _ready() -> void:
	for index: int in range(1, LumbriaMap.TOWN_SITES.size()):
		var centre: Vector3 = LumbriaMap.TOWN_SITES[index]["position"]
		_rival_centres.append(Vector2(centre.x, centre.z))
	if plaza_surface != null:
		var bounds: AABB = global_transform.affine_inverse() * plaza_surface.global_transform * plaza_surface.get_aabb()
		_plaza_rect = Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
	# Harvestable trees instance this same resource. The forest extracts its mesh once.
	var broadleaf: Node3D = BROADLEAF.instantiate() as Node3D
	var tree_mesh: Mesh = (broadleaf.get_node("Tree") as MeshInstance3D).mesh
	broadleaf.free()
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = scatter_seed
	var cell_limit: int = ceili(scatter_radius / CELL_SIZE)
	for x: int in range(-cell_limit, cell_limit + 1, PATCH_CELLS):
		for z: int in range(-cell_limit, cell_limit + 1, PATCH_CELLS):
			_add_patch(random, tree_mesh, Vector2i(x, z), Vector2i(
				mini(x + PATCH_CELLS, cell_limit + 1), mini(z + PATCH_CELLS, cell_limit + 1)
			))


func _add_patch(
	random: RandomNumberGenerator, tree_mesh: Mesh, first_cell: Vector2i, end_cell: Vector2i
) -> void:
	var obstacles: StaticBody3D = StaticBody3D.new()
	var trees: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	var rock_colors: Array[Color] = []

	for x: int in range(first_cell.x, end_cell.x):
		for z: int in range(first_cell.y, end_cell.y):
			var spot: Vector2 = Vector2(x, z) * CELL_SIZE + Vector2(
				random.randf_range(-2.1, 2.1), random.randf_range(-2.1, 2.1)
			)
			var distance_squared: float = spot.length_squared()
			if distance_squared >= scatter_radius * scatter_radius:
				continue

			var density: float = OUTER_RING_DENSITY \
				if distance_squared > LumbriaMap.TOWN_RING_RADIUS ** 2 else 1.0
			var roll: float = random.randf()
			var angle: float = random.randf_range(0.0, TAU)
			var size_roll: float = random.randf()
			# A fixed draw count keeps the layout stable when a clearing changes.
			var tint: float = random.randf()
			spot += ISLAND_CENTRE
			var base: Vector3 = Vector3(spot.x, 0.0, spot.y)
			if roll < 0.58:
				var size: float = lerpf(0.85, 1.15, size_roll)
				var canopy: float = CANOPY_RADIUS * size
				if roll >= 0.45 * density or not _can_place(spot, canopy):
					continue
				var tree_basis: Basis = Basis(Vector3.UP, angle).scaled(Vector3.ONE * TREE_SCALE * size)
				trees.append(Transform3D(tree_basis, base))

				var tree_shape: CylinderShape3D = CylinderShape3D.new()
				tree_shape.radius = TRUNK_RADIUS * size
				tree_shape.height = TRUNK_HEIGHT * size
				_add_shape(obstacles, tree_shape, base + Vector3.UP * tree_shape.height * 0.5)
			elif roll < 0.58 + 0.18 * density:
				var size: float = lerpf(0.7, 1.45, size_roll)
				if not _can_place(spot, ROCK_RADIUS * size):
					continue
				var center: Vector3 = base + Vector3.UP * ROCK_CENTER_HEIGHT * size
				var rock_pose: Basis = Basis.from_euler(Vector3(0.24, angle, -0.3))
				rocks.append(Transform3D(rock_pose.scaled(Vector3.ONE * size), center))
				rock_colors.append(Color(0.40, 0.46, 0.51).lerp(Color(0.58, 0.55, 0.46), tint))

				var rock_shape: SphereShape3D = SphereShape3D.new()
				rock_shape.radius = ROCK_RADIUS * size * 0.94
				_add_shape(obstacles, rock_shape, center)

	if obstacles.get_shape_owners().is_empty():
		obstacles.free()
		return

	add_child(obstacles)
	_add_batch(obstacles, &"Trees", tree_mesh, trees)
	_add_batch(obstacles, &"Rocks", rock_mesh, rocks, rock_colors)


func _can_place(spot: Vector2, radius: float) -> bool:
	var clearance_squared: float = (clearing_radius + radius) ** 2
	var lane_clearance: float = gate_lane_half_width + radius
	# Preserve the player's clearing and the sightline from its gate through the plaza.
	if spot.length_squared() <= clearance_squared or (spot.y >= 0.0 and absf(spot.x) <= lane_clearance):
		return false
	if _plaza_rect.has_area() and _plaza_rect.grow(radius).has_point(spot):
		return false
	for centre: Vector2 in _rival_centres:
		if spot.distance_squared_to(centre) <= clearance_squared:
			return false
		var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(spot, centre, ISLAND_CENTRE)
		if spot.distance_squared_to(nearest) <= lane_clearance * lane_clearance:
			return false
	return true


func _add_shape(body: StaticBody3D, shape: Shape3D, center: Vector3) -> void:
	# Shape owners avoid a CollisionShape3D node for every prop.
	var owner_id: int = body.create_shape_owner(body)
	body.shape_owner_add_shape(owner_id, shape)
	body.shape_owner_set_transform(owner_id, Transform3D(Basis.IDENTITY, center))
	var radius: float = (shape as CylinderShape3D).radius if shape is CylinderShape3D else (shape as SphereShape3D).radius
	var point: Vector3 = to_global(center)
	var half_size: Vector2 = Vector2.ONE * radius
	walk_obstacles.append(Rect2(Vector2(point.x, point.z) - half_size, half_size * 2.0))


func _add_batch(
	patch: StaticBody3D,
	batch_name: StringName,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color] = []
) -> void:
	if transforms.is_empty():
		return
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = not colors.is_empty()
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for index: int in transforms.size():
		batch.set_instance_transform(index, transforms[index])
		if batch.use_colors:
			batch.set_instance_color(index, colors[index])
	var view: MultiMeshInstance3D = MultiMeshInstance3D.new()
	view.name = batch_name
	view.multimesh = batch
	if batch_name == &"Trees":
		view.lod_bias = 0.6
	patch.add_child(view)

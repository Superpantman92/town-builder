@tool
class_name ScatteredProps
extends Node3D
## Jittered woodland grouped into patches for render culling and static collision.

const CELL_SIZE: float = 7.0
const PATCH_CELLS: int = 5
const TRUNK_HEIGHT: float = 1.8
const TRUNK_RADIUS: float = 0.27
const ROCK_RADIUS: float = 0.9
const ROCK_CENTER_HEIGHT: float = 0.42

@export var scatter_seed: int = 23019
@export var scatter_radius: float = 117.0
@export var clearing_radius: float = 18.0
@export var gate_lane_half_width: float = 3.2
@export var trunk_mesh: Mesh
@export var crown_mesh: Mesh
@export var rock_mesh: Mesh


func _ready() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = scatter_seed
	var cell_limit: int = ceili(scatter_radius / CELL_SIZE)
	for x: int in range(-cell_limit, cell_limit + 1, PATCH_CELLS):
		for z: int in range(-cell_limit, cell_limit + 1, PATCH_CELLS):
			_add_patch(random, Vector2i(x, z), Vector2i(
				mini(x + PATCH_CELLS, cell_limit + 1), mini(z + PATCH_CELLS, cell_limit + 1)
			))


func _add_patch(random: RandomNumberGenerator, first_cell: Vector2i, end_cell: Vector2i) -> void:
	var obstacles: StaticBody3D = StaticBody3D.new()
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	var leaf_colors: Array[Color] = []
	var rock_colors: Array[Color] = []

	for x: int in range(first_cell.x, end_cell.x):
		for z: int in range(first_cell.y, end_cell.y):
			var spot: Vector2 = Vector2(x, z) * CELL_SIZE + Vector2(
				random.randf_range(-2.1, 2.1), random.randf_range(-2.1, 2.1)
			)
			if not _can_place(spot):
				continue

			var roll: float = random.randf()
			var angle: float = random.randf_range(0.0, TAU)
			var size: float = random.randf_range(0.7, 1.45)
			var base: Vector3 = Vector3(spot.x, 0.0, spot.y)
			var pose: Transform3D = Transform3D(Basis(Vector3.UP, angle).scaled(Vector3.ONE * size), base)
			if roll < 0.58:
				var trunk: Transform3D = pose.translated_local(Vector3.UP * (TRUNK_HEIGHT * 0.5))
				trunks.append(trunk)
				crowns.append(pose.translated_local(Vector3.UP * 2.35))
				crowns.append(pose * Transform3D(
					Basis(Vector3.UP, 0.32).scaled(Vector3.ONE * 0.74),
					Vector3(0.08, 3.5, -0.08)
				))
				var leaves: Color = Color(0.19, 0.42, 0.26).lerp(Color(0.43, 0.61, 0.24), random.randf())
				leaf_colors.append(leaves)
				leaf_colors.append(leaves.lightened(0.07))

				var tree_shape: CylinderShape3D = CylinderShape3D.new()
				tree_shape.radius = TRUNK_RADIUS * size
				tree_shape.height = TRUNK_HEIGHT * size
				_add_shape(obstacles, tree_shape, trunk.origin)
			elif roll < 0.76:
				var center: Vector3 = base + Vector3.UP * ROCK_CENTER_HEIGHT * size
				var rock_pose: Basis = Basis.from_euler(Vector3(0.24, angle, -0.3))
				rocks.append(Transform3D(rock_pose.scaled(Vector3.ONE * size), center))
				rock_colors.append(Color(0.40, 0.46, 0.51).lerp(Color(0.58, 0.55, 0.46), random.randf()))

				var rock_shape: SphereShape3D = SphereShape3D.new()
				rock_shape.radius = ROCK_RADIUS * size * 0.94
				_add_shape(obstacles, rock_shape, center)

	if obstacles.get_shape_owners().is_empty():
		obstacles.free()
		return

	add_child(obstacles)
	_add_batch(obstacles, &"Trunks", trunk_mesh, trunks)
	_add_batch(obstacles, &"Crowns", crown_mesh, crowns, leaf_colors)
	_add_batch(obstacles, &"Rocks", rock_mesh, rocks, rock_colors)


func _can_place(spot: Vector2) -> bool:
	var distance_squared: float = spot.length_squared()
	# Keep the town and nearby harvest routes clear, with a lane continuing past the gate.
	return (
		distance_squared < scatter_radius * scatter_radius
		and distance_squared > clearing_radius * clearing_radius
		and (spot.y < 0.0 or absf(spot.x) > gate_lane_half_width)
	)


func _add_shape(body: StaticBody3D, shape: Shape3D, center: Vector3) -> void:
	# Shape owners avoid a CollisionShape3D node for every prop.
	var owner_id: int = body.create_shape_owner(body)
	body.shape_owner_add_shape(owner_id, shape)
	body.shape_owner_set_transform(owner_id, Transform3D(Basis.IDENTITY, center))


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
	patch.add_child(view)

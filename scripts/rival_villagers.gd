class_name RivalVillagers
extends MultiMeshInstance3D
## Cosmetic walkers. All residents at a site share one mesh and material.

const MAX_VILLAGERS: int = 8
const RESIDENTS_PER_VILLAGER: int = 2
## The front yard is clear of the hall and inside the palisade at every site.
const YARD_POINTS: Array[Vector3] = [
	Vector3(-7.0, 0.0, 2.4), Vector3(1.8, 0.0, 6.1),
	Vector3(5.9, 0.0, 3.7), Vector3(-4.5, 0.0, 6.5),
	Vector3(0.1, 0.0, 9.0), Vector3(7.4, 0.0, 5.6),
	Vector3(-7.1, 0.0, 5.9), Vector3(0.5, 0.0, 2.6),
]

static var _villager_mesh: ArrayMesh

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _positions: PackedVector3Array
var _destinations: PackedInt32Array
var _speeds: PackedFloat32Array
var _stride: PackedFloat32Array


func _ready() -> void:
	set_process(false)


func setup(site_index: int) -> void:
	_rng.seed = site_index
	if _villager_mesh == null:
		_villager_mesh = _build_mesh()
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _villager_mesh
	batch.instance_count = MAX_VILLAGERS
	batch.visible_instance_count = 0
	var yard_bounds: AABB = AABB(YARD_POINTS[0], Vector3.ZERO)
	for point: Vector3 in YARD_POINTS:
		yard_bounds = yard_bounds.expand(point)
	# Account for the model's width at any yaw and the small vertical bob.
	var mesh_size: Vector3 = _villager_mesh.get_aabb().size
	yard_bounds.size.y = mesh_size.y
	batch.custom_aabb = yard_bounds.grow(Vector2(mesh_size.x, mesh_size.z).length() * 0.5)
	multimesh = batch
	_positions.resize(MAX_VILLAGERS)
	_destinations.resize(MAX_VILLAGERS)
	_speeds.resize(MAX_VILLAGERS)
	_stride.resize(MAX_VILLAGERS)


func show_population(population: int) -> void:
	@warning_ignore("integer_division")
	var count: int = clampi(population / RESIDENTS_PER_VILLAGER, 0, MAX_VILLAGERS)
	for index: int in range(multimesh.visible_instance_count, count):
		_positions[index] = YARD_POINTS[index]
		_destinations[index] = _next_destination(index)
		_speeds[index] = _rng.randf_range(0.8, 1.3)
		_stride[index] = 0.0
		var direction: Vector3 = _positions[index].direction_to(YARD_POINTS[_destinations[index]])
		_show_pose(index, direction)
	multimesh.visible_instance_count = count
	set_process(count > 0)


func _process(delta: float) -> void:
	for index: int in multimesh.visible_instance_count:
		var destination: Vector3 = YARD_POINTS[_destinations[index]]
		var direction: Vector3 = _positions[index].direction_to(destination)
		var next_position: Vector3 = _positions[index].move_toward(destination, _speeds[index] * delta)
		var distance: float = _positions[index].distance_to(next_position)
		_positions[index] = next_position
		_stride[index] = fmod(_stride[index] + distance * TAU / 0.9, TAU)
		_show_pose(index, direction)
		if next_position == destination:
			_destinations[index] = _next_destination(_destinations[index])


func _next_destination(previous: int) -> int:
	var index: int = _rng.randi_range(0, YARD_POINTS.size() - 2)
	return index if index < previous else index + 1


func _show_pose(index: int, direction: Vector3) -> void:
	var bob: float = 0.035 * absf(sin(_stride[index]))
	var facing: Basis = Basis.looking_at(direction, Vector3.UP, true)
	multimesh.set_instance_transform(index, Transform3D(facing, _positions[index] + Vector3.UP * bob))


static func _build_mesh() -> ArrayMesh:
	var cube: BoxMesh = BoxMesh.new()
	var geometry: Array = cube.get_mesh_arrays()
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var boots: Color = Color(0.24, 0.16, 0.1)
	var tunic: Color = Color(0.31, 0.51, 0.56)
	var skin: Color = Color(0.88, 0.62, 0.43)
	var straw: Color = Color(0.88, 0.68, 0.33)
	for side: float in [-1.0, 1.0]:
		_add_box(surface, geometry, Vector3(side * 0.13, 0.33, 0), Vector3(0.20, 0.66, 0.26), boots)
		_add_box(surface, geometry, Vector3(side * 0.32, 0.91, 0), Vector3(0.16, 0.42, 0.22), tunic)
		_add_box(surface, geometry, Vector3(side * 0.32, 0.67, 0), Vector3(0.14, 0.15, 0.18), skin)
	_add_box(surface, geometry, Vector3(0, 0.86, 0), Vector3(0.53, 0.60, 0.34), tunic)
	_add_box(surface, geometry, Vector3(0, 1.29, 0), Vector3(0.34, 0.32, 0.34), skin)
	_add_box(surface, geometry, Vector3(0, 1.46, 0), Vector3(0.70, 0.08, 0.63), straw)
	_add_box(surface, geometry, Vector3(0, 1.55, 0), Vector3(0.41, 0.15, 0.41), straw)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	surface.set_material(material)
	surface.index()
	return surface.commit()


static func _add_box(surface: SurfaceTool, geometry: Array, centre: Vector3, size: Vector3, color: Color) -> void:
	var positions: PackedVector3Array = geometry[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = geometry[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = geometry[Mesh.ARRAY_INDEX]
	surface.set_color(color)
	for index: int in indices:
		surface.set_normal(normals[index])
		surface.add_vertex(positions[index] * size + centre)

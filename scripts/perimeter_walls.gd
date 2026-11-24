@tool
class_name PerimeterWalls
extends StaticBody3D

const STAKE_RADIUS: float = 0.24
const GATE_POST_OFFSET: float = 1.65
const GATE_POST_SCALE: float = 1.3
const STAKE_SPACING: float = 0.45
const BASE_DEPTH: float = 0.08

@export_range(3.0, 30.0, 0.05) var inner_radius: float = 17.25
@export var shaft_mesh: CylinderMesh
@export var point_mesh: CylinderMesh

## Center of the gate opening in local coordinates, at ground level.
var gate_center: Vector3:
	get:
		var ring_radius: float = inner_radius + STAKE_RADIUS
		return Vector3(0.0, 0.0, sqrt(ring_radius * ring_radius - GATE_POST_OFFSET * GATE_POST_OFFSET))
## Local direction that leads out of the yard through the gate.
var gate_outward: Vector3:
	get:
		return Vector3.BACK


func _ready() -> void:
	var ring_radius: float = inner_radius + STAKE_RADIUS
	var gate_angle: float = asin(GATE_POST_OFFSET / ring_radius)
	var arc: float = TAU - 2.0 * gate_angle
	var intervals: int = ceili(arc * ring_radius / STAKE_SPACING)
	var shafts: MultiMesh = _add_batch(shaft_mesh, intervals + 1)
	var points: MultiMesh = _add_batch(point_mesh, intervals + 1)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 23

	for index: int in range(intervals + 1):
		var angle: float = gate_angle + arc * index / intervals
		var at_gate: bool = index == 0 or index == intervals
		var width: float = GATE_POST_SCALE if at_gate else 1.0
		var height: float = 2.65 if at_gate else random.randf_range(1.92, 2.25)
		var base: Vector3 = Vector3(sin(angle) * ring_radius, -BASE_DEPTH, cos(angle) * ring_radius)
		var tilt: Vector3 = Vector3(random.randf_range(-0.04, 0.04), 0.0, random.randf_range(-0.04, 0.04))
		var pose: Transform3D = Transform3D(Basis.from_euler(tilt), base)
		var tint: float = random.randf_range(0.78, 1.0)

		shafts.set_instance_transform(index, pose * Transform3D(
			Basis.from_scale(Vector3(width, height / shaft_mesh.height, width)),
			Vector3.UP * (height * 0.5)
		))
		shafts.set_instance_color(index, Color(tint, tint, tint))
		points.set_instance_transform(index, pose * Transform3D(
			Basis.from_scale(Vector3(width, width, width)),
			Vector3.UP * (height + point_mesh.height * width * 0.5)
		))
		points.set_instance_color(index, Color(tint, tint, tint))

		var shape: CylinderShape3D = CylinderShape3D.new()
		shape.radius = STAKE_RADIUS * width
		shape.height = height
		var stake: CollisionShape3D = CollisionShape3D.new()
		stake.shape = shape
		stake.transform = pose.translated_local(Vector3.UP * (height * 0.5))
		add_child(stake)


func _add_batch(mesh: Mesh, count: int) -> MultiMesh:
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	var view: MultiMeshInstance3D = MultiMeshInstance3D.new()
	view.multimesh = batch
	add_child(view)
	return batch


## Checks the horizontal footprint across the gate line, independent of height.
func is_inside_perimeter(world_position: Vector3) -> bool:
	var local_position: Vector3 = to_local(world_position)
	var horizontal: Vector2 = Vector2(local_position.x, local_position.z)
	return horizontal.length_squared() < inner_radius * inner_radius and local_position.z < gate_center.z


## A world point along the outward direction (negative distance is inside).
func gate_point(distance: float) -> Vector3:
	return to_global(gate_center + gate_outward * distance)

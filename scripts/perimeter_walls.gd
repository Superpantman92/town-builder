class_name PerimeterWalls
extends StaticBody3D

## The inner faces of the walls in local X/Z coordinates, across the gate opening.
@export var yard_footprint: Rect2
## Center of the gate opening in local coordinates, at ground level.
@export var gate_center: Vector3 = Vector3(0.0, 0.0, 2.625)
## Local direction that leads out of the yard through the gate.
@export var gate_outward: Vector3 = Vector3(0.0, 0.0, 1.0)


## Checks the horizontal footprint, independent of the position's height above the yard.
func is_inside_perimeter(world_position: Vector3) -> bool:
	var local_position: Vector3 = to_local(world_position)
	return yard_footprint.has_point(Vector2(local_position.x, local_position.z))


## A world point in front of the gate, `distance` along the outward direction (negative is inside).
func gate_point(distance: float) -> Vector3:
	return to_global(gate_center + gate_outward.normalized() * distance)

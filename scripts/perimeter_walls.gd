class_name PerimeterWalls
extends StaticBody3D

## The inner faces of the walls in local X/Z coordinates, across the gate opening.
@export var yard_footprint: Rect2


## Checks the horizontal footprint, independent of the position's height above the yard.
func is_inside_perimeter(world_position: Vector3) -> bool:
	var local_position: Vector3 = to_local(world_position)
	return yard_footprint.has_point(Vector2(local_position.x, local_position.z))

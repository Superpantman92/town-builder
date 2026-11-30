class_name WorldDetail
extends RefCounted
## Visibility for transient detail whose CPU work the renderer cannot cull.

const AMBIENT_DISTANCE := 125.0
const AMBIENT_INTERVAL := 1.0 / 12.0
const BATTLE_FX_DISTANCE := 120.0
const BATTLE_VIEW_RADIUS := 45.0


static func near_camera(camera: Camera3D, at: Vector3, distance: float, radius: float) -> bool:
	if camera == null:
		return true
	if camera.global_position.distance_squared_to(at) > distance * distance:
		return false
	for plane: Plane in camera.get_frustum():
		if plane.distance_to(at) > radius:
			return false
	return true

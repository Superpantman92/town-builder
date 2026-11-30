class_name WorldDetail
extends RefCounted
## Visibility for transient detail whose CPU work the renderer cannot cull.

## Map markings live on a separate render layer for unobstructed photos and fly-throughs.
const HUD_LAYER := 1 << 19

const AMBIENT_DISTANCE := 125.0
const AMBIENT_INTERVAL := 1.0 / 12.0
const DISTANT_AMBIENT_INTERVAL := 1.0 / 4.0
const AMBIENT_NEAR_DISTANCE := 70.0
const SMALL_PROP_RANGE := 125.0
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


## A batch at its own world-space centre, so range and frustum culling work
## per group rather than using the bounds of the entire map.
static func batch(mesh: Mesh, transforms: Array, center: Vector3 = Vector3.ZERO) -> MultiMeshInstance3D:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = transforms.size()
	for i: int in transforms.size():
		var xf: Transform3D = transforms[i]
		xf.origin -= center
		instances.set_instance_transform(i, xf)
	var node := MultiMeshInstance3D.new()
	node.multimesh = instances
	node.position = center
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

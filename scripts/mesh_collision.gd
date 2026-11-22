extends CollisionShape3D
## Builds a static collider from a sibling mesh in the same local space.

@export var source_mesh: MeshInstance3D
@export var convex: bool = false


func _ready() -> void:
	var mesh: Mesh = source_mesh.mesh
	if convex:
		shape = mesh.create_convex_shape()
	else:
		shape = mesh.create_trimesh_shape()

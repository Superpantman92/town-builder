class_name MeshKit
extends RefCounted
## Tiny helpers that add low-poly primitive meshes to a parent node.
## Materials are cached by colour so the web build shares them.

static var _materials: Dictionary = {}


static func material(color: Color) -> StandardMaterial3D:
	var key: String = color.to_html()
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		_materials[key] = m
	return _materials[key]


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material(color)
	mi.position = pos
	mi.rotation.y = rot_y
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_y: float = 0.0) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add(parent, m, pos, color, rot_y)


static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, sides: int = 8, top_radius: float = -1.0) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top_radius < 0.0 else top_radius
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	return _add(parent, m, pos, color)


static func cone(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, sides: int = 7) -> MeshInstance3D:
	return cylinder(parent, radius, height, pos, color, sides, 0.0)


## Gable roof: a prism whose ridge runs along local X.
static func roof(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_y: float = 0.0) -> MeshInstance3D:
	var m := PrismMesh.new()
	m.size = Vector3(size.z, size.y, size.x)
	var mi := _add(parent, m, pos, color, rot_y)
	mi.rotation.y = rot_y + PI / 2.0
	return mi


static func sphere(parent: Node3D, radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 1.6
	m.radial_segments = 7
	m.rings = 3
	return _add(parent, m, pos, color)


## Pole with a small flag in the owner's colour.
static func banner(parent: Node3D, pos: Vector3, color: Color, height: float = 4.0) -> void:
	cylinder(parent, 0.08, height, pos + Vector3(0, height / 2.0, 0), Color(0.35, 0.25, 0.15), 5)
	box(parent, Vector3(1.4, 0.9, 0.06), pos + Vector3(0.7, height - 0.55, 0), color)

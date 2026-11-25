class_name BuildPalette
extends RefCounted
## Shared low-poly meshes and materials for construction sites, the placement
## ghost, and the build board, so every site reuses the same few resources.

static var _materials: Dictionary[String, StandardMaterial3D] = {}
static var _cube: BoxMesh
static var _post: CylinderMesh

const TIMBER: Color = Color(0.5, 0.3, 0.15)
const FRESH_WOOD: Color = Color(0.82, 0.6, 0.34)
const STONE: Color = Color(0.58, 0.55, 0.5)
const ROPE: Color = Color(0.86, 0.78, 0.55)
const BLUEPRINT: Color = Color(0.2, 0.42, 0.7)
const PAPER: Color = Color(0.93, 0.88, 0.74)
const CANCEL: Color = Color(0.7, 0.16, 0.1)
const GHOST_OK: Color = Color(0.35, 0.95, 0.45, 0.42)
const GHOST_BAD: Color = Color(1.0, 0.25, 0.18, 0.5)


static func material(color: Color) -> StandardMaterial3D:
	var key: String = color.to_html()
	if _materials.has(key):
		return _materials[key]
	var made: StandardMaterial3D = StandardMaterial3D.new()
	made.albedo_color = color
	made.roughness = 0.86
	if color.a < 1.0:
		# Unshaded alpha blending is cheap and Compatibility-renderer safe.
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[key] = made
	return made


static func cube() -> BoxMesh:
	if _cube == null:
		_cube = BoxMesh.new()
	return _cube


static func post() -> CylinderMesh:
	if _post == null:
		_post = CylinderMesh.new()
		_post.top_radius = 0.5
		_post.bottom_radius = 0.5
		_post.height = 1.0
		_post.radial_segments = 6
		_post.rings = 0
	return _post


## A unit cube scaled to `size` with its centre at `centre`.
static func block(parent: Node3D, centre: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = cube()
	view.material_override = material(color)
	view.position = centre
	view.scale = size
	parent.add_child(view)
	return view


static func label(parent: Node3D, text: String, centre: Vector3, font_size: int = 48) -> Label3D:
	var view: Label3D = Label3D.new()
	view.text = text
	view.position = centre
	view.font_size = font_size
	view.pixel_size = 0.005
	view.outline_size = 10
	view.modulate = Color(1.0, 0.95, 0.8)
	parent.add_child(view)
	return view

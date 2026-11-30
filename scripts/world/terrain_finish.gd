class_name TerrainFinish
extends RefCounted
## Shared textures and one optional batch each for road shoulders and shallows.

const GROUND_SHADER := preload("res://scripts/world/ground_surface.gdshader")
const WATER_SHADER := preload("res://scripts/world/water_surface.gdshader")

static var _terrain_texture: NoiseTexture2D
static var _water_normals: NoiseTexture2D


static func ground() -> ShaderMaterial:
	if _terrain_texture == null:
		_terrain_texture = _noise_texture(0.035)
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.5, 0.62, 0.76, 1.0])
		ramp.colors = PackedColorArray([Color("#527445"), Color("#65844f"), Color("#789257"),
			Color("#88955f"), Color("#93835f"), Color("#8e8d7e")])
		_terrain_texture.color_ramp = ramp
	var material := ShaderMaterial.new()
	material.shader = GROUND_SHADER
	material.set_shader_parameter("terrain_colors", _terrain_texture)
	return material


static func water() -> ShaderMaterial:
	if _water_normals == null:
		_water_normals = _noise_texture(0.065)
		_water_normals.as_normal_map = true
		_water_normals.bump_strength = 3.0
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	material.set_shader_parameter("ripple_normals", _water_normals)
	return material


static func _noise_texture(frequency: float) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 205
	noise.frequency = frequency
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.58
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	return texture


static func shoulders(roads: RoadGraph, classic: bool, parent: Node3D) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var worn := Color("#a48b5c")
	for edge: Array in roads.edges:
		var a: Vector3 = roads.position_of(edge[0]) + Vector3.UP * 0.008
		var b: Vector3 = roads.position_of(edge[1]) + Vector3.UP * 0.008
		var side: Vector3 = (b - a).normalized().cross(Vector3.UP)
		var route: String = Terrain.route_type(edge[0], edge[1], roads)
		var half: float = float(RoadStyle.WIDTHS[route]) * 0.5 if classic else 1.6
		for sign_dir: float in [-1.0, 1.0]:
			var offset: Vector3 = side * sign_dir
			for segment: int in range(4):
				var t0: float = segment * 0.25
				var t1: float = t0 + 0.25
				var p: Vector3 = a.lerp(b, t0)
				var q: Vector3 = a.lerp(b, t1)
				var inside_p: Vector3 = p + offset * (half - 0.28)
				var inside_q: Vector3 = q + offset * (half - 0.28)
				var outside_p: Vector3 = p + offset * (half + 0.85 + 0.32 * sin(segment * 2.3 + a.x))
				var outside_q: Vector3 = q + offset * (half + 0.85 + 0.32 * sin((segment + 1) * 2.3 + a.x))
				_turf_vertex(surface, inside_p, Color(worn, 0.8))
				_turf_vertex(surface, outside_p, Color(worn, 0.0))
				_turf_vertex(surface, inside_q, Color(worn, 0.8))
				_turf_vertex(surface, inside_q, Color(worn, 0.8))
				_turf_vertex(surface, outside_p, Color(worn, 0.0))
				_turf_vertex(surface, outside_q, Color(worn, 0.0))
	var paint := StandardMaterial3D.new()
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 1.0
	return _batch(parent, "WornRoadVerge", surface, paint)


static func _turf_vertex(surface: SurfaceTool, vertex: Vector3, color: Color) -> void:
	surface.set_normal(Vector3.UP)
	surface.set_color(color)
	surface.add_vertex(vertex)


static func shallows(parent: Node3D, sites: Array[Dictionary], fords: Array[Array], material: ShaderMaterial) -> MeshInstance3D:
	if sites.is_empty() and fords.is_empty():
		return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for site: Dictionary in sites:
		var height: float = 0.167 if site.has("radius") else 0.052
		var center: Vector3 = MapGen.point(site["pos"]) + Vector3.UP * height
		for i: int in 13:
			_water_vertex(surface, center, Vector2(0.5, 0.5), true)
			for point: int in [i + 1, i]:
				var direction: Vector2 = Vector2.from_angle(TAU * float(point) / 13.0)
				_water_vertex(surface, center + Vector3(direction.x, 0, direction.y) * 8.0,
					Vector2(0.5, 0.5) + direction * 0.5, true)
	for crossing: Array in fords:
		var start: Vector3 = crossing[0]
		var end: Vector3 = crossing[1]
		var side: Vector3 = (end - start).normalized().cross(Vector3.UP) * 1.95
		# Keep a gravel lip at each bank and wash over the middle of the ford.
		var a: Vector3 = start.lerp(end, 0.12) + Vector3.UP * 0.085
		var b: Vector3 = start.lerp(end, 0.88) + Vector3.UP * 0.085
		_water_vertex(surface, a + side, Vector2(0.0, 0.0))
		_water_vertex(surface, a - side, Vector2(1.0, 0.0))
		_water_vertex(surface, b + side, Vector2(0.0, 1.0))
		_water_vertex(surface, b + side, Vector2(0.0, 1.0))
		_water_vertex(surface, a - side, Vector2(1.0, 0.0))
		_water_vertex(surface, b - side, Vector2(1.0, 1.0))
	return _batch(parent, "ShallowWater", surface, material)


static func _water_vertex(surface: SurfaceTool, vertex: Vector3, uv: Vector2, lake: bool = false) -> void:
	surface.set_normal(Vector3.UP)
	surface.set_color(Color.WHITE)
	surface.set_uv(uv)
	surface.set_uv2(Vector2(1.0 if lake else 2.0, 1.0))
	surface.add_vertex(vertex)


static func _batch(parent: Node3D, name: String, surface: SurfaceTool, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = surface.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

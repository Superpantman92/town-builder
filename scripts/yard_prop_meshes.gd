extends RefCounted
## Small, vertex-coloured shapes. Each prop uses one mesh surface.

const LEAF: Color = Color(0.40, 0.57, 0.23)
const LEAF_TIP: Color = Color(0.67, 0.75, 0.34)


static func grass() -> ArrayMesh:
	var surface: SurfaceTool = _surface()
	for index: int in 5:
		var angle: float = TAU * index / 5.0
		var outward: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var root: Vector3 = outward * 0.046
		var height: float = 0.25 + 0.033 * ((index * 3) % 5)
		var tip: Vector3 = outward * (0.14 + 0.023 * index) + Vector3.UP * height
		_blade(surface, root, tip, outward.cross(Vector3.UP) * 0.049)
	return _finish(surface)


static func flowers() -> ArrayMesh:
	var surface: SurfaceTool = _surface()
	for index: int in 3:
		var angle: float = TAU * index / 3.0
		var outward: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var root: Vector3 = outward * 0.065
		var bloom: Vector3 = outward * 0.13 + Vector3.UP * (0.19 + index * 0.047)
		_blade(surface, root, bloom, outward.cross(Vector3.UP) * 0.012)
		_blade(surface, root, root + outward * 0.085 + Vector3.UP * 0.08,
			outward.cross(Vector3.UP) * 0.027)
		var petals: Color = Color(0.98, 0.89, 0.64) if index != 1 else Color(0.91, 0.77, 0.86)
		for petal: int in 5:
			var yaw: float = petal * TAU / 5.0
			var front: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw))
			var across: Vector3 = front.cross(Vector3.UP) * 0.024
			var inner: Vector3 = bloom + front * 0.019
			var tip: Vector3 = bloom + front * 0.061 + Vector3.UP * 0.017
			_triangle(surface, bloom + Vector3.UP * 0.012, inner - across, inner + across,
				Color(0.97, 0.64, 0.17))
			_triangle(surface, inner + across, inner - across, tip, petals)
	return _finish(surface)


static func pebble() -> ArrayMesh:
	var shape: SphereMesh = SphereMesh.new()
	shape.radius = 0.13
	shape.height = 0.17
	shape.radial_segments = 5
	shape.rings = 2
	var geometry: Array = shape.get_mesh_arrays()
	var vertices: PackedVector3Array = geometry[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = geometry[Mesh.ARRAY_INDEX]
	var surface: SurfaceTool = _surface()
	for index: int in range(0, indices.size(), 3):
		var a: Vector3 = vertices[indices[index]]
		var b: Vector3 = vertices[indices[index + 1]]
		var c: Vector3 = vertices[indices[index + 2]]
		if (b - a).cross(c - a).length_squared() > 0.00000001:
			var base: Vector3 = Vector3.UP * 0.034
			_triangle(surface, a + base, b + base, c + base, Color(0.67, 0.62, 0.52))
	return _finish(surface)


static func barrel() -> ArrayMesh:
	var surface: SurfaceTool = _surface()
	var rings: PackedVector2Array = PackedVector2Array([
		Vector2(0.24, 0.0), Vector2(0.276, 0.10), Vector2(0.291, 0.17),
		Vector2(0.31, 0.36), Vector2(0.293, 0.55), Vector2(0.279, 0.62), Vector2(0.243, 0.72),
		Vector2(0.197, 0.72), Vector2(0.197, 0.685),
	])
	for side: int in 10:
		var angle: float = TAU * side / 10.0
		var next_angle: float = TAU * (side + 1) / 10.0
		var stave: Color = Color(0.56, 0.36, 0.19).lerp(Color(0.67, 0.48, 0.29), float((side * 7) % 10) / 9.0)
		var iron: Color = Color(0.25, 0.27, 0.25)
		for row: int in range(1, rings.size()):
			var a: Vector3 = _ring_point(rings[row - 1], angle)
			var b: Vector3 = _ring_point(rings[row - 1], next_angle)
			var c: Vector3 = _ring_point(rings[row], next_angle)
			var d: Vector3 = _ring_point(rings[row], angle)
			var shade: Color = iron if row == 2 or row == 5 else stave
			_triangle(surface, a, c, d, shade)
			_triangle(surface, a, b, c, shade)
		_triangle(surface, _ring_point(rings[-1], angle), _ring_point(rings[-1], next_angle),
			Vector3.UP * rings[-1].y, Color(0.47, 0.31, 0.17))
	return _finish(surface)


static func _ring_point(ring: Vector2, angle: float) -> Vector3:
	return Vector3(ring.x * cos(angle), ring.y, ring.x * sin(angle))


static func _blade(surface: SurfaceTool, root: Vector3, tip: Vector3, across: Vector3) -> void:
	var fold: Vector3 = root.lerp(tip, 0.55) + across.cross(Vector3.UP) * 0.3
	for side: float in [-1.0, 1.0]:
		for point: Vector3 in [root, root + across * side, fold, root + across * side, tip, fold]:
			surface.set_color(LEAF_TIP if point == tip else LEAF.lightened(0.08) if point == fold else LEAF)
			surface.add_vertex(point)


static func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


static func _surface() -> SurfaceTool:
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	return surface


static func _finish(surface: SurfaceTool) -> ArrayMesh:
	surface.generate_normals()
	surface.index()
	return surface.commit()

class_name MapScenery
extends RefCounted
## Low-poly terrain and landmarks. All positions come from the layout.

const WATER := Color("#427f96")
const BANK := Color("#8a9673")
const HILL := Color("#697954")


static func build(parent: Node3D, data: Dictionary) -> MeshInstance3D:
	var water: MeshInstance3D
	var river: Dictionary = data.get("river", {})
	if river.has("points"):
		water = _ribbon(parent, river_points(river), float(river["width"]))
	elif not river.is_empty():
		var from: Vector3 = MapGen.point(river["from"])
		var to: Vector3 = MapGen.point(river["to"])
		var direction: Vector3 = (to - from).normalized()
		# The river continues beyond the roads and landmarks.
		var extent: float = float(data["extent"]) * 4.0
		water = _ribbon(parent, [-direction * extent, direction * extent], float(river["width"]))
	for tile: Dictionary in data.get("terrain_tiles", []):
		var p: Vector3 = MapGen.point(tile["pos"])
		var radius: float = float(tile["radius"])
		if tile["type"] == "hill":
			MeshKit.cylinder(parent, radius, radius * 0.5, p + Vector3.UP * radius * 0.25,
				HILL, 7, radius * 0.4)
		else:
			for i: int in 5:
				var angle: float = TAU * i / 5.0
				var ground: Vector3 = p + Vector3(cos(angle), 0, sin(angle)) * radius * 0.55
				MeshKit.cylinder(parent, 0.23, 2.2, ground + Vector3.UP * 1.1, Palette.WOOD_DARK, 5)
				MeshKit.cone(parent, 1.9, 4.5, ground + Vector3.UP * (3.3 + (i % 2) * 0.35), Palette.PINE, 6)
	if not data.has("classic_revision"):
		for entry: Dictionary in data.get("landmarks", []):
			landmark(parent, entry)
	return water


static func river_points(river: Dictionary) -> Array[Vector3]:
	var points: Array[Vector3] = []
	if river.has("points"):
		for point: Array in river["points"]:
			points.append(MapGen.point(point))
	elif not river.is_empty():
		points = [MapGen.point(river["from"]), MapGen.point(river["to"])]
	return points


static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


static func segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	return flat(p).distance_to(Geometry2D.get_closest_point_to_segment(flat(p), flat(a), flat(b)))


static func river_distance(points: Array[Vector3], p: Vector3) -> float:
	var distance: float = INF
	for i: int in range(1, points.size()):
		distance = minf(distance, segment_distance(p, points[i - 1], points[i]))
	return distance


static func _ribbon(parent: Node3D, points: Array[Vector3], width: float) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: float = width * 0.5
	var widths: Array[float] = [half + 2.0, half + 0.9, half, -half, -half - 0.9, -half - 2.0]
	var bank_edge := Color("#65794d")
	var colors: Array[Color] = [bank_edge, BANK, WATER, BANK, bank_edge]
	var previous: Array[Vector3] = []
	for i: int in points.size():
		var p: Vector3 = points[i] + Vector3.UP * 0.06
		var before: Vector3 = (points[i] - points[maxi(i - 1, 0)]).normalized()
		var after: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[i]).normalized()
		var lateral: Vector3 = (before + after).normalized().cross(Vector3.UP)
		var ends: Array[Vector3] = []
		for offset: float in widths:
			ends.append(p + offset * lateral)
		if not previous.is_empty():
			for j: int in colors.size():
				var wet: bool = j == 2
				_river_vertex(surface, previous[j], colors[j], wet, 0.0)
				_river_vertex(surface, previous[j + 1], colors[j], wet, 1.0)
				_river_vertex(surface, ends[j], colors[j], wet, 0.0)
				_river_vertex(surface, ends[j], colors[j], wet, 0.0)
				_river_vertex(surface, previous[j + 1], colors[j], wet, 1.0)
				_river_vertex(surface, ends[j + 1], colors[j], wet, 1.0)
		previous = ends
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	var river := MeshInstance3D.new()
	river.name = "River"
	surface.set_material(mat)
	river.mesh = surface.commit()
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(river)
	return river


static func _river_vertex(surface: SurfaceTool, point: Vector3, color: Color, wet: bool, edge: float) -> void:
	surface.set_normal(Vector3.UP)
	surface.set_color(color)
	surface.set_uv(Vector2(edge, 0.0))
	surface.set_uv2(Vector2(0.0, 1.0 if wet else 0.0))
	surface.add_vertex(point)


## The wet section of a Classic road, from bank to bank.
static func river_crossing(from: Vector3, to: Vector3, river: Dictionary) -> Array[Vector3]:
	var points: Array[Vector3] = river_points(river)
	var heading: Vector3 = (to - from).normalized()
	for i: int in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		var hit: Variant = Geometry2D.segment_intersects_segment(flat(from), flat(to), flat(a), flat(b))
		if hit == null:
			continue
		var center := Vector3(hit.x, 0, hit.y)
		var angle: float = absf(flat(heading).cross(flat((b - a).normalized())))
		var reach: float = (float(river["width"]) * 0.5 + 1.0) / maxf(angle, 0.1)
		return [center - heading * minf(reach, center.distance_to(from)),
			center + heading * minf(reach, center.distance_to(to))]
	return []


static func bridge(parent: Node3D, from: Vector3, to: Vector3) -> void:
	_strip(parent, from, to, 5.0, 0.07, Palette.TIMBER)
	var axis: Vector3 = (to - from).normalized().cross(Vector3.UP)
	for side: int in [-1, 1]:
		var offset: Vector3 = axis * 2.35 * side
		_strip(parent, from + offset, to + offset, 0.2, 0.7, Palette.WOOD_DARK)
		for fraction: float in [0.1, 0.5, 0.9]:
			MeshKit.box(parent, Vector3(0.26, 0.8, 0.26),
				from.lerp(to, fraction) + offset + Vector3.UP * 0.4, Palette.WOOD_DARK)


static func ford(parent: Node3D, from: Vector3, to: Vector3) -> void:
	_strip(parent, from, to, 4.0, 0.065, Color("#819b89"))
	var heading: Vector3 = (to - from).normalized()
	var sideways: Vector3 = heading.cross(Vector3.UP)
	var count: int = maxi(2, floori(from.distance_to(to) / 1.3))
	for i: int in count:
		var p: Vector3 = from.lerp(to, (i + 0.5) / count) + sideways * (0.4 if i % 2 == 0 else -0.4)
		MeshKit.cylinder(parent, 0.69, 0.20, p + Vector3.UP * 0.12, Palette.STONE, 6, 0.59)


static func _strip(parent: Node3D, from: Vector3, to: Vector3, width: float,
		height: float, color: Color) -> void:
	var d: Vector3 = to - from
	MeshKit.box(parent, Vector3(width, 0.035, d.length()),
		(from + to) * 0.5 + Vector3.UP * height, color, atan2(d.x, d.z))


static func landmark(parent: Node3D, entry: Dictionary) -> void:
	var model := Node3D.new()
	model.name = "Landmark_" + String(entry["id"])
	model.position = MapGen.point(entry["pos"])
	model.rotation.y = float(entry["yaw"])
	parent.add_child(model)
	match String(entry["id"]):
		"stones":
			for i: int in 6:
				var angle: float = i * TAU / 6.0
				var height: float = 2.7 + (i % 3) * 0.55
				var stone: MeshInstance3D = MeshKit.box(model, Vector3(1.2, height, 0.85),
					Vector3(cos(angle) * 4.4, height * 0.5, sin(angle) * 4.4), Palette.STONE, angle)
				stone.rotation.z = (i - 2.5) * 0.05
		"tower":
			MeshKit.cylinder(model, 3.2, 3.2, Vector3.UP * 1.6, Palette.STONE, 7)
			for i: int in 7:
				if i == 1 or i == 2:
					continue
				var angle: float = i * TAU / 7.0
				var height: float = 3.4 + (i % 3) * 1.1
				MeshKit.box(model, Vector3(1.1, height, 2.5),
					Vector3(cos(angle) * 2.6, 3.1 + height * 0.5, -sin(angle) * 2.6), Palette.STONE, angle)
		"mill":
			MeshKit.cylinder(model, 7.5, 2.4, Vector3.UP * 1.2, HILL, 9, 5.1)
			MeshKit.cylinder(model, 2.2, 4.8, Vector3.UP * 4.8, Palette.STONE, 8, 1.75)
			MeshKit.cone(model, 2.4, 2.4, Vector3.UP * 8.4, Palette.ROOF_TILE, 8)
			for i: int in 4:
				var angle: float = PI * 0.25 + i * TAU / 4.0
				var offset := Vector3(-sin(angle), cos(angle), 0.0)
				var blade: MeshInstance3D = MeshKit.box(model, Vector3(0.75, 3.3, 0.16),
					Vector3(0, 7.0, 2.25) + offset * 1.8, Color("#d5c39c"))
				blade.rotation.z = angle
		"shrine":
			var water_height: float = 0.025
			if entry.has("radius"):
				MeshKit.cylinder(model, 8.9, 0.09, Vector3.UP * 0.045, BANK, 13)
				water_height = 0.14
			MeshKit.cylinder(model, 8.0, 0.05, Vector3.UP * water_height, WATER, 13)
			MeshKit.cylinder(model, 3.3, 0.32, Vector3.UP * 0.16, BANK, 9)
			MeshKit.box(model, Vector3(4.1, 0.35, 2.4), Vector3(0, 0.18, 5.4), Palette.STONE)
			MeshKit.box(model, Vector3(3.5, 1.6, 2.7), Vector3(0, 1.1, 0), Palette.STONE)
			MeshKit.roof(model, Vector3(4.6, 1.4, 3.8), Vector3(0, 2.5, 0), Palette.ROOF_TILE)

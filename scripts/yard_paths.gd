class_name YardPaths
extends MeshInstance3D
## Builds the forecourt and every dirt ribbon into one surface.

const GROUND_LIFT: float = 0.024
const GATE_HALF_WIDTH: float = 1.34
const BRANCH_HALF_WIDTH: float = 0.88
const SAMPLE_SPACING: float = 0.42
const DIRT: Color = Color(0.62, 0.50, 0.34)
const PATCH_EDGES: int = 28


class Trail:
	var points: PackedVector2Array
	var half_width: float
	var bounds: Rect2

	func _init(samples: PackedVector2Array, width: float) -> void:
		points = samples
		half_width = width
		bounds = Rect2(samples[0], Vector2.ZERO)
		for point: Vector2 in samples:
			bounds = bounds.expand(point)

	func covers(point: Vector2, padding: float) -> bool:
		var clearance: float = maxf(0.5, half_width) + padding
		return bounds.grow(clearance).has_point(point) and YardPaths.near_line(points, point, clearance)


var trails: Array[Trail] = []
var _noise: FastNoiseLite = FastNoiseLite.new()


func _ready() -> void:
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	var dirt: StandardMaterial3D = StandardMaterial3D.new()
	dirt.vertex_color_use_as_albedo = true
	dirt.vertex_color_is_srgb = true
	dirt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dirt.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dirt.roughness = 1.0
	material_override = dirt
	_noise.frequency = 0.76


func rebuild(gate: Vector2, console: Vector2, forecourt: Rect2, branches: Array[PackedVector2Array],
		obstacles: Array[Rect2], seed_value: int) -> void:
	trails.clear()
	_noise.seed = seed_value
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	trails.append(Trail.new(curve(PackedVector2Array([gate, console]), random, 0.92), GATE_HALF_WIDTH))
	for branch: PackedVector2Array in branches:
		random.seed = seed_value + hash(branch[-1])
		var jitter: float = 0.42 if branch.size() <= 3 else 0.14
		trails.append(Trail.new(curve(branch, random, jitter), BRANCH_HALF_WIDTH))
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_forecourt(surface, forecourt)
	var first_vertex: int = 1 + PATCH_EDGES * 2
	for trail: Trail in trails:
		_add_ribbon(surface, trail, obstacles, first_vertex)
		first_vertex += trail.points.size() * 4
	mesh = surface.commit()


func covers(point: Vector2, padding: float) -> bool:
	for trail: Trail in trails:
		if trail.covers(point, padding):
			return true
	return false


static func near_line(points: PackedVector2Array, point: Vector2, clearance: float) -> bool:
	for index: int in range(1, points.size()):
		var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(point, points[index - 1], points[index])
		if point.distance_squared_to(nearest) < clearance * clearance:
			return true
	return false


## Catmull-Rom through two seeded controls per leg, including the detour corners.
static func curve(waypoints: PackedVector2Array, random: RandomNumberGenerator, jitter: float) -> PackedVector2Array:
	var controls: PackedVector2Array = PackedVector2Array([waypoints[0]])
	for index: int in range(1, waypoints.size()):
		var start: Vector2 = waypoints[index - 1]
		var finish: Vector2 = waypoints[index]
		var distance: float = start.distance_to(finish)
		var across: Vector2 = start.direction_to(finish).orthogonal() * minf(jitter, distance * 0.15)
		var side: float = -1.0 if random.randf() < 0.5 else 1.0
		controls.append(start.lerp(finish, 1.0 / 3.0) + across * side * random.randf_range(0.55, 1.0))
		controls.append(start.lerp(finish, 2.0 / 3.0) - across * side * random.randf_range(0.35, 0.85))
		controls.append(finish)
	var result: PackedVector2Array = PackedVector2Array([controls[0]])
	for index: int in range(1, controls.size()):
		var from: Vector2 = controls[index - 1]
		var to: Vector2 = controls[index]
		var before: Vector2 = controls[maxi(0, index - 2)]
		var after: Vector2 = controls[mini(controls.size() - 1, index + 1)]
		var steps: int = maxi(2, ceili(from.distance_to(to) / SAMPLE_SPACING))
		for step: int in range(1, steps):
			result.append(from.cubic_interpolate(to, before, after, float(step) / steps))
		result.append(to)
	return result


func _add_ribbon(surface: SurfaceTool, trail: Trail, obstacles: Array[Rect2], first_vertex: int) -> void:
	var last: int = trail.points.size() - 1
	for index: int in trail.points.size():
		var point: Vector2 = trail.points[index]
		var direction: Vector2 = trail.points[maxi(index - 1, 0)].direction_to(trail.points[mini(index + 1, last)])
		var width: float = trail.half_width * (0.93 + _noise.get_noise_2dv(point) * 0.12)
		# A narrow approach can squeeze between plots while the verge fades out.
		for rect: Rect2 in obstacles:
			width = minf(width, point.distance_to(point.clamp(rect.position, rect.end)))
		var end_distance: float = point.distance_to(trail.points[-1])
		var taper: float = minf(1.0, end_distance + 0.25)
		var opacity: float = minf(0.92, end_distance + 0.62)
		var edge: Vector2 = direction.orthogonal() * width * taper
		for across: float in [-1.0, -0.61, 0.61, 1.0]:
			_vertex(surface, point + edge * across, 0.0 if absf(across) == 1.0 else opacity)
		if index == 0:
			continue
		var row: int = first_vertex + (index - 1) * 4
		for strip: int in 3:
			var corner: int = row + strip
			_quad(surface, corner, corner + 1, corner + 5, corner + 4)


func _add_forecourt(surface: SurfaceTool, rect: Rect2) -> void:
	var centre: Vector2 = rect.get_center()
	_vertex(surface, centre, 0.83)
	for index: int in PATCH_EDGES:
		var angle: float = TAU * index / PATCH_EDGES
		var edge: Vector2 = Vector2.from_angle(angle) * rect.size * 0.49
		edge *= 0.94 + 0.06 * cos(5.0 * angle) + 0.035 * sin(9.0 * angle)
		_vertex(surface, centre + edge * 0.74, 0.76)
		_vertex(surface, centre + edge, 0.0)
	for index: int in PATCH_EDGES:
		var ring: int = 1 + index * 2
		var next: int = 1 + ((index + 1) % PATCH_EDGES) * 2
		surface.add_index(0)
		surface.add_index(ring)
		surface.add_index(next)
		_quad(surface, ring, ring + 1, next + 1, next)


func _vertex(surface: SurfaceTool, point: Vector2, opacity: float) -> void:
	var color: Color = DIRT.lerp(Color(0.69, 0.57, 0.40), _noise.get_noise_2dv(point) * 0.5 + 0.5)
	color.a = opacity
	surface.set_color(color)
	surface.set_normal(Vector3.UP)
	surface.add_vertex(Vector3(point.x - global_position.x, GROUND_LIFT, point.y - global_position.z))


static func _quad(surface: SurfaceTool, a: int, b: int, c: int, d: int) -> void:
	for index: int in [a, b, c, a, c, d]:
		surface.add_index(index)

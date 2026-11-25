class_name ArmyYardRoutes
extends RefCounted
## Uses the town's gate waypoints and detours between them around the current
## layout. The soldiers share the gate with workers without occupying physics
## space, so a marching formation cannot block the town's jobs or the leader.

const BODY_CLEARANCE: float = 0.29
const CORNER_CLEARANCE: float = 0.06

var _town: TownSim
var _gate_plane: Plane
var _obstacles: Array[Rect2] = []
var _visibility_graphs: Dictionary[bool, AStar2D] = {}


func _init(town: TownSim, gate_plane: Plane = Plane()) -> void:
	_town = town
	_gate_plane = gate_plane


func set_obstacles(footprints: Array[Rect2]) -> void:
	_obstacles.clear()
	_visibility_graphs.clear()
	for rect: Rect2 in footprints:
		_obstacles.append(rect.grow(BODY_CLEARANCE))


func is_walkable(point: Vector3) -> bool:
	return not _point_blocked(Vector2(point.x, point.z))


func plan(from: Vector3, destination: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var start: Vector3 = from
	for waypoint: Vector3 in _town.plan_route(from, destination, false):
		var start_flat: Vector2 = Vector2(start.x, start.z)
		var end_flat: Vector2 = Vector2(waypoint.x, waypoint.z)
		if not _segment_clear(start_flat, end_flat):
			var inside: bool = _town.is_inside_yard(start)
			if inside != _town.is_inside_yard(waypoint):
				return [] # A blocked gate must never be bypassed through the wall.
			var detour: Array[Vector3] = _find_detour(start_flat, end_flat, waypoint.y, inside)
			if detour.is_empty():
				return []
			result.append_array(detour)
		result.append(waypoint)
		start = waypoint
	return result


func _find_detour(from: Vector2, to: Vector2, height: float, inside: bool) -> Array[Vector3]:
	if _point_blocked(to):
		return []
	if not _visibility_graphs.has(inside):
		_visibility_graphs[inside] = _build_visibility_graph(height, inside)
	var graph: AStar2D = _visibility_graphs[inside]
	var corners: PackedInt64Array = graph.get_point_ids()
	graph.add_point(0, from)
	graph.add_point(1, to)
	for id: int in corners:
		var corner: Vector2 = graph.get_point_position(id)
		if _segment_clear(from, corner):
			graph.connect_points(0, id, false)
		if _segment_clear(corner, to):
			graph.connect_points(id, 1, false)
	var path: PackedVector2Array = graph.get_point_path(0, 1)
	graph.remove_point(0)
	graph.remove_point(1)
	var result: Array[Vector3] = []
	for index: int in range(1, path.size() - 1):
		var corner: Vector2 = path[index]
		result.append(Vector3(corner.x, height, corner.y))
	return result


## Reuse the obstacle-to-obstacle edges for each soldier until the yard changes.
func _build_visibility_graph(height: float, inside: bool) -> AStar2D:
	var graph: AStar2D = AStar2D.new()
	var points: Array[Vector2] = []
	for rect: Rect2 in _obstacles:
		for corner: Vector2 in _corners(rect.grow(CORNER_CLEARANCE)):
			var world_corner: Vector3 = Vector3(corner.x, height, corner.y)
			if _town.is_inside_yard(world_corner) != inside or _point_blocked(corner):
				continue
			if not inside and _gate_plane.distance_to(world_corner) < 0.0:
				continue
			var id: int = points.size() + 2 # IDs 0 and 1 are reserved for the query.
			graph.add_point(id, corner)
			for other: int in points.size():
				if _segment_clear(corner, points[other]):
					graph.connect_points(id, other + 2)
			points.append(corner)
	return graph


func _point_blocked(point: Vector2) -> bool:
	for rect: Rect2 in _obstacles:
		if rect.has_point(point):
			return true
	return false


func _segment_clear(from: Vector2, to: Vector2) -> bool:
	var bounds: Rect2 = Rect2(from, Vector2.ZERO).expand(to)
	for rect: Rect2 in _obstacles:
		if not rect.intersects(bounds, true):
			continue
		# A new building can start under a marching soldier. Let them leave
		# its footprint on the way to the next waypoint.
		if rect.has_point(to):
			return false
		if rect.has_point(from):
			continue
		var corners: PackedVector2Array = _corners(rect)
		for index: int in corners.size():
			if Geometry2D.segment_intersects_segment(from, to, corners[index], corners[(index + 1) % 4]) != null:
				return false
	return true


static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y),
	])

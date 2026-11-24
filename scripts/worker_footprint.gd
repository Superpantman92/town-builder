class_name WorkerFootprint
extends RefCounted
## Routes workers around a building with a rectangular BoxShape3D footprint.

const OBSTACLE_MARGIN: float = 0.4
# Leave space for the worker radius and the intermediate waypoint reach.
const CORNER_MARGIN: float = OBSTACLE_MARGIN + WorkerAgent.WAYPOINT_REACH + 0.15

var _building: Node3D
var _edges: PackedVector2Array
var _corners: PackedVector2Array


func _init(building: Node3D, collider: CollisionShape3D) -> void:
	_building = building
	var footprint: Rect2 = _footprint(collider)
	_edges = _rectangle_corners(footprint.grow(OBSTACLE_MARGIN))
	_corners = _rectangle_corners(footprint.grow(CORNER_MARGIN))


## Search the four outside corners when a direct segment crosses the footprint.
func around(from: Vector3, to: Vector3) -> Array[Vector3]:
	var start: Vector2 = _ground_point(_building.to_local(from))
	var finish: Vector2 = _ground_point(_building.to_local(to))
	if _segment_is_clear(start, finish):
		return []

	var paths: AStar2D = AStar2D.new()
	for index: int in _corners.size():
		paths.add_point(index, _corners[index])
	for index: int in _corners.size():
		paths.connect_points(index, (index + 1) % _corners.size())
	var start_id: int = _corners.size()
	var finish_id: int = start_id + 1
	paths.add_point(start_id, start)
	paths.add_point(finish_id, finish)
	for index: int in _corners.size():
		if _segment_is_clear(start, _corners[index]):
			paths.connect_points(start_id, index)
		if _segment_is_clear(_corners[index], finish):
			paths.connect_points(index, finish_id)

	var result: Array[Vector3] = []
	for index: int in paths.get_id_path(start_id, finish_id):
		if index < _corners.size():
			var corner: Vector2 = _corners[index]
			result.append(_building.to_global(Vector3(corner.x, 0.0, corner.y)))
	return result


func _footprint(collider: CollisionShape3D) -> Rect2:
	var size: Vector2 = _ground_point((collider.shape as BoxShape3D).size)
	return Rect2(_ground_point(_building.to_local(collider.global_position)) - size * 0.5, size)


func _segment_is_clear(from: Vector2, to: Vector2) -> bool:
	for index: int in _edges.size():
		var next: int = (index + 1) % _edges.size()
		if Geometry2D.segment_intersects_segment(from, to, _edges[index], _edges[next]) != null:
			return false
	return true


static func _rectangle_corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y),
	])


static func _ground_point(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

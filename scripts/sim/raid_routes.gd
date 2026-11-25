class_name RaidRoutes
extends RefCounted
## A walkable grid for raiders. The whole palisade footprint is solid,
## including the gate, so an outside-to-outside route cannot cross the yard.

const BODY_RADIUS: float = 0.37
const HALF_CELL: Vector2 = Vector2(0.5, 0.5)

var _grid: AStarGrid2D = AStarGrid2D.new()
var _centre: Vector2


func _init(centre: Vector3, island_radius: float, yard_radius: float,
		obstacles: Array[Rect2]) -> void:
	_centre = Vector2(centre.x, centre.z)
	var extent: int = ceili(island_radius)
	_grid.region = Rect2i(-extent, -extent, 2 * extent + 1, 2 * extent + 1)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for z: int in range(-extent, extent + 1):
		for x: int in range(-extent, extent + 1):
			var cell: Vector2 = Vector2(x, z)
			var nearest: Vector2 = Vector2.ZERO.clamp(cell - HALF_CELL, cell + HALF_CELL)
			if nearest.length_squared() < yard_radius * yard_radius \
					or (cell.abs() + HALF_CELL).length_squared() > island_radius * island_radius:
				_grid.set_point_solid(Vector2i(x, z))
	for obstacle: Rect2 in obstacles:
		var footprint: Rect2 = obstacle.grow(BODY_RADIUS + HALF_CELL.x)
		var first: Vector2i = Vector2i((footprint.position - _centre).ceil())
		var last: Vector2i = Vector2i((footprint.end - _centre).floor())
		var cells: Rect2i = Rect2i(first, last - first + Vector2i.ONE).intersection(_grid.region)
		if cells.has_area():
			_grid.fill_solid_region(cells)


func plan(from: Vector3, destination: Vector3) -> Array[Vector3]:
	var start: Vector2i = _cell_at(from)
	var goal: Vector2i = _cell_at(destination)
	var result: Array[Vector3] = []
	if not _is_open(start):
		return result
	# A target can stand right up against a prop or the outside of the wall.
	# Close in from the nearest free cell and let CombatSim check strike reach.
	var goal_is_open: bool = _is_open(goal)
	if not goal_is_open:
		goal = _nearest_open(goal, destination)
	if not _is_open(goal):
		return result
	var path: PackedVector2Array = _grid.get_point_path(start, goal)
	if path.is_empty():
		return result
	for i: int in range(1, path.size()):
		var point: Vector2 = path[i] + _centre
		result.append(Vector3(point.x, destination.y, point.y))
	if goal_is_open:
		result.append(destination)
	return result


func _cell_at(point: Vector3) -> Vector2i:
	return Vector2i((Vector2(point.x, point.z) - _centre).round())


func _is_open(cell: Vector2i) -> bool:
	return _grid.is_in_boundsv(cell) and not _grid.is_point_solid(cell)


func _nearest_open(cell: Vector2i, target: Vector3) -> Vector2i:
	var nearest: Vector2i = cell
	var target_xz: Vector2 = Vector2(target.x, target.z) - _centre
	var best_distance: float = INF
	for z: int in range(-2, 3):
		for x: int in range(-2, 3):
			var candidate: Vector2i = cell + Vector2i(x, z)
			var distance: float = Vector2(candidate).distance_squared_to(target_xz)
			if distance < best_distance and _is_open(candidate):
				nearest = candidate
				best_distance = distance
	return nearest

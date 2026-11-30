extends Control
## Top-down preview of the chosen layout, drawn directly from its map data.

var _map: Dictionary = {}
var _roads: RoadGraph
var _town_colors: Dictionary = {}
var _scale: float = 1.0


func _init() -> void:
	name = "MapPreview"
	custom_minimum_size.y = 164.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(queue_redraw)
	Settings.changed.connect(queue_redraw)


func set_map(data: Dictionary) -> void:
	_map = data
	_roads = RoadGraph.from_dict(data)
	_town_colors.clear()
	for town: Dictionary in data["towns"]:
		_town_colors[town["id"]] = Color(town["color"])
	queue_redraw()


func _project(p: Vector3) -> Vector2:
	return size * 0.5 + Vector2(p.x, p.z) * _scale


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#202d23"))
	if _roads == null:
		return
	_scale = minf(size.x, size.y) * 0.5 / float(_map.get("extent", MapGen.BASE_EXTENT))
	for feature: Dictionary in _map.get("terrain_tiles", []):
		var color := Color("#45623f") if feature["type"] == "forest" else Color("#727153")
		draw_circle(_project(MapGen.point(feature["pos"])), float(feature["radius"]) * _scale, color, true, -1, true)
	var river: Dictionary = _map.get("river", {})
	var points: PackedVector2Array = []
	for p: Vector3 in MapScenery.river_points(river):
		points.append(_project(p))
	if points.size() >= 2:
		draw_polyline(points, MapScenery.WATER, float(river["width"]) * _scale, true)
	for edge: Array in _roads.edges:
		RoadStyle.draw_segment(self, _project(_roads.position_of(edge[0])), _project(_roads.position_of(edge[1])),
			Terrain.route_type(edge[0], edge[1], _roads))
	for field: Dictionary in _map.get("outskirts", []):
		draw_circle(_project(MapGen.point(field["pos"])), 1.0, Color("#718557"))
	for landmark: Dictionary in _map.get("landmarks", []):
		draw_circle(_project(MapGen.point(landmark["pos"])), 2.0, Color("#e8d6af"))
	for id: String in _roads.nodes:
		var kind: String = _roads.nodes[id]["kind"]
		if kind == "waypoint":
			continue
		var p: Vector2 = _project(_roads.position_of(id))
		var radius: float = 5.0 if kind == "town" else 3.0
		draw_circle(p, radius + 1.0, Color("#141912"), true, -1, true)
		draw_circle(p, radius, Palette.lord(id if kind == "town" else "neutral",
			_town_colors.get(id, Color("#d1b779"))), true, -1, true)
		if Settings.accessible_palette and kind != "exchange":
			Palette.draw_lord_cue(self, id if kind == "town" else "neutral", p, radius * 0.66)
		if id == Game.PLAYER_TOWN:
			draw_arc(p, radius + 2.0, 0.0, TAU, 20, Color.WHITE, 1.0, true)
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.BORDER, false, 1.0)

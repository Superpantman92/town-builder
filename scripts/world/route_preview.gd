extends Node3D
## Dotted route on the roads plus an ETA chip at its end (spec 1.8 / 2.3).

const DOT_SPACING := 3.0

var _dots: MultiMesh
var _chip: Label3D
var shown_path: Array[String] = []


func _ready() -> void:
	var dots := MultiMeshInstance3D.new()
	dots.layers = WorldDetail.HUD_LAYER
	dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dots = MultiMesh.new()
	_dots.transform_format = MultiMesh.TRANSFORM_3D
	_dots.use_colors = true
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.9, 0.2, 0.9)
	_dots.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dots.material_override = mat
	dots.multimesh = _dots
	add_child(dots)
	_chip = Label3D.new()
	_chip.layers = WorldDetail.HUD_LAYER
	_chip.font = UiTheme.font(false)
	_chip.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_chip.pixel_size = 0.07
	_chip.font_size = 36
	_chip.outline_size = 8
	_chip.no_depth_test = true
	_chip.modulate = Color(0.89, 0.71, 0.29)
	add_child(_chip)
	clear()


func clear() -> void:
	_dots.visible_instance_count = 0
	_chip.visible = false
	shown_path = []


## Dots from `from_distance` metres along `path` to its end, chip with `eta`.
func show_route(path: Array[String], from_distance: float, eta: float, color: Color = Color(0.89, 0.71, 0.29)) -> void:
	clear()
	if path.size() < 2:
		return
	shown_path = path.duplicate()
	var roads: RoadGraph = Game.roads
	var total: float = roads.path_length(path)
	var count: int = maxi(0, ceili((total - from_distance) / DOT_SPACING))
	if _dots.instance_count < count:
		_dots.instance_count = count
	_dots.visible_instance_count = count
	var edge: int = 1
	var start: float = 0.0
	var end: float = roads.edge_length(path[0], path[1])
	for i: int in count:
		var d: float = from_distance + i * DOT_SPACING
		while d >= end and edge < path.size() - 1:
			edge += 1
			start = end
			end += roads.edge_length(path[edge - 1], path[edge])
		var a: Vector3 = roads.position_of(path[edge - 1])
		var b: Vector3 = roads.position_of(path[edge])
		var p: Vector3 = a.lerp(b, (d - start) / maxf(end - start, 0.001))
		var type: String = Terrain.route_type(path[edge - 1], path[edge], roads)
		_dots.set_instance_transform(i, Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.3))
		_dots.set_instance_color(i, color if type == "road" else RoadStyle.color(type).lightened(0.2))
	_chip.position = Game.roads.position_of(path[path.size() - 1]) + Vector3(0, 9, 0)
	_chip.text = "ETA %s" % Game.format_clock(ceilf(eta))
	_chip.visible = true


func dot_count() -> int:
	return _dots.visible_instance_count


func chip_text() -> String:
	return _chip.text if _chip.visible else ""

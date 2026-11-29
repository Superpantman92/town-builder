extends Node3D
## Dotted route on the roads plus an ETA chip at its end (spec 1.8 / 2.3).

const DOT_SPACING := 3.0

var _dots: Node3D
var _chip: Label3D
var shown_path: Array[String] = []


func _ready() -> void:
	_dots = Node3D.new()
	add_child(_dots)
	_chip = Label3D.new()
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
	for c: Node in _dots.get_children():
		_dots.remove_child(c)
		c.queue_free()
	_chip.visible = false
	shown_path = []


## Dots from `from_distance` metres along `path` to its end, chip with `eta`.
func show_route(path: Array[String], from_distance: float, eta: float, color: Color = Color(0.89, 0.71, 0.29)) -> void:
	clear()
	if path.size() < 2:
		return
	shown_path = path.duplicate()
	var total: float = Game.roads.path_length(path)
	var d: float = from_distance
	while d < total:
		MeshKit.box(_dots, Vector3(0.9, 0.2, 0.9), Game.roads.position_along(path, d) + Vector3(0, 0.3, 0), color)
		d += DOT_SPACING
	_chip.position = Game.roads.position_of(path[path.size() - 1]) + Vector3(0, 9, 0)
	_chip.text = "ETA %s" % Game.format_clock(ceilf(eta))
	_chip.visible = true


func dot_count() -> int:
	return _dots.get_child_count()


func chip_text() -> String:
	return _chip.text if _chip.visible else ""

extends Control
## A brass rim with beveled corner plates. The map beneath keeps its input.

var span: float = 28.0
var rim: float = 5.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	if size.x < span * 2.0 or size.y < span * 2.0:
		return
	var soot := Color("#181512")
	var brass := Color("#775e39")
	var highlight := Color("#c4a264")
	draw_rect(Rect2(Vector2.ONE * rim / 2.0, size - Vector2.ONE * rim), soot, false, rim)
	draw_rect(Rect2(Vector2.ONE * 1.5, size - Vector2.ONE * 3.0), brass, false, 1.0)
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
		var direction: Vector2 = Vector2.ONE - corner * 2.0
		draw_set_transform(corner * size, 0.0, direction)
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, 0), Vector2(span, 0), Vector2(span - 7, rim),
			Vector2(rim + 7, rim), Vector2(rim, rim + 7), Vector2(rim, span - 7),
			Vector2(0, span)]), brass)
		draw_polyline(PackedVector2Array([
			Vector2(1, span - 6), Vector2(rim - 1, span - 9), Vector2(rim - 1, rim + 6),
			Vector2(rim + 6, rim - 1), Vector2(span - 9, rim - 1), Vector2(span - 6, 1)]),
			highlight, 1.0, true)
		var center := Vector2.ONE * (rim + 1)
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(0, -3), center + Vector2(3, 0),
			center + Vector2(0, 3), center + Vector2(-3, 0)]), highlight)

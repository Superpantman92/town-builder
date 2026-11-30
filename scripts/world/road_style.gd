class_name RoadStyle
extends RefCounted
## A shared route palette for the world, minimap, and New Game preview.

const TYPES: Array[String] = ["road", "bridge", "ford", "pass", "track"]
const COLORS := {
	"road": Palette.ROAD,
	"bridge": Color("#c7a569"),
	"ford": Color("#79bab2"),
	"pass": Color("#b0a9b0"),
	"track": Color("#789551"),
}
const WIDTHS := {"road": 3.2, "bridge": 3.2, "ford": 2.8, "pass": 2.4, "track": 1.8}


static func color(type: String) -> Color:
	return COLORS.get(type, Palette.ROAD)


static func _line_width(type: String) -> float:
	return {"road": 1.6, "track": 1.5, "ford": 2.4}.get(type, 2.5)


static func _dash_length(type: String) -> float:
	return {"track": 3.0, "ford": 2.0}.get(type, 0.0)


static func draw_segment(canvas: Control, a: Vector2, b: Vector2, type: String) -> void:
	var dash: float = _dash_length(type)
	if dash > 0.0:
		canvas.draw_dashed_line(a, b, color(type), _line_width(type), dash, false, true)
	else:
		canvas.draw_line(a, b, color(type), _line_width(type), true)


## Collect independent line segments so each style draws once on the minimap.
static func collect(lines: Dictionary, a: Vector2, b: Vector2, type: String) -> void:
	var points: PackedVector2Array = lines.get(type, PackedVector2Array())
	var dash: float = _dash_length(type)
	if dash <= 0.0:
		points.append(a)
		points.append(b)
	else:
		var length: float = a.distance_to(b)
		var axis: Vector2 = a.direction_to(b)
		for i: int in ceili(length / (dash * 2.0)):
			var start: float = i * dash * 2.0
			points.append(a + axis * start)
			points.append(a + axis * minf(start + dash, length))
	lines[type] = points


static func draw_collected(canvas: Control, lines: Dictionary) -> void:
	for type: String in lines:
		canvas.draw_multiline(lines[type], color(type), _line_width(type), true)

class_name RoadStyle
extends RefCounted
## Route colors and markings shared by three map views.

const TYPES: Array[String] = ["road", "bridge", "ford", "pass", "track"]
const COLORS := {
	"road": Palette.ROAD,
	"bridge": Color("#c7a569"),
	"ford": Color("#79bab2"),
	"pass": Color("#b0a9b0"),
	"track": Color("#789551"),
}
const ACCESSIBLE_COLORS := {
	"road": Color("#f5f5f5"),
	"bridge": Color("#e69f00"),
	"ford": Color("#56b4e9"),
	"pass": Color("#cc79a7"),
	"track": Color("#f0e442"),
}
const BASE_PATTERNS := {"track": [3.0, 3.0], "ford": [2.0, 2.0]}
const PATTERNS := {"ford": [1.0, 2.1], "pass": [5.5, 2.0, 1.4, 2.0], "track": [3.0, 3.0]}
const WIDTHS := {"road": 3.2, "bridge": 3.2, "ford": 2.8, "pass": 2.4, "track": 1.8}


static func color(type: String) -> Color:
	return (ACCESSIBLE_COLORS if Settings.accessible_palette else COLORS).get(type, Palette.ROAD)


static func _line_width(type: String) -> float:
	if Settings.accessible_palette and type == "bridge":
		return 1.0
	return {"road": 1.6, "track": 1.5, "ford": 2.4}.get(type, 2.5)


static func draw_segment(canvas: Control, a: Vector2, b: Vector2, type: String) -> void:
	var points: PackedVector2Array = markings(a, b, type)
	if not points.is_empty():
		canvas.draw_multiline(points, color(type), _line_width(type), true)


## Independent line segments for native map drawing and a batched 3D overlay.
static func markings(a: Vector2, b: Vector2, type: String, world_units: bool = false) -> PackedVector2Array:
	var points: PackedVector2Array = []
	var axis: Vector2 = a.direction_to(b)
	if Settings.accessible_palette and type == "bridge":
		var offset: Vector2 = axis.orthogonal() * 1.25
		return [a + offset, b + offset, a - offset, b - offset]
	var pattern: Array = (PATTERNS if Settings.accessible_palette else BASE_PATTERNS).get(type, [])
	if pattern.is_empty():
		return [a, b]
	var length: float = a.distance_to(b)
	var start: float = 0.0
	var scale: float = 2.0 if world_units else 1.0
	var part: int = 0
	while start < length:
		var end: float = minf(start + float(pattern[part]) * scale, length)
		if part % 2 == 0:
			points.append(a + axis * start)
			points.append(a + axis * end)
		start = end
		part = (part + 1) % pattern.size()
	return points


static func collect(lines: Dictionary, a: Vector2, b: Vector2, type: String) -> void:
	var points: PackedVector2Array = lines.get(type, PackedVector2Array())
	points.append_array(markings(a, b, type))
	lines[type] = points


static func draw_collected(canvas: Control, lines: Dictionary) -> void:
	for type: String in lines:
		if not lines[type].is_empty():
			canvas.draw_multiline(lines[type], color(type), _line_width(type), true)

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


static func draw_segment(canvas: Control, a: Vector2, b: Vector2, type: String) -> void:
	var ink: Color = color(type)
	if type == "track":
		canvas.draw_dashed_line(a, b, ink, 1.5, 3.0, false, true)
	elif type == "ford":
		canvas.draw_dashed_line(a, b, ink, 2.4, 2.0, false, true)
	else:
		canvas.draw_line(a, b, ink, 1.6 if type == "road" else 2.5, true)

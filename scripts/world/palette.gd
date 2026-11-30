class_name Palette
extends RefCounted
## Warm placeholder palette shared by the art scenes.

const GRASS := Color(0.42, 0.6, 0.3)
const ROAD := Color(0.55, 0.42, 0.28)
const STONE := Color(0.62, 0.6, 0.57)
const STONE_DARK := Color(0.45, 0.44, 0.42)
const TIMBER := Color(0.55, 0.38, 0.22)
const PLASTER := Color(0.9, 0.84, 0.7)
const ROOF_TILE := Color(0.78, 0.33, 0.2)
const ROOF_ORANGE := Color(0.86, 0.5, 0.22)
const WOOD_DARK := Color(0.36, 0.25, 0.15)
const PINE := Color(0.18, 0.4, 0.24)
const WHEAT := Color(0.9, 0.78, 0.36)
const SOIL := Color(0.45, 0.33, 0.2)
const ROCK := Color(0.55, 0.53, 0.5)
const NEUTRAL := Color(0.85, 0.85, 0.8)

## Accessible lord colors from the Okabe–Ito palette. Shape is encoded separately.
const LORD_COLORS := {"player": Color("#56b4e9"), "baron": Color("#cc79a7"),
	"warlord": Color("#e69f00"), "merchant": Color("#f0e442"), "neutral": Color("#d5d5d5")}
const LORD_SHAPES := {"player": "triangle", "baron": "square", "warlord": "diamond", "merchant": "circle"}


static func lord(owner: String, usual: Color) -> Color:
	return LORD_COLORS.get(owner, usual) if Settings.accessible_palette else usual


static func lord_shape(owner: String) -> String:
	return LORD_SHAPES.get(owner, "cross")


static func marker_points(shape: String) -> PackedVector2Array:
	match shape:
		"triangle": return [Vector2(0, -1.3), Vector2(1.15, 0.8), Vector2(-1.15, 0.8)]
		"square": return [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
		"diamond": return [Vector2(0, -1.3), Vector2(1.1, 0), Vector2(0, 1.3), Vector2(-1.1, 0)]
		"cross": return [Vector2(-0.4, -1), Vector2(0.4, -1), Vector2(0.4, -0.4), Vector2(1, -0.4),
			Vector2(1, 0.4), Vector2(0.4, 0.4), Vector2(0.4, 1), Vector2(-0.4, 1),
			Vector2(-0.4, 0.4), Vector2(-1, 0.4), Vector2(-1, -0.4), Vector2(-0.4, -0.4)]
	var circle: PackedVector2Array = []
	for i: int in 12:
		circle.append(Vector2.from_angle(i * TAU / 12.0))
	return circle


static func draw_lord_cue(canvas: CanvasItem, owner: String, center: Vector2, radius: float) -> void:
	var points: PackedVector2Array = marker_points(lord_shape(owner))
	for i: int in points.size():
		points[i] = center + points[i] * radius
	canvas.draw_colored_polygon(points, Color("#131c25"))

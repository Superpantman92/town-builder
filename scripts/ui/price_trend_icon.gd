class_name PriceTrendIcon
extends Control
## Tiny market sparkline for the sell-price popover. The sell slider is units
## per 1 gold: near 1:1 a unit is dear (green rising line, slower sales), near
## 5:1 it is cheap (red falling line, sells fast). The colour interpolates
## green -> amber at 3:1 -> red across the range.

const MIN_RATIO := 1
const MAX_RATIO := 5
const MID_RATIO := 3

var ratio: int = MID_RATIO:
	set(value):
		ratio = clampi(value, MIN_RATIO, MAX_RATIO)
		color = color_for_ratio(float(ratio))
		queue_redraw()
## Current line colour, also read by tests and the popover text.
var color: Color = UiTheme.AMBER


func _ready() -> void:
	custom_minimum_size = Vector2(44.0, 22.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	color = color_for_ratio(float(ratio))


## Green at 1:1, amber at 3:1, red at 5:1, blended in between.
static func color_for_ratio(value: float) -> Color:
	var r: float = clampf(value, float(MIN_RATIO), float(MAX_RATIO))
	# Return the named stops exactly (no lerp rounding at 1 / 3 / 5).
	if r <= float(MIN_RATIO):
		return UiTheme.GREEN
	if is_equal_approx(r, float(MID_RATIO)):
		return UiTheme.AMBER
	if r >= float(MAX_RATIO):
		return UiTheme.RED
	if r < float(MID_RATIO):
		return UiTheme.GREEN.lerp(UiTheme.AMBER, (r - 1.0) / float(MID_RATIO - MIN_RATIO))
	return UiTheme.AMBER.lerp(UiTheme.RED, (r - float(MID_RATIO)) / float(MAX_RATIO - MID_RATIO))


## +1 at 1:1 (rising), 0 at 3:1, -1 at 5:1 (falling).
func trend_slope() -> float:
	return (float(MID_RATIO) - float(ratio)) / float(MAX_RATIO - MID_RATIO)


func is_rising() -> bool:
	return trend_slope() > 0.0


func is_falling() -> bool:
	return trend_slope() < 0.0


func set_ratio(value: int) -> void:
	ratio = value


## Convenience aliases for view code and tests.
var trend_color: Color:
	get:
		return color

var rising: bool:
	get:
		return is_rising()

var falling: bool:
	get:
		return is_falling()

var trend: String:
	get:
		if is_rising():
			return "rising"
		if is_falling():
			return "falling"
		return "flat"


func _draw() -> void:
	var w: float = size.x if size.x > 0.0 else custom_minimum_size.x
	var h: float = size.y if size.y > 0.0 else custom_minimum_size.y
	if w <= 4.0 or h <= 4.0:
		return
	var pad: float = 3.0
	var slope: float = trend_slope()
	var points := PackedVector2Array()
	var steps: int = 6
	for i: int in steps:
		var t: float = float(i) / float(steps - 1)
		# A rising market draws a line climbing left-to-right (smaller y).
		var trend: float = -slope * (t - 0.5) * (h - pad * 2.0) * 0.62
		var ripple: float = sin(t * PI * 2.0) * h * 0.045
		points.append(Vector2(pad + t * (w - pad * 2.0), h * 0.5 + trend + ripple))
	# Faint baseline so the sparkline reads as a chart even when flat.
	draw_line(Vector2(pad, h * 0.5), Vector2(w - pad, h * 0.5), Color(color, 0.18), 1.0, true)
	draw_polyline(points, color, 2.0, true)
	draw_circle(points[points.size() - 1], 2.2, color)
	if absf(slope) > 0.2:
		var tip: Vector2 = points[points.size() - 1]
		var back: Vector2 = points[points.size() - 2]
		var dir: Vector2 = (tip - back).normalized()
		var side: Vector2 = Vector2(-dir.y, dir.x)
		draw_line(tip, tip - dir * 5.0 + side * 3.0, color, 2.0, true)
		draw_line(tip, tip - dir * 5.0 - side * 3.0, color, 2.0, true)

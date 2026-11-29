extends Control
## Two independently scaled coin piles. Counts are drawn by one control.

const GOLD_STEPS: Array[int] = [1, 5, 15, 40, 100, 250, 500]
const SILVER_STEPS: Array[int] = [1, 3, 10, 25, 50, 75, 100]
const GOLD_COLORS: Array[Color] = [UiTheme.GOLD_DARK, UiTheme.GOLD, UiTheme.GOLD_LIGHT]
const SILVER_COLORS: Array[Color] = [Color("#657282"), Color("#AAB7C6"), Color("#E2EAF3")]

var gold_layers: int = 0
var silver_layers: int = 0


func _init() -> void:
	name = "CoinStacks"
	custom_minimum_size = Vector2(36, 20)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_amounts(gold: int, silver: int) -> void:
	var next_gold: int = _layers(gold, GOLD_STEPS)
	var next_silver: int = _layers(silver, SILVER_STEPS)
	if gold_layers == next_gold and silver_layers == next_silver:
		return
	gold_layers = next_gold
	silver_layers = next_silver
	queue_redraw()


static func _layers(amount: int, thresholds: Array[int]) -> int:
	var count: int = 0
	for threshold: int in thresholds:
		if amount < threshold:
			break
		count += 1
	return count


func _draw() -> void:
	_draw_stack(9.0, gold_layers, GOLD_COLORS)
	_draw_stack(27.0, silver_layers, SILVER_COLORS)
	draw_set_transform(Vector2.ZERO)


func _draw_stack(x: float, layers: int, colors: Array[Color]) -> void:
	for i: int in layers:
		var y: float = size.y / 2.0 + 6.0 - i * 2.0
		draw_set_transform(Vector2(x, y), 0.0, Vector2(1.0, 0.42))
		draw_circle(Vector2(0.0, 3.0), 7.0, colors[0], true, -1.0, true)
		draw_circle(Vector2.ZERO, 7.0, colors[1], true, -1.0, true)
		if i == layers - 1:
			draw_arc(Vector2.ZERO, 5.0, 0.0, TAU, 20, colors[2], 1.0, true)

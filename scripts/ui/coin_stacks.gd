extends Control
## A gold coin pile that grows with the treasury (gold is the only currency).

const GOLD_STEPS: Array[int] = [1, 10, 25, 50, 100, 200, 400, 800, 1500]
const GOLD_COLORS: Array[Color] = [UiTheme.GOLD_DARK, UiTheme.GOLD, UiTheme.GOLD_LIGHT]

var gold_layers: int = 0


func _init() -> void:
	name = "CoinStacks"
	custom_minimum_size = Vector2(18, 24)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_amount(gold: int) -> void:
	var next_gold: int = _layers(gold, GOLD_STEPS)
	if gold_layers == next_gold:
		return
	gold_layers = next_gold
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
	draw_set_transform(Vector2.ZERO)


func _draw_stack(x: float, layers: int, colors: Array[Color]) -> void:
	for i: int in layers:
		var y: float = size.y / 2.0 + 7.0 - i * 2.0
		draw_set_transform(Vector2(x, y), 0.0, Vector2(1.0, 0.42))
		draw_circle(Vector2(0.0, 3.0), 7.0, colors[0], true, -1.0, true)
		draw_circle(Vector2.ZERO, 7.0, colors[1], true, -1.0, true)
		if i == layers - 1:
			draw_arc(Vector2.ZERO, 5.0, 0.0, TAU, 20, colors[2], 1.0, true)

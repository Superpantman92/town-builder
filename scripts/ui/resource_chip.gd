class_name ResourceChip
extends Label
## Animates the stock number independently of the storage cap and net rate.

const TICK_TIME := 0.24

var _resource: String
var _town_instance: int = 0
var _target: int
var _displayed: float
var _suffix: String
var _base_color: Color = UiTheme.TEXT
var _flash_color: Color
var _flash_strength: float = 0.0
var _tween: Tween


func configure(resource: String, icon: TextureRect) -> void:
	_resource = resource
	add_theme_font_size_override("font_size", UiTheme.SMALL_TEXT)
	if resource == "gold":
		add_theme_font_size_override("font_size", UiTheme.GOLD_TEXT)
		add_theme_font_override("font", UiTheme.semibold())
		var background: StyleBoxFlat = UiTheme.box(Color("#3C2D17"), Color(UiTheme.GOLD, 0.55), 1, 6)
		background.set_content_margin_all(2)
		background.content_margin_left = 6
		background.content_margin_right = 6
		add_theme_stylebox_override("normal", background)
		icon.custom_minimum_size = Vector2(26, 26)
		resized.connect(func() -> void: pivot_offset = size / 2.0)


func update_stock(amount: float, rate: float, cap: float, compact: bool, town_instance: int) -> void:
	var next: int = int(amount)
	if _resource == "gold":
		var whole_rate: int = roundi(absf(rate))
		_suffix = "" if whole_rate == 0 else (" +" if rate > 0.0 else " -") + gold_text(whole_rate)
		_base_color = UiTheme.GOLD_LIGHT
	else:
		_suffix = (" %+.0f" % rate) if compact else ("/%d %+.0f" % [int(cap), rate])
		_base_color = UiTheme.AMBER if amount >= cap * 0.9 else (UiTheme.RED if rate < 0.0 else UiTheme.TEXT)
	if _town_instance != town_instance or Settings.reduce_motion or not is_visible_in_tree():
		_stop()
		_displayed = float(next)
	elif next != _target:
		_animate(next)
	_town_instance = town_instance
	_target = next
	_render()


func _animate(next: int) -> void:
	_stop()
	_flash_color = UiTheme.GREEN if next > _target else UiTheme.RED
	_flash_strength = 1.0
	_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_displayed, _displayed, float(next), TICK_TIME)
	_tween.tween_method(_set_flash, 1.0, 0.0, TICK_TIME)
	if _resource == "gold":
		scale = Vector2.ONE * 1.04
		_tween.tween_property(self, "scale", Vector2.ONE, TICK_TIME)


func _stop() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_flash_strength = 0.0
	scale = Vector2.ONE


func _set_displayed(value: float) -> void:
	_displayed = value
	_render()


func _set_flash(strength: float) -> void:
	_flash_strength = strength
	add_theme_color_override("font_color", _base_color.lerp(_flash_color, strength))


func _render() -> void:
	var value: int = roundi(_displayed)
	text = (gold_text(value) if _resource == "gold" else str(value)) + _suffix
	add_theme_color_override("font_color", _base_color.lerp(_flash_color, _flash_strength))


## Display the treasury and offer amounts in gold, including fractional gold
## when the current treasury stores smaller units.
static func gold_text(amount: float) -> String:
	var market: Dictionary = Defs.economy.get("market", {})
	var units_per_gold: float = maxf(1.0, float(market.get("silver_per_gold", 1)))
	var value: float = amount / units_per_gold
	return String.num(value, 2).trim_suffix(".0") + "g"

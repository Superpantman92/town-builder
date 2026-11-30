class_name PurchaseFeedback
extends Control
## A match-local pool for coin flights above panels and below the cursor.

const MAX_COINS := 8
const FLIGHT_TIME := 0.4
const COIN_SIZE := 18.0
const LAYER_KEY := &"purchase_feedback"
const FLIGHT_KEY := &"flight"

var _target: Control
var _refresh_hud: Callable
var _coins: Array[TextureRect] = []
var _next_coin: int = 0


func setup(hud: Control, target: Control, refresh_hud: Callable) -> void:
	name = "PurchaseFeedback"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 10
	_target = target
	_refresh_hud = refresh_hud
	hud.set_meta(LAYER_KEY, self)
	hud.add_child(self)
	var texture: Texture2D = UiTheme.icon("gold")
	for i: int in MAX_COINS:
		var coin := TextureRect.new()
		coin.texture = texture
		coin.size = Vector2.ONE * COIN_SIZE
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		coin.pivot_offset = coin.size / 2.0
		coin.hide()
		add_child(coin)
		_coins.append(coin)


## An action can return success to play feedback from its own button.
static func bind(button: Button, action: Callable) -> void:
	button.pressed.connect(func() -> void:
		if action.call():
			play(button, center(button)))


static func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size / 2.0)


static func play(context: Control, from_viewport: Vector2) -> void:
	var parent: Node = context
	while parent != null and not parent.has_meta(LAYER_KEY):
		parent = parent.get_parent()
	if parent != null:
		var layer: PurchaseFeedback = parent.get_meta(LAYER_KEY)
		layer._play(from_viewport)


func _play(from_viewport: Vector2) -> void:
	Sfx.coin()
	_refresh_hud.call()
	if Settings.reduce_motion or not is_instance_valid(_target) or not is_visible_in_tree():
		return
	var inverse: Transform2D = get_global_transform_with_canvas().affine_inverse()
	var start: Vector2 = inverse * from_viewport
	var finish: Vector2 = inverse * center(_target)
	for offset: float in [-12.0, 0.0, 12.0]:
		_fly(start, finish, offset)


func _fly(start: Vector2, finish: Vector2, spread: float) -> void:
	var coin: TextureRect = _coins[_next_coin]
	_next_coin = (_next_coin + 1) % MAX_COINS
	if coin.has_meta(FLIGHT_KEY):
		var previous: Tween = coin.get_meta(FLIGHT_KEY)
		previous.kill()
	coin.scale = Vector2.ONE
	coin.modulate.a = 1.0
	coin.position = start - coin.pivot_offset
	coin.show()
	var tween: Tween = coin.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var bend: Vector2 = (start + finish) / 2.0 + Vector2(spread, -28.0 - absf(spread))
	tween.tween_method(_move_coin.bind(coin, start, bend, finish), 0.0, 1.0, FLIGHT_TIME)
	tween.tween_property(coin, "scale", Vector2.ONE * 0.6, FLIGHT_TIME)
	tween.tween_property(coin, "modulate:a", 0.0, FLIGHT_TIME * 0.3).set_delay(FLIGHT_TIME * 0.7)
	tween.chain().tween_callback(coin.hide)
	tween.finished.connect(coin.remove_meta.bind(FLIGHT_KEY))
	coin.set_meta(FLIGHT_KEY, tween)


func _move_coin(progress: float, coin: TextureRect, start: Vector2, bend: Vector2, finish: Vector2) -> void:
	coin.position = start.bezier_interpolate(bend, bend, finish, progress) - coin.pivot_offset

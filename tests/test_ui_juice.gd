extends GutTest

var _saved_reduce_motion: bool


func before_each() -> void:
	_saved_reduce_motion = Settings.reduce_motion
	Settings.reduce_motion = false


func after_each() -> void:
	Settings.reduce_motion = _saved_reduce_motion


func test_action_button_punches_and_plays_one_click() -> void:
	var viewport: SubViewport = _viewport()
	var button := ActionButton.new("upgrade")
	button.position = Vector2(30, 30)
	viewport.add_child(button)
	await wait_process_frames(1)
	var clicks: int = Sfx.clicks
	var actions: Array[String] = []
	button.action_pressed.connect(actions.append)
	var spot: Vector2 = button.position + Vector2(1.0, button.size.y / 2.0)
	_send_press(viewport, spot, true)
	assert_eq(Sfx.clicks, clicks + 1)
	var motion := InputEventMouseMotion.new()
	motion.position = spot + Vector2.DOWN
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	viewport.push_input(motion, true)
	_send_press(viewport, motion.position, false)
	assert_eq(actions, ["upgrade"] as Array[String], "the button edge still accepts the click")
	assert_almost_eq(button.scale.x, 0.92, 0.001)
	assert_eq(Sfx.clicks, clicks + 1, "release does not play a second click")
	await wait_seconds(UiJuice.PRESS_TIME + 0.07)
	assert_eq(button.scale, Vector2.ONE)


func test_unaffordable_action_shakes_and_plays_nope() -> void:
	Game.new_game(3)
	var town: Town = Game.player_town()
	Game.paused = true
	town.stock["wood"] = 0.0
	town.stock["stone"] = 0.0
	var viewport: SubViewport = _viewport()
	var button := ActionButton.new("upgrade")
	button.position = Vector2(30, 30)
	viewport.add_child(button)
	button.update_for(ActionCatalog.sel_site(town.id))
	assert_true(button.disabled)
	await wait_process_frames(1)
	var thunks: int = Sfx.thunks
	var clicks: int = Sfx.clicks
	var actions: Array[String] = []
	button.action_pressed.connect(actions.append)
	_click(viewport, button.position + button.size / 2.0)
	assert_eq(Sfx.thunks, thunks + 1)
	assert_eq(Sfx.clicks, clicks)
	assert_true(actions.is_empty(), "blocked button cannot act")
	assert_true(button.has_meta(UiJuice.TWEEN_KEY), "shake is scheduled")
	await wait_seconds(UiJuice.SHAKE_TIME + 0.07)
	assert_almost_eq(button.rotation, 0.0, 0.001)
	Game.paused = false


func test_trade_lock_protects_incoming_and_shifted_cards() -> void:
	var viewport: SubViewport = _viewport()
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 180.0
	viewport.add_child(list)
	var handled: Array[String] = []
	var first: TradeCardMotion = _card(list, handled, "first")
	var second: TradeCardMotion = _card(list, handled, "second")
	var spot := Vector2(35, 25)
	await wait_seconds(TradeCardMotion.LOCK_TIME * 0.55)
	assert_almost_eq(first.button.modulate.a, TradeCardMotion.LOCKED_ALPHA, 0.001)
	var clicks: int = Sfx.clicks
	_click(viewport, spot)
	_click(viewport, first.dismiss_button.get_global_rect().get_center())
	assert_true(handled.is_empty(), "the pointer cannot activate either control while locked")
	assert_eq(Sfx.clicks, clicks, "the lock also suppresses click cues")
	await wait_seconds(TradeCardMotion.LOCK_TIME * 0.55)
	_click(viewport, spot)
	assert_eq(handled, ["first"] as Array[String])
	first.close()
	assert_true(is_instance_valid(first))
	_click(viewport, spot)
	assert_eq(handled.size(), 1, "the closing card stays in the way")
	await wait_seconds(TradeCardMotion.CLOSE_TIME + 0.08)
	assert_false(is_instance_valid(first), "closing frees the card")
	assert_false(second.can_activate(), "the card entering the vacated slot is protected")
	_click(viewport, spot)
	assert_eq(handled.size(), 1)
	await wait_seconds(TradeCardMotion.LOCK_TIME)
	_click(viewport, spot)
	assert_eq(handled, ["first", "second"] as Array[String])


func test_stock_counts_tick_in_both_directions_with_feedback() -> void:
	var wood: ResourceChip = _chip("wood")
	wood.update_stock(30.0, 2.0, 100.0, false, 1)
	wood.update_stock(15.0, 2.0, 100.0, false, 1)
	assert_eq(wood.text, "30/100 +2")
	assert_true(wood.get_theme_color("font_color").is_equal_approx(UiTheme.RED))
	await wait_seconds(ResourceChip.TICK_TIME + 0.07)
	assert_eq(wood.text, "15/100 +2")
	assert_true(wood.get_theme_color("font_color").is_equal_approx(UiTheme.TEXT))
	wood.update_stock(25.0, 2.0, 100.0, false, 1)
	assert_true(wood.get_theme_color("font_color").is_equal_approx(UiTheme.GREEN))
	wood.update_stock(25.0, 2.0, 100.0, true, 1)
	await wait_seconds(ResourceChip.TICK_TIME + 0.07)
	assert_eq(wood.text, "25 +2")
	wood.update_stock(80.0, 2.0, 100.0, true, 2)
	assert_eq(wood.text, "80 +2", "a different town snaps to its own stock")
	assert_true(wood.get_theme_color("font_color").is_equal_approx(UiTheme.TEXT))
	var gold: ResourceChip = _chip("gold")
	assert_gt(gold.get_theme_font_size("font_size"), wood.get_theme_font_size("font_size"))
	gold.update_stock(30.0, 0.0, INF, false, 2)
	gold.update_stock(28.0, 0.0, INF, false, 2)
	assert_gt(gold.scale.x, 1.0, "gold has its own pulse")


func test_purchase_reuses_a_bounded_pool() -> void:
	var hud := Control.new()
	add_child_autofree(hud)
	var gold := Label.new()
	gold.position = Vector2(450, 20)
	hud.add_child(gold)
	var source := Button.new()
	source.position = Vector2(100, 150)
	hud.add_child(source)
	var layer := PurchaseFeedback.new()
	layer.setup(hud, gold, func() -> void: pass)
	var before: int = Sfx.coins
	for i: int in 6:
		PurchaseFeedback.play(source, PurchaseFeedback.center(source))
	assert_eq(Sfx.coins, before + 6)
	assert_eq(layer.get_child_count(), PurchaseFeedback.MAX_COINS)
	var coin: TextureRect = layer.get_child(0)
	assert_true(coin.visible)
	assert_eq(coin.position + coin.pivot_offset, PurchaseFeedback.center(source))
	await wait_seconds(PurchaseFeedback.FLIGHT_TIME + 0.08)
	for item: TextureRect in layer.get_children():
		assert_false(item.visible, "finished sprites return to the pool")


func test_reduce_motion_keeps_sounds_and_trade_lock_without_tweens() -> void:
	Settings.reduce_motion = true
	var viewport: SubViewport = _viewport()
	var hud := Control.new()
	viewport.add_child(hud)
	var button := Button.new()
	hud.add_child(button)
	var before: int = Sfx.clicks
	button.pressed.emit()
	assert_eq(Sfx.clicks, before + 1)
	assert_eq(button.scale, Vector2.ONE)
	assert_false(button.has_meta(UiJuice.TWEEN_KEY))
	var wood: ResourceChip = _chip("wood")
	wood.update_stock(30.0, 0.0, 100.0, true, 1)
	wood.update_stock(20.0, 0.0, 100.0, true, 1)
	assert_eq(wood.text, "20 +0")
	assert_null(wood._tween)
	var layer := PurchaseFeedback.new()
	layer.setup(hud, wood, func() -> void: pass)
	var coins: int = Sfx.coins
	PurchaseFeedback.play(button, Vector2.ZERO)
	assert_eq(Sfx.coins, coins + 1)
	for item: TextureRect in layer.get_children():
		assert_false(item.visible)
	assert_false(layer.get_child(0).has_meta("flight"))

	var handled: Array[String] = []
	var card: TradeCardMotion = _card(viewport, handled, "card")
	assert_null(card._motion)
	assert_false(card.can_activate())
	card.button.pressed.emit()
	assert_true(handled.is_empty())
	await wait_seconds(TradeCardMotion.LOCK_TIME + 0.08)
	assert_true(card.can_activate())
	card.close(true)
	assert_true(card.is_queued_for_deletion())
	assert_null(card._motion)
	await wait_process_frames(2)
	assert_false(is_instance_valid(card))


func _viewport() -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(400, 250)
	add_child_autofree(viewport)
	return viewport


func _card(parent: Node, handled: Array[String], id: String) -> TradeCardMotion:
	var card := TradeCardMotion.new()
	card.custom_minimum_size = Vector2(180, 60)
	card.size = card.custom_minimum_size
	parent.add_child(card)
	card.button = Button.new()
	card.button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_child(card.button)
	card.button.pressed.connect(func() -> void:
		if card.can_activate():
			handled.append(id))
	card.dismiss_button = Button.new()
	card.dismiss_button.position = Vector2(145, 5)
	card.dismiss_button.size = Vector2(28, 28)
	card.button.add_child(card.dismiss_button)
	card.dismiss_button.pressed.connect(func() -> void:
		if card.can_activate():
			handled.append(id + " dismiss"))
	card.open()
	return card


func _chip(resource: String) -> ResourceChip:
	var icon := TextureRect.new()
	add_child_autofree(icon)
	var chip := ResourceChip.new()
	add_child_autofree(chip)
	chip.configure(resource, icon)
	return chip


func _click(viewport: SubViewport, spot: Vector2) -> void:
	_send_press(viewport, spot, true)
	_send_press(viewport, spot, false)


func _send_press(viewport: SubViewport, spot: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = spot
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	viewport.push_input(event, true)

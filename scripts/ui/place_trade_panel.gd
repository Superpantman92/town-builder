extends PanelContainer
## Right-side Place Trade panel (GDD section 7, docs section 15). Pick the
## resource to sell and an amount, then tick one or more resources (or gold)
## you accept in return and the amount wanted per lot. The Bank matchmaker can
## complete compatible offers between different owners automatically; takers
## can still take one lot or Take All from the strip.

signal closed

const MIN_HEIGHT := 430.0
const MAX_HEIGHT := 520.0
const ACCEPT_RESOURCES: Array[String] = ["wood", "stone", "iron", "grain", "gold"]

var _sub: Label
var _status: Label
var _summary: Label
var _deal: Label
var _block: Label
var _give_res: OptionButton
var _give_icon: TextureRect
var _give_spin: SpinBox
var _give_stock: Label
var _accept_checks: Dictionary = {}
var _accept_spins: Dictionary = {}
var _step_buttons: Dictionary = {}
var _place: Button
var _step: int = 1
var _level: int = 1
var _give_amount: int = 0
var _syncing: bool = false
var _status_timer: float = 0.0
var _refresh_timer: float = 0.0


func _ready() -> void:
	name = "PlaceTradePanel"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var sb := UiTheme.panel_box()
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.name = "Column"
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := Label.new()
	title.text = "Place Trade"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 18)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.name = "Close"
	UiTheme.set_button_icon(close, "close")
	close.tooltip_text = "Close (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(38, 32)
	close.pressed.connect(func() -> void:
		hide()
		closed.emit())
	head.add_child(close)
	_sub = Label.new()
	_sub.name = "Subtitle"
	_sub.add_theme_font_size_override("font_size", 11)
	_sub.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.75))
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_sub)
	var give_box: Dictionary = _give_box()
	col.add_child(give_box["panel"])
	_give_res = give_box["resource"]
	_give_icon = give_box["icon"]
	_give_spin = give_box["spin"]
	_give_stock = give_box["stock"]
	_give_res.item_selected.connect(func(_i: int) -> void: _on_give_changed())
	_give_spin.value_changed.connect(func(_v: float) -> void: _on_give_amount_changed())
	(give_box["minus"] as Button).pressed.connect(func() -> void: _bump(-1))
	(give_box["plus"] as Button).pressed.connect(func() -> void: _bump(1))
	col.add_child(_accepts_box())
	_summary = Label.new()
	_summary.name = "Summary"
	_summary.add_theme_font_size_override("font_size", 11)
	_summary.add_theme_color_override("font_color", UiTheme.GOLD)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_summary)
	_deal = Label.new()
	_deal.name = "MarketDeal"
	_deal.add_theme_font_size_override("font_size", 10)
	_deal.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.7))
	_deal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_deal)
	_block = Label.new()
	_block.name = "BlockReason"
	_block.add_theme_font_size_override("font_size", 11)
	_block.add_theme_color_override("font_color", UiTheme.RED)
	_block.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_block.visible = false
	col.add_child(_block)
	_place = Button.new()
	_place.name = "PlaceButton"
	_place.theme_type_variation = "GoldButton"
	_place.text = "Place Trade"
	_place.focus_mode = Control.FOCUS_NONE
	_place.custom_minimum_size.y = 34
	_place.add_theme_stylebox_override("normal", UiTheme.box(Color(UiTheme.GOLD, 0.18), UiTheme.GOLD, 1))
	_place.add_theme_stylebox_override("hover", UiTheme.box(Color(UiTheme.GOLD, 0.30), UiTheme.GOLD, 1))
	_place.add_theme_stylebox_override("pressed", UiTheme.box(Color(UiTheme.GOLD, 0.12), UiTheme.GOLD, 1))
	_place.add_theme_color_override("font_color", UiTheme.GOLD)
	_place.pressed.connect(_place_trade)
	col.add_child(_place)
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_size_override("font_size", 11)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	col.add_child(_status)
	get_viewport().size_changed.connect(fit)
	hide()


func _give_box() -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = "GiveBox"
	var sb := UiTheme.box(Color(0.055, 0.072, 0.098, 0.72), UiTheme.BORDER, 1)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	panel.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var label := Label.new()
	label.text = "I'll give"
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", UiTheme.GOLD)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(label)
	var stock := Label.new()
	stock.add_theme_font_size_override("font_size", 10)
	stock.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.6))
	head.add_child(stock)
	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 6)
	col.add_child(res_row)
	var res_icon := TextureRect.new()
	res_icon.custom_minimum_size = Vector2(20, 20)
	res_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	res_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	res_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	res_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_row.add_child(res_icon)
	var pick := OptionButton.new()
	pick.name = "Resource"
	pick.focus_mode = Control.FOCUS_NONE
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for r: String in TradeBoard.RESOURCES:
		pick.add_item(r.capitalize())
		pick.set_item_metadata(pick.item_count - 1, r)
	pick.select(0)
	res_row.add_child(pick)
	res_icon.texture = UiTheme.icon("wood")
	var amount := HBoxContainer.new()
	col.add_child(amount)
	var minus := Button.new()
	minus.name = "Minus"
	minus.text = "−"
	minus.focus_mode = Control.FOCUS_NONE
	minus.theme_type_variation = "BarButton"
	minus.custom_minimum_size = Vector2(30, 24)
	amount.add_child(minus)
	var spin := SpinBox.new()
	spin.name = "Amount"
	spin.min_value = 0
	spin.max_value = 100000
	spin.step = 1
	spin.custom_minimum_size = Vector2(90, 26)
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	amount.add_child(spin)
	var plus := Button.new()
	plus.name = "Plus"
	plus.text = "+"
	plus.focus_mode = Control.FOCUS_NONE
	plus.theme_type_variation = "BarButton"
	plus.custom_minimum_size = Vector2(30, 24)
	amount.add_child(plus)
	var step_row := HBoxContainer.new()
	col.add_child(step_row)
	var step_label := Label.new()
	step_label.text = "Step"
	step_label.add_theme_font_size_override("font_size", 10)
	step_label.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.6))
	step_row.add_child(step_label)
	for s: int in TradeBoard.all_steps():
		var b := Button.new()
		b.name = "Step%d" % s
		b.text = str(s)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = "BarButton"
		b.custom_minimum_size = Vector2(40, 22)
		b.add_theme_font_size_override("font_size", 10)
		b.pressed.connect(func() -> void: _set_step(s))
		step_row.add_child(b)
		_step_buttons[s] = b
	return {"panel": panel, "resource": pick, "icon": res_icon, "spin": spin, "stock": stock, "minus": minus, "plus": plus}


func _accepts_box() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "AcceptsBox"
	var sb := UiTheme.box(Color(0.055, 0.072, 0.098, 0.72), UiTheme.BORDER, 1)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	panel.add_child(col)
	var head := Label.new()
	head.text = "I accept (per lot)"
	head.add_theme_font_size_override("font_size", 12)
	head.add_theme_color_override("font_color", UiTheme.GOLD)
	col.add_child(head)
	for r: String in ACCEPT_RESOURCES:
		var row := HBoxContainer.new()
		row.name = "AcceptRow_" + r
		row.add_theme_constant_override("separation", 5)
		col.add_child(row)
		var check := CheckBox.new()
		check.name = "Accept_" + r
		check.focus_mode = Control.FOCUS_NONE
		check.button_pressed = r == "gold"
		check.toggled.connect(func(_on: bool) -> void: _update_preview())
		row.add_child(check)
		var ic := TextureRect.new()
		ic.texture = UiTheme.icon(r)
		ic.custom_minimum_size = Vector2(18, 18)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		var name_label := Label.new()
		name_label.text = r.capitalize()
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", 11)
		row.add_child(name_label)
		var spin := SpinBox.new()
		spin.name = "PerLot_" + r
		spin.min_value = 0
		spin.max_value = 100000
		spin.step = 1
		spin.value = 1 if r == "gold" else 0
		spin.custom_minimum_size = Vector2(76, 24)
		spin.value_changed.connect(func(_v: float) -> void: _update_preview())
		row.add_child(spin)
		_accept_checks[r] = check
		_accept_spins[r] = spin
	return panel


func fit() -> void:
	if not is_inside_tree():
		return
	var vp: Vector2 = get_viewport_rect().size
	var w: float = minf(UiTheme.TRADE_PANEL_W, vp.x - 24.0)
	var room: float = vp.y - UiTheme.TOP_BAR_H - UiTheme.PANEL_H - 16.0
	var h: float = clampf(room, MIN_HEIGHT, MAX_HEIGHT)
	if room < MIN_HEIGHT:
		h = minf(MAX_HEIGHT, vp.y - UiTheme.TOP_BAR_H - 16.0)
	offset_left = -w - 8.0
	offset_right = -8.0
	offset_top = UiTheme.TOP_BAR_H + 8.0
	offset_bottom = UiTheme.TOP_BAR_H + 8.0 + h


func open() -> void:
	fit()
	_sync_level(true)
	_ensure_default()
	show()
	refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0:
			_status.visible = false
	_refresh_timer += delta
	if _refresh_timer >= 0.5:
		_refresh_timer = 0.0
		_sync_level(false)
		_update_preview()


func refresh() -> void:
	_sync_level(false)
	_update_preview()


func _sync_level(reset_amount: bool) -> void:
	var level: int = Game.trader_level(Game.PLAYER_TOWN)
	_level = level
	if level < 1:
		_give_spin.max_value = 0
		_sub.text = "Build a Market to unlock trading."
		if not _syncing:
			_syncing = true
			_give_spin.set_value_no_signal(0)
			_syncing = false
		return
	var cap: int = TradeBoard.max_offer(level)
	_give_spin.max_value = cap
	if reset_amount or _give_amount > cap:
		_give_amount = mini(maxi(_give_amount, 1), cap)
	var unlocked: Array[int] = TradeBoard.steps(level)
	if not unlocked.has(_step):
		_step = unlocked[0]
	for s: int in _step_buttons:
		var b: Button = _step_buttons[s]
		var on: bool = unlocked.has(s)
		b.disabled = not on
		b.set_pressed_no_signal(on and s == _step)
	_sub.text = "Trader L%d · max %d · one or more accepted resources · no expiry · the Bank matches compatible offers." % [level, cap]
	_give_stock.text = "Stock %s" % _stock_text(_selected(_give_res))
	if _syncing:
		return
	_syncing = true
	_give_spin.set_value_no_signal(_give_amount)
	_syncing = false


func _ensure_default() -> void:
	if _give_amount <= 0:
		_give_amount = mini(TradeBoard.max_offer(_level), 5)
	_update_preview()


func _on_give_changed() -> void:
	if _syncing:
		return
	_give_icon.texture = UiTheme.icon(_selected(_give_res))
	_update_preview()


func _on_give_amount_changed() -> void:
	if _syncing:
		return
	_give_amount = int(_give_spin.value)
	_update_preview()


func _bump(sign: int) -> void:
	var cap: int = TradeBoard.max_offer(_level)
	_give_amount = clampi(_give_amount + sign * _step, 0, cap)
	_syncing = true
	_give_spin.set_value_no_signal(_give_amount)
	_syncing = false
	_update_preview()


func _set_step(step: int) -> void:
	if not TradeBoard.steps(_level).has(step):
		return
	_step = step
	for s: int in _step_buttons:
		(_step_buttons[s] as Button).set_pressed_no_signal(s == step)


func _selected(ob: OptionButton) -> String:
	var i: int = ob.selected
	if i < 0:
		i = 0
	return String(ob.get_item_metadata(i))


func _accepts() -> Array:
	var out: Array = []
	for r: String in ACCEPT_RESOURCES:
		if (_accept_checks[r] as CheckBox).button_pressed:
			out.append({"res": r, "per_lot": int((_accept_spins[r] as SpinBox).value)})
	return out


func _update_preview() -> void:
	var give: String = _selected(_give_res)
	var accepts: Array = _accepts()
	if Game.trader_level(Game.PLAYER_TOWN) < 1:
		_summary.text = "Build a Market to unlock the trade board."
		_place.disabled = true
		_place.tooltip_text = _summary.text
		_block.text = _summary.text
		_block.visible = true
		_deal.text = ""
		return
	var parts: PackedStringArray = []
	for a: Dictionary in accepts:
		parts.append("%s %s" % [Currency.amount_text(String(a["res"]), float(a["per_lot"])), "per lot"])
	_summary.text = "%s → %s · %d lots" % [
		Currency.amount_text(give, float(_give_amount)),
		", ".join(parts) if not parts.is_empty() else "nothing yet",
		_give_amount]
	var priced: String = give if give != "gold" else (String(accepts[0]["res"]) if not accepts.is_empty() else "")
	if priced != "" and priced != "gold":
		var value: float = Game.market.value(priced, float(_give_amount))
		var bonus: int = Currency.round_half_up(value * Market.seller_bonus_share(_level))
		_deal.text = "Market %s each · seller +%s if sold · taker bonus by buyer level" % [
			Game.market.price_text(priced), Currency.format(bonus)]
	else:
		_deal.text = ""
	var reason: String = Game.trade_board_block_multi_reason(Game.PLAYER_TOWN, give, float(_give_amount), accepts)
	_place.disabled = reason != ""
	_place.tooltip_text = reason if reason != "" else "Post the offer. The give side is held in escrow."
	_block.text = reason
	_block.visible = reason != ""


func _place_trade() -> void:
	var give: String = _selected(_give_res)
	var accepts: Array = _accepts()
	var reason: String = Game.trade_board_block_multi_reason(Game.PLAYER_TOWN, give, float(_give_amount), accepts)
	if reason != "":
		_say(reason, false)
		return
	var offer: Dictionary = Game.place_trade_offer_multi(Game.PLAYER_TOWN, give, float(_give_amount), accepts)
	if offer.is_empty():
		_say("Could not post that offer", false)
		return
	PurchaseFeedback.play(self, PurchaseFeedback.center(_place))
	_say("Posted %s for %s · %d lots" % [
		Currency.amount_text(give, float(offer["give_amount"])),
		_accepts_text(offer), int(offer["lots_total"])], true)
	refresh()


func _accepts_text(offer: Dictionary) -> String:
	var parts: PackedStringArray = []
	for a: Dictionary in TradeBoard.accepts_of(offer):
		parts.append("%s %s" % [Currency.amount_text(String(a["res"]), float(a["per_lot"])), "per lot"])
	return ", ".join(parts)


func _stock_text(resource: String) -> String:
	var t: Town = Game.player_town()
	if t == null:
		return "0"
	if resource == "gold":
		return Currency.format(Treasury.gold(t))
	return Currency.amount_text(resource, float(t.stock.get(resource, 0.0)))


func _say(text: String, ok: bool) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", UiTheme.GREEN if ok else UiTheme.RED)
	_status.visible = true
	_status_timer = 3.0

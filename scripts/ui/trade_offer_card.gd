class_name TradeOfferCard
extends TradeCardMotion
## A lot's terms from the player's perspective.

var _seller: Label
var _lots: Label
var _give: Label
var _get: Label
var _bonus: Label


func setup(offer: Dictionary, take: Callable, dismiss: Callable) -> void:
	name = "TradeCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	button = Button.new()
	button.name = "Offer%d" % int(offer["id"])
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var own: bool = String(offer["owner"]) == Game.PLAYER_TOWN
	var fill: Color = Color("#272219") if own else UiTheme.FILL
	button.add_theme_stylebox_override("normal", _face_box(fill))
	button.add_theme_stylebox_override("hover", _face_box(fill.lightened(0.07)))
	button.add_theme_stylebox_override("pressed", _face_box(UiTheme.PRESSED))
	button.add_theme_stylebox_override("disabled", _face_box(fill.darkened(0.25)))
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(button)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = UiTheme.GAP
	content.offset_right = -UiTheme.GAP
	content.offset_top = 5
	content.add_theme_constant_override("separation", 0)
	button.add_child(content)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", UiTheme.GAP)
	content.add_child(heading)
	_seller = _label(heading, UiTheme.SMALL_TEXT, UiTheme.TEXT)
	_seller.add_theme_font_override("font", UiTheme.semibold())
	_seller.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lots = _label(heading, UiTheme.CAPTION_TEXT, UiTheme.MUTED)
	_lots.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	dismiss_button = Button.new()
	dismiss_button.name = "Dismiss"
	dismiss_button.focus_mode = Control.FOCUS_NONE
	dismiss_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dismiss_button.theme_type_variation = "TextLink"
	dismiss_button.custom_minimum_size = Vector2(24, 22)
	UiTheme.set_button_icon(dismiss_button, "close", 10)
	heading.add_child(dismiss_button)
	_give = _label(content, UiTheme.CAPTION_TEXT, UiTheme.MUTED)
	_give.name = "Give"
	_get = _label(content, UiTheme.SMALL_TEXT, UiTheme.TEXT)
	_get.name = "Get"
	_bonus = _label(content, UiTheme.CAPTION_TEXT, UiTheme.GOLD_LIGHT)
	_bonus.name = "Bonus"
	button.pressed.connect(_activate.bind(take, button))
	dismiss_button.pressed.connect(_activate.bind(dismiss, dismiss_button))
	update_offer(offer)
	open()


func update_offer(offer: Dictionary) -> void:
	var owner: String = String(offer["owner"])
	var own: bool = owner == Game.PLAYER_TOWN
	var give: String = String(offer["give"])
	var want: String = String(offer["want"])
	var lots: int = int(offer["lots_left"])
	var seller: String = Game.owner_name(owner)
	var offered: String = _amount_text(give, float(offer["give_per_lot"]))
	var asked: String = _amount_text(want, float(offer["want_per_lot"]))
	var fee: int = TradeBoard.fee_silver(offer)
	var bonus: int = TradeBoard.bonus_silver(offer)
	_seller.text = "Your offer" if own else seller
	_lots.text = "%d lot%s" % [lots, "" if lots == 1 else "s"]
	_give.text = "Give " + (offered if own else asked)
	if not own and fee > 0:
		_give.text += " + %s fee" % ResourceChip.gold_text(fee)
	_get.text = "Get " + (asked if own else offered)
	_bonus.visible = own and bonus > 0
	_bonus.text = "Bonus +%s" % ResourceChip.gold_text(bonus) if _bonus.visible else ""
	custom_minimum_size.y = 76 if _bonus.visible else 60
	dismiss_button.tooltip_text = "Withdraw your offer" if own else "Hide this offer"

	var expiry: String = "Expires in %s" % Game.format_clock(ceilf(TradeBoard.expiry_left(offer, Game.clock)))
	if own:
		button.tooltip_text = "%s for %s (%d lots left)\n%s\nClick to withdraw the unsold lots." % [
			_amount_text(give, float(offer["give_amount"])), _amount_text(want, float(offer["want_amount"])), lots, expiry]
	else:
		var reason: String = TradeBoard.buy_block_reason(offer, Game.player_town(), Game.town(String(offer["town_id"])))
		button.disabled = reason != ""
		button.tooltip_text = "Buy one lot\n%s\n%s\n%d of %d lots left · %s L%d\n%s" % [
			_give.text, _get.text, lots, int(offer["lots_total"]), seller, int(offer["trader_level"]), expiry]
		if reason.begins_with("Not enough gold"):
			reason = "Not enough gold for this lot"
		button.tooltip_text = UiTheme.action_tooltip(reason, button.tooltip_text)


func _activate(action: Callable, source: Button) -> void:
	if can_activate() and not source.disabled:
		action.call()


static func _label(parent: Container, px: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label


static func _face_box(fill: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = UiTheme.box(fill)
	box.set_content_margin_all(0)
	return box


static func _amount_text(resource: String, amount: float) -> String:
	return ResourceChip.gold_text(amount) if resource == "gold" else Currency.amount_text(resource, amount)

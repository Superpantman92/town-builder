extends PanelContainer
## Issue #167: the advisor's tip card, bottom-left above the command panel.
## Shows the live grain warning (time-to-empty, one-click Buy grain / Stop
## selling grain) first, else one-time contextual tips from AdvisorTips
## (rate-limited, dismissible, off with Settings > Advisor tips).

## Game seconds a dismissed grain warning stays quiet.
const GRAIN_SNOOZE_S := 60.0
## Real seconds between checks.
const POLL_S := 1.0

var tips := AdvisorTips.new()
## Current card: {"kind": "grain" | "tip", ...} or {}.
var current: Dictionary = {}
var title: Label
var body: Label
var buy_button: Button
var keep_button: Button
var dismiss_button: Button
var _grain_snooze_until: float = -INF
var _poll_left: float = 0.0
var _style: StyleBoxFlat


func _ready() -> void:
	name = "AdvisorTipCard"
	add_to_group("advisor_tips")
	mouse_filter = Control.MOUSE_FILTER_STOP
	_style = UiTheme.box(Color(0.07, 0.07, 0.08, 0.92), UiTheme.FRAME, 1, 6)
	_style.content_margin_left = 10
	_style.content_margin_right = 10
	_style.content_margin_top = 6
	_style.content_margin_bottom = 8
	add_theme_stylebox_override("panel", _style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	title = Label.new()
	title.name = "Title"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 14)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	dismiss_button = Button.new()
	dismiss_button.name = "Dismiss"
	UiTheme.set_button_icon(dismiss_button, "close", 14)
	dismiss_button.tooltip_text = "Dismiss this tip"
	dismiss_button.focus_mode = Control.FOCUS_NONE
	dismiss_button.pressed.connect(dismiss)
	head.add_child(dismiss_button)
	body = Label.new()
	body.name = "Body"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 12)
	col.add_child(body)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	buy_button = Button.new()
	buy_button.name = "BuyGrain"
	buy_button.text = "Buy %d grain" % AdvisorTips.GRAIN_BUY
	buy_button.theme_type_variation = "GoldButton"
	buy_button.tooltip_text = "Buy grain from the cheapest seller on the Market (Bank fallback)"
	buy_button.focus_mode = Control.FOCUS_NONE
	buy_button.pressed.connect(buy_grain)
	row.add_child(buy_button)
	keep_button = Button.new()
	keep_button.name = "StopSellingGrain"
	keep_button.text = "Stop selling grain"
	keep_button.tooltip_text = "Raise your grain reserve so the Market stops selling your grain"
	keep_button.focus_mode = Control.FOCUS_NONE
	keep_button.pressed.connect(stop_selling_grain)
	row.add_child(keep_button)
	Game.match_started.connect(_on_match_started)
	hide()


func _exit_tree() -> void:
	if Game.match_started.is_connected(_on_match_started):
		Game.match_started.disconnect(_on_match_started)


func _on_match_started() -> void:
	tips.reset()
	_grain_snooze_until = -INF
	current = {}
	hide()


func _process(delta: float) -> void:
	_poll_left -= delta
	if _poll_left > 0.0:
		return
	_poll_left = POLL_S
	refresh()


## Picks what the card shows now. Returns the card shown ({} when hidden).
func refresh() -> Dictionary:
	if Game.match_over:
		current = {}
		hide()
		return current
	var w: Dictionary = tips.grain_warning(Game) if Game.clock >= _grain_snooze_until else {}
	if not w.is_empty():
		w["kind"] = "grain"
		_show(w)
		return current
	if current.get("kind", "") == "grain":
		current = {}
		hide()
	if not current.is_empty():
		return current
	if not Settings.tips:
		return current
	var tip: Dictionary = tips.next_tip(Game)
	if not tip.is_empty():
		tip["kind"] = "tip"
		_show(tip)
	return current


func _show(card: Dictionary) -> void:
	current = card
	var grain: bool = card["kind"] == "grain"
	title.text = String(card.get("title", "Advisor"))
	body.text = String(card.get("text", ""))
	title.add_theme_color_override("font_color", UiTheme.RED if grain else UiTheme.GOLD)
	_style.border_color = UiTheme.RED if grain else UiTheme.FRAME
	buy_button.visible = grain
	buy_button.disabled = grain and not bool(card.get("can_buy", false))
	keep_button.visible = grain and bool(card.get("selling", false))
	show()


func dismiss() -> void:
	if current.get("kind", "") == "grain":
		_grain_snooze_until = Game.clock + GRAIN_SNOOZE_S
	current = {}
	hide()


## One click: buys AdvisorTips.GRAIN_BUY grain at any price. Returns units bought.
func buy_grain() -> int:
	var t: Town = Game.player_town()
	if t == null:
		return 0
	var before: float = float(t.stock.get("grain", 0.0))
	Game.buy_resource(t.id, "grain", float(AdvisorTips.GRAIN_BUY))
	var got: int = roundi(float(t.stock.get("grain", 0.0)) - before)
	Game.log_event("Bought %d grain" % got if got > 0 else "Could not buy grain (no gold or no seller)")
	Game.resources_changed.emit(t.id)
	refresh()
	return got


## One click: keeps every grain unit off the Market (reserve = storage cap).
func stop_selling_grain() -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var ask: Dictionary = Game.ask_of(t.id, "grain")
	Game.set_ask(t.id, "grain", int(ask.get("ratio", 1)), int(Economy.cap(t, "grain")))
	Game.log_event("Your grain is no longer for sale")
	refresh()

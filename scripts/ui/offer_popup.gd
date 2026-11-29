extends PanelContainer
## Popup for trade offers AI towns send to the player (Accept / Decline).

var offer: Dictionary = {}
var _label: Label


func _ready() -> void:
	name = "OfferPopup"
	var col := VBoxContainer.new()
	add_child(col)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(380, 0)
	col.add_child(_label)
	var row := HBoxContainer.new()
	col.add_child(row)
	var yes := Button.new()
	yes.name = "Accept"
	yes.text = "Accept"
	yes.focus_mode = Control.FOCUS_NONE
	yes.pressed.connect(func() -> void:
		Game.accept_offer(offer)
		hide())
	row.add_child(yes)
	var no := Button.new()
	no.name = "Decline"
	no.text = "Decline"
	no.focus_mode = Control.FOCUS_NONE
	no.pressed.connect(hide)
	row.add_child(no)
	Game.trade_offered.connect(show_offer)
	hide()


func _exit_tree() -> void:
	if Game.trade_offered.is_connected(show_offer):
		Game.trade_offered.disconnect(show_offer)


func show_offer(o: Dictionary) -> void:
	if visible:
		return
	offer = o
	var t: Town = Game.town(o["from"])
	_label.text = "%s offers %d %s for %d %s." % [Game.owner_name(t.owner), int(o["give_amount"]), o["give"], int(o["want_amount"]), o["want"]]
	show()

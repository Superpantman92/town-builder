class_name BankControl
extends StaticBody3D
## Layer 2 follows the hall and blacksmith controls. Separate world-layer walls
## and counters block movement while these bodies give the camera ray a target.

enum Role { DOOR, COUNTER, PRICE_BOARD, BUY_BUTTON }

@export var role: Role = Role.DOOR
@export var good: StringName

@onready var _bank: BankOfLumbria = get_parent() as BankOfLumbria

var _feedback_timer: SceneTreeTimer
var _feedback_was_open: bool
var _feedback: String


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func can_interact(actor: Node) -> bool:
	return actor is Player and _bank.interactions_available() and (role != Role.DOOR or not _bank.is_open())


func prompt_text(actor: Node) -> String:
	if not can_interact(actor):
		return ""
	var feedback: String = _active_feedback()
	if not _bank.is_open():
		var status: String = "Closed" if feedback.is_empty() else feedback
		return "%s — opens on day %d" % [status, BankOfLumbria.OPENING_DAY]
	var player: Player = actor as Player
	match role:
		Role.COUNTER:
			if not player.is_carrying() and not feedback.is_empty():
				return feedback
			var rejection: String = _bank.sell_rejection(player)
			if not rejection.is_empty():
				return rejection
			var carried_good: StringName = BankOfLumbria.CARRIED_GOODS[player.carried]
			return "[Click / E] Sell %s (%d gold)" % [BankOfLumbria.GOOD_NAMES[carried_good],
				_bank.market.quote_sell(carried_good)]
		Role.PRICE_BOARD:
			return "[Click / E] Check the price board" if feedback.is_empty() else feedback
		Role.BUY_BUTTON:
			var quote: String = "Buy %s (%d gold)" % [BankOfLumbria.GOOD_NAMES[good],
				_bank.market.quote_buy(good)]
			var rejection: String = _bank.buy_rejection(player, good)
			return "[Click / E] " + quote if rejection.is_empty() else "%s · %s" % [quote, rejection]
	return ""


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	if not _bank.is_open():
		_show_feedback("Locked")
		return
	var player: Player = actor as Player
	match role:
		Role.COUNTER:
			var paid: int = _bank.sell(player)
			if paid > 0:
				_show_feedback("Sold for %d gold" % paid)
		Role.PRICE_BOARD:
			_show_feedback("Sell and buy prices are in gold")
		Role.BUY_BUTTON:
			_bank.buy(player, good)


func _active_feedback() -> String:
	if (_feedback_timer != null and _feedback_timer.time_left > 0.0
			and _bank.is_open() == _feedback_was_open):
		return _feedback
	return ""


func _show_feedback(message: String) -> void:
	_feedback = message
	_feedback_was_open = _bank.is_open()
	_feedback_timer = get_tree().create_timer(2.5, false)

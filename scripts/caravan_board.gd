class_name CaravanBoard
extends Node3D
## The hall's physical load controls and read-only quotes from the shared bank.

@onready var send_lever: CaravanControl = $SendLever
@onready var status: Label3D = $Status
@onready var _load: Label3D = $Load
@onready var _handle: Node3D = $SendLever/Handle
@onready var _quotes: Dictionary[StringName, Label3D] = {
	BankMarket.PLANKS: $PlankQuote,
	BankMarket.SLABS: $SlabQuote,
	BankMarket.INGOTS: $IngotQuote,
}

var run: CaravanRun
var _hub: HubEconomy
var _bank: BankOfLumbria
var _feedback: String


func bind(hub: HubEconomy, bank: BankOfLumbria, caravan: CaravanRun) -> void:
	_hub = hub
	_bank = bank
	run = caravan
	hub.board_changed.connect(_refresh.unbind(1))
	bank.prices_changed.connect(_on_prices_changed)
	run.changed.connect(_on_run_changed)
	run.returned.connect(_on_returned)
	_refresh()


func stage(good: StringName) -> void:
	if not is_available():
		return
	_feedback = run.stage(good)
	_refresh()


func clear_load() -> void:
	if not is_available():
		return
	_feedback = ""
	run.clear_load()
	_refresh()


func dispatch() -> void:
	if not is_available():
		return
	_feedback = run.dispatch(_bank.is_open())
	_refresh()


func dispatch_problem() -> String:
	return _send_message(run.dispatch_problem(_bank.is_open()))


func is_available() -> bool:
	return run != null and is_visible_in_tree()


func _send_message(problem: String) -> String:
	if problem == CaravanRun.BANK_CLOSED:
		return "Bank closed · opens day %d" % BankOfLumbria.OPENING_DAY
	return problem


func _on_run_changed() -> void:
	if run.leg != CaravanRun.Leg.IDLE:
		_feedback = ""
	_refresh()


func _on_returned(gold: int, unsold: int) -> void:
	if run.was_raided:
		_feedback = "Returned empty · raided"
	else:
		_feedback = "Returned %d unsold" % unsold if unsold > 0 else "Delivered %d gold" % gold


func _on_prices_changed() -> void:
	if _bank.is_open() and _feedback == CaravanRun.BANK_CLOSED:
		_feedback = ""
	_refresh()


func _refresh() -> void:
	for good: StringName in _quotes:
		var readout: Label3D = _quotes[good]
		var quote: String = "%d gold" % _bank.market.quote_sell(good) if _bank.is_open() else "Closed"
		readout.text = "%d  ·  %s" % [_hub.trade_stock(good), quote]
	_load.text = "Load  %d/%d" % [run.pending_units, run.cargo_cap]
	if run.pending_units > 0:
		_load.text += "  %s" % run.pending_good
	_handle.rotation.x = 0.35 if run.leg == CaravanRun.Leg.IDLE else -0.6
	if not _feedback.is_empty():
		status.text = _send_message(_feedback)
	elif run.leg == CaravanRun.Leg.OUTBOUND:
		status.text = "On the road to Lumbria"
	elif run.leg == CaravanRun.Leg.RETURNING:
		status.text = "Raided · returning empty" if run.was_raided else "Returning to town"
	elif not _bank.is_open():
		status.text = dispatch_problem()
	else:
		status.text = "Cart at the gate"

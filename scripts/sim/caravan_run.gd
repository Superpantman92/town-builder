class_name CaravanRun
extends RefCounted
## One staged load and one round trip. The view samples route_progress.

signal changed()
signal cargo_sold()
signal returned(gold: int, unsold: int)

enum Leg { IDLE, OUTBOUND, RETURNING }

const DEFAULT_CARGO_CAP: int = 10
const DEFAULT_LEG_SECONDS: float = 20.0
const CART_AWAY: String = "The cart is already out"
const BANK_CLOSED: String = "Bank closed"

var cargo_cap: int
var leg_seconds: float
var leg: Leg = Leg.IDLE
var pending_good: StringName
var pending_units: int = 0
var route_progress: float:
	get:
		var progress: float = _elapsed / leg_seconds
		return 1.0 - progress if leg == Leg.RETURNING else progress

var was_raided: bool = false
var caravan_vulnerable: bool:
	get: return leg != Leg.IDLE and not was_raided

var _hub: HubEconomy
var _market: BankMarket
var _elapsed: float = 0.0
var _cargo_good: StringName
var _cargo_units: int
var _return_gold: int


func _init(hub: HubEconomy, market: BankMarket, capacity: int = DEFAULT_CARGO_CAP,
		travel_seconds: float = DEFAULT_LEG_SECONDS) -> void:
	_hub = hub
	_market = market
	cargo_cap = maxi(1, capacity)
	leg_seconds = travel_seconds if is_finite(travel_seconds) and travel_seconds > 0.0 else DEFAULT_LEG_SECONDS


func stage_problem(good: StringName) -> String:
	if leg != Leg.IDLE:
		return CART_AWAY
	if pending_units > 0 and good != pending_good:
		return "Clear the load to switch goods"
	if pending_units >= cargo_cap:
		return "The cart load is full"
	if _hub.trade_stock(good) <= pending_units:
		return "Short hub stock"
	return ""


func stage(good: StringName) -> String:
	var problem: String = stage_problem(good)
	if not problem.is_empty():
		return problem
	pending_good = good
	pending_units += 1
	changed.emit()
	return ""


func clear_load() -> void:
	if pending_units == 0:
		return
	pending_good = &""
	pending_units = 0
	changed.emit()


func dispatch_problem(bank_open: bool) -> String:
	if leg != Leg.IDLE:
		return CART_AWAY
	if not bank_open:
		return BANK_CLOSED
	if pending_units == 0:
		return "The cart load is empty"
	if _hub.trade_stock(pending_good) < pending_units:
		return "Short hub stock"
	return ""


func dispatch(bank_open: bool) -> String:
	var problem: String = dispatch_problem(bank_open)
	if not problem.is_empty():
		return problem
	# Claim the cart before the stock debit notifies synchronous hub listeners.
	leg = Leg.OUTBOUND
	_cargo_good = pending_good
	_cargo_units = pending_units
	pending_good = &""
	pending_units = 0
	if not _hub.try_load_caravan(_cargo_good, _cargo_units):
		pending_good = _cargo_good
		pending_units = _cargo_units
		leg = Leg.IDLE
		return "Short hub stock"
	was_raided = false
	changed.emit()
	return ""


## The outbound cart reverses at its current position. A returning cart
## continues home after losing any unsold goods or sale proceeds.
func lose_cargo_to_raid() -> void:
	if not caravan_vulnerable:
		return
	was_raided = true
	_cargo_good = &""
	_cargo_units = 0
	_return_gold = 0
	if leg == Leg.OUTBOUND:
		_elapsed = leg_seconds - _elapsed
		leg = Leg.RETURNING
	changed.emit()


func advance(delta: float, bank_open: bool) -> void:
	if leg == Leg.IDLE or delta <= 0.0 or not is_finite(delta):
		return
	if leg == Leg.OUTBOUND:
		var time_to_bank: float = leg_seconds - _elapsed
		if delta < time_to_bank:
			_elapsed += delta
			return
		delta -= time_to_bank
		_arrive_at_bank(bank_open)
	if leg == Leg.RETURNING:
		_elapsed += delta
		if _elapsed >= leg_seconds:
			_arrive_at_town()


func _arrive_at_bank(bank_open: bool) -> void:
	leg = Leg.RETURNING
	_elapsed = 0.0
	# A closed bank or a market without room for the entire load sends the
	# goods home unsold. Otherwise each unit gets its own live sell quote.
	if bank_open and _market.can_sell(_cargo_good, _cargo_units):
		for unit: int in range(_cargo_units):
			_return_gold += _market.sell(_cargo_good)
		_cargo_units = 0
		cargo_sold.emit()
	changed.emit()


func _arrive_at_town() -> void:
	var gold: int = _return_gold
	var unsold: int = _cargo_units
	var good: StringName = _cargo_good
	_return_gold = 0
	_cargo_units = 0
	_cargo_good = &""
	_elapsed = 0.0
	leg = Leg.IDLE
	if unsold > 0:
		_hub.return_caravan_goods(good, unsold)
	else:
		_hub.add_gold(gold)
	returned.emit(gold, unsold)
	changed.emit()

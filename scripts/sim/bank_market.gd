class_name BankMarket
extends RefCounted
## Inventory and quotes for the Bank of Lumbria. The caller handles payment.

const PLANKS: StringName = &"planks"
const SLABS: StringName = &"slabs"
const INGOTS: StringName = &"ingots"
const STOCK_CAP: int = 200
const DRIFT_SECONDS: float = 8.0
const SPREAD: float = 0.10
const MIN_MID_MULTIPLIER: float = 0.4
const MAX_MID_MULTIPLIER: float = 2.5

class Good:
	var base_price: int
	var reference_stock: int
	var stock: int

	func _init(base: int, reference: int) -> void:
		base_price = base
		reference_stock = reference
		stock = reference

var _goods: Dictionary[StringName, Good] = {}
var _stock_cap: int
var _drift_seconds: float
var _spread: float
var _elapsed: float = 0.0


func _init(stock_cap: int = STOCK_CAP, drift_seconds: float = DRIFT_SECONDS,
		spread: float = SPREAD) -> void:
	_stock_cap = maxi(stock_cap, 1)
	_drift_seconds = drift_seconds if is_finite(drift_seconds) and drift_seconds > 0.0 else DRIFT_SECONDS
	_spread = clampf(spread, 0.0, 1.0)
	register_good(PLANKS, 10, 20)
	register_good(SLABS, 15, 20)
	register_good(INGOTS, 30, 20)


## Adds a future good at its reference stock without replacing existing inventory.
func register_good(id: StringName, base_price: int, reference_stock: int) -> bool:
	if id.is_empty() or _goods.has(id) or base_price <= 0 or reference_stock <= 0:
		return false
	_goods[id] = Good.new(base_price, mini(reference_stock, _stock_cap))
	return true


func stock_of(id: StringName) -> int:
	var good: Good = _goods.get(id)
	return good.stock if good != null else 0


func base_price_of(id: StringName) -> int:
	var good: Good = _goods.get(id)
	return good.base_price if good != null else 0


func quote_mid(id: StringName) -> float:
	var good: Good = _goods.get(id)
	if good == null:
		return 0.0
	var base: float = float(good.base_price)
	var mid: float = base * good.reference_stock / float(clampi(good.stock, 1, _stock_cap))
	return clampf(mid, base * MIN_MID_MULTIPLIER, base * MAX_MID_MULTIPLIER)


func quote_sell(id: StringName) -> int:
	if not _goods.has(id):
		return 0
	return maxi(1, floori(quote_mid(id) * (1.0 - _spread)))


func quote_buy(id: StringName) -> int:
	if not _goods.has(id):
		return 0
	return maxi(quote_sell(id) + 1, ceili(quote_mid(id) * (1.0 + _spread)))


func can_sell(id: StringName, amount: int = 1) -> bool:
	var good: Good = _goods.get(id)
	return good != null and amount > 0 and amount <= _stock_cap - good.stock


## A bulk sale uses the starting quote for every unit. Returns the gold owed,
## or zero if the whole order cannot fit in stock.
func sell(id: StringName, amount: int = 1) -> int:
	if not can_sell(id, amount):
		return 0
	var gold: int = quote_sell(id) * amount
	_goods[id].stock += amount
	return gold


## Removes inventory all-or-nothing after the caller checks the starting quote.
func buy(id: StringName, amount: int = 1) -> int:
	if amount <= 0 or stock_of(id) < amount:
		return 0
	_goods[id].stock -= amount
	return amount


## Returns whether stock changed. Unused drift ticks do not carry over.
func advance(delta: float) -> bool:
	if delta <= 0.0 or not is_finite(delta):
		return false
	_elapsed += delta
	if _elapsed < _drift_seconds:
		return false
	var steps: int = int(minf(floorf(_elapsed / _drift_seconds), float(_stock_cap)))
	_elapsed = fmod(_elapsed, _drift_seconds)
	var changed: bool = false
	for good: Good in _goods.values():
		var adjustment: int = clampi(good.reference_stock - good.stock, -steps, steps)
		good.stock += adjustment
		changed = changed or adjustment != 0
	return changed

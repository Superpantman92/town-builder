class_name Exchange
extends RefCounted
## The Lumbria Exchange (GDD section 7): buy / sell resources for gold.
## mid = base x scale / (stock / reference) ... expressed as
## mid = base x 20 / (stock / (reference / 20)), clamped 0.4-2.5x base, so
## at the reference stock mid = base. Buy = mid x (1 + spread/2), sell =
## mid x (1 - spread/2). Stock drifts back to the reference over time.
## Prototype: trades are instant with an extra 10% fee instead of walking
## merchants to the Exchange node.

## resource -> stock held by the Exchange.
var stock: Dictionary = {}


func _init() -> void:
	for r: String in base_prices():
		stock[r] = reference_stock()


static func base_prices() -> Dictionary:
	return Defs.trade("exchange_base")


static func reference_stock() -> float:
	return float(Defs.trade("exchange_reference_stock"))


## Mid price in gold per unit. `stock_units` is in units of reference / 20.
static func mid_price(resource: String, p_stock: float) -> float:
	var base: float = float(base_prices()[resource])
	var scale: float = float(Defs.trade("exchange_price_scale"))
	var units: float = maxf(p_stock / (reference_stock() / scale), 0.001)
	var mid: float = base * scale / units
	return clampf(mid, base * float(Defs.trade("exchange_clamp_min")), base * float(Defs.trade("exchange_clamp_max")))


func buy_price(resource: String) -> float:
	var fee: float = float(Defs.trade("exchange_instant_fee"))
	return mid_price(resource, float(stock[resource])) * (1.0 + float(Defs.trade("exchange_spread")) / 2.0) * (1.0 + fee)


func sell_price(resource: String) -> float:
	var fee: float = float(Defs.trade("exchange_instant_fee"))
	return mid_price(resource, float(stock[resource])) * (1.0 - float(Defs.trade("exchange_spread")) / 2.0) * (1.0 - fee)


## Town buys `amount` of `resource`. Returns false if it can't pay / store.
func buy(t: Town, resource: String, amount: float) -> bool:
	var cost: float = buy_price(resource) * amount
	if amount <= 0.0 or float(t.stock["gold"]) < cost or float(stock[resource]) < amount:
		return false
	t.stock["gold"] = float(t.stock["gold"]) - cost
	t.stock[resource] = minf(float(t.stock[resource]) + amount, Economy.cap(t, resource))
	stock[resource] = float(stock[resource]) - amount
	return true


func sell(t: Town, resource: String, amount: float) -> bool:
	if amount <= 0.0 or float(t.stock[resource]) < amount:
		return false
	var gain: float = sell_price(resource) * amount
	t.stock[resource] = float(t.stock[resource]) - amount
	t.stock["gold"] = float(t.stock["gold"]) + gain
	stock[resource] = float(stock[resource]) + amount
	return true


func drift(dt: float) -> void:
	var rate: float = float(Defs.trade("exchange_drift_per_min")) * dt / 60.0
	for r: String in stock:
		stock[r] = lerpf(float(stock[r]), reference_stock(), clampf(rate, 0.0, 1.0))

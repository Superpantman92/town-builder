class_name Exchange
extends RefCounted
## The Lumbria Exchange (GDD section 7): buy / sell resources for gold.
## mid = base x 20 / stock, with stock counted in lots of reference / 20
## (so mid = base at the reference stock), clamped 0.4-2.5x base. Buy = mid x (1 + spread/2), sell =
## mid x (1 - spread/2). Stock drifts back to the reference over time.
## Prototype: trades are instant; the 5% spread is the whole cost (no instant fee).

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


## Town buys `amount` of `resource`. Fills only what fits in the store and
## charges for that amount; returns false when nothing fits or it can't pay.
func buy(t: Town, resource: String, amount: float) -> bool:
	if resource == "gold" or amount <= 0.0 or float(stock.get(resource, 0.0)) <= 0.0:
		return false
	var cap: float = Economy.cap(t, resource)
	var room: float = INF if is_inf(cap) else maxf(0.0, cap - float(t.stock.get(resource, 0.0)))
	var filled: float = minf(amount, minf(room, float(stock[resource])))
	if filled <= 0.0:
		return false
	var cost: float = buy_price(resource) * filled
	if float(t.stock["gold"]) < cost:
		return false
	t.stock["gold"] = float(t.stock["gold"]) - cost
	t.stock[resource] = float(t.stock[resource]) + filled
	stock[resource] = float(stock[resource]) - filled
	return true


func sell(t: Town, resource: String, amount: float) -> bool:
	if resource == "gold" or amount <= 0.0 or float(t.stock[resource]) < amount:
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

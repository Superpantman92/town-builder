class_name Exchange
extends RefCounted
## The Lumbria Exchange (GDD section 7): buy / sell produced resources for the
## shared Market price in silver (docs/REDESIGN_ECONOMY_SLOTS.md section 11).
## Buy = mid x (1 + spread/2) rounded up; sell = mid x (1 - spread/2) rounded
## down, so the player always pays a little above and receives a little below
## the mid. Buying lifts the market price and selling lowers it.

var market: Market


func _init(p_market: Market = null) -> void:
	market = p_market if p_market != null else Market.new()


static func base_prices() -> Dictionary:
	# Produced resources at their market base, plus gold at its silver value
	# so trade-ratio fairness can compare a resource lot with a gold ask.
	var out: Dictionary = Market.base_prices().duplicate()
	out["gold"] = float(Market.silver_per_gold())
	return out


## Current market mid in silver per unit.
func mid_price(resource: String) -> float:
	return market.price(resource)


func buy_price(resource: String) -> float:
	return mid_price(resource) * (1.0 + Market.exchange_spread() / 2.0)


func sell_price(resource: String) -> float:
	return mid_price(resource) * (1.0 - Market.exchange_spread() / 2.0)


## Whole silver a buy costs: the displayed per-unit buy price rounds up, then
## scales with the amount.
func buy_cost(resource: String, amount: float) -> int:
	var unit: int = maxi(1, ceili(buy_price(resource) - 0.000001))
	return maxi(1, ceili(float(unit) * maxf(0.0, amount) - 0.000001))


## Whole silver a sell pays: the displayed per-unit sell price rounds down.
func sell_gain(resource: String, amount: float) -> int:
	var unit: int = maxi(0, int(floorf(sell_price(resource) + 0.000001)))
	return maxi(0, int(floorf(float(unit) * maxf(0.0, amount) + 0.000001)))


## Town buys `amount` of `resource`. Fills only what fits in the store and
## charges for that amount; returns false when nothing fits or it can't pay.
func buy(t: Town, resource: String, amount: float) -> bool:
	if resource == "gold" or amount <= 0.0 or not Market.base_prices().has(resource):
		return false
	var cap: float = Economy.cap(t, resource)
	var room: float = INF if is_inf(cap) else maxf(0.0, cap - float(t.stock.get(resource, 0.0)))
	var filled: float = minf(amount, room)
	if filled <= 0.0:
		return false
	var cost: int = buy_cost(resource, filled)
	if int(t.stock.get("gold", 0.0)) < cost:
		return false
	t.stock["gold"] = int(t.stock["gold"]) - cost
	t.stock[resource] = float(t.stock[resource]) + filled
	market.nudge(resource, filled, 1)
	return true


func sell(t: Town, resource: String, amount: float) -> bool:
	if resource == "gold" or amount <= 0.0 or not Market.base_prices().has(resource):
		return false
	if float(t.stock.get(resource, 0.0)) < amount:
		return false
	var gain: int = sell_gain(resource, amount)
	t.stock[resource] = float(t.stock[resource]) - amount
	t.stock["gold"] = int(t.stock.get("gold", 0)) + gain
	market.nudge(resource, amount, -1)
	return true


## Mean-reverts the shared market toward its base prices.
func drift(dt: float) -> void:
	market.tick(dt)

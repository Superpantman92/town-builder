class_name Bank
extends RefCounted
## The Bank fallback (docs/REDESIGN_ECONOMY_SLOTS.md section 16 D).
##
## The order book is the good market. The Bank is the always-open backstop:
## it BUYS any produced resource at a deliberately poor 1g per 8 units
## (floored), so selling is always possible even with no Market and no asks.
## When the book is empty and the buyer chooses "any price", the Bank also
## SELLS at 1.5g per unit (whole total rounded up). The old 45% / 130% price
## pair and the occasional discounted Bank offer are gone.

const RESOURCES: Array[String] = ["wood", "stone", "iron", "grain"]


static func config() -> Dictionary:
	return (Defs.econ("market") as Dictionary).get("bank", {}) as Dictionary


## Units the Bank pays 1g for: 8:1, worse than any player ask.
static func fallback_buy_ratio() -> int:
	return maxi(1, int(config().get("fallback_buy_ratio", 8)))


## Gold per unit the Bank charges when it SELLS the fallback (1.5g/unit).
static func fallback_sell_gold_per_unit() -> float:
	return maxf(0.0, float(config().get("fallback_sell_gold_per_unit", 1.5)))


## Whole gold the Bank pays for `amount` units: floor(amount / 8).
static func sell_gain(_resource: String, amount: float) -> int:
	var units: float = maxf(0.0, amount)
	return int(floorf(units / float(fallback_buy_ratio()) + 0.000001))


## Whole gold the Bank charges for `amount` units at its fallback ask: ceil.
static func buy_cost(_resource: String, amount: float) -> int:
	var units: float = maxf(0.0, amount)
	if units <= 0.0:
		return 0
	return maxi(1, int(ceili(units * fallback_sell_gold_per_unit() - 0.000001)))


## Free room for `resource`, or INF when the store is unbounded.
static func room(t: Town, resource: String) -> float:
	return OrderBook.room(t, resource)


## Reserve kept when listing or selling a surplus. Delegates to the order book
## so asks and one-click sales use exactly the same number.
static func surplus_reserve(t: Town, resource: String) -> float:
	return float(OrderBook.default_reserve(t, resource))


## Units above the surplus reserve.
static func surplus_amount(t: Town, resource: String) -> float:
	if t == null or not RESOURCES.has(resource):
		return 0.0
	return maxf(0.0, floorf(float(t.stock.get(resource, 0.0)) - surplus_reserve(t, resource)))


## Most the town can sell in one go: its whole stock.
static func max_sell(t: Town, resource: String) -> float:
	if t == null or not RESOURCES.has(resource):
		return 0.0
	return maxf(0.0, floorf(float(t.stock.get(resource, 0.0))))


## "" when the Bank will buy `amount` now, else a short reason. Selling needs
## no Market: the fallback is always open.
static func block_reason(t: Town, resource: String, amount: float) -> String:
	if t == null:
		return "No town"
	if not RESOURCES.has(resource):
		return "The Bank buys wood, stone, iron and grain"
	if amount <= 0.0:
		return "Choose an amount"
	if float(t.stock.get(resource, 0.0)) < amount:
		return "Not enough %s (need %d)" % [resource.capitalize(), ceili(amount)]
	return ""


## Sells `amount` to the Bank at 1g per 8 units (floored). No Market, no
## volume cap: liquidation is always possible.
static func sell(t: Town, resource: String, amount: float, _now: float = -1.0) -> bool:
	if block_reason(t, resource, amount) != "":
		return false
	var gain: int = sell_gain(resource, amount)
	t.stock[resource] = float(t.stock.get(resource, 0.0)) - amount
	Treasury.add(t, gain)
	return true

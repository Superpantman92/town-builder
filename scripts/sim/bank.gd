class_name Bank
extends RefCounted
## The town-centre Bank (docs/REDESIGN_ECONOMY_SLOTS.md section 13). It is
## unlocked by Market L1 and is the BUY side the Exchange has always had:
## the Bank stands ready to buy wood / stone / iron / grain at the market
## sell price (mid x (1 - spread / 2), floored to whole silver). It shares
## the Exchange's rolling volume cap and Market-level spread, so the Bank IS
## the Exchange sell side; Game.bank_sell delegates to Exchange.sell.

const RESOURCES: Array[String] = ["wood", "stone", "iron", "grain"]


static func unlocked(t: Town) -> bool:
	return t != null and t.level("market") >= 1


## Whole silver the Bank pays per unit of `resource` now ("standing BUY price").
static func price(resource: String, level: int) -> int:
	return Game.exchange.sell_gain(resource, 1.0, level)


static func price_text(resource: String, level: int) -> String:
	return Currency.format(price(resource, level))


## Silver the Bank pays for `amount` units at the current standing price.
static func gain(resource: String, amount: float, level: int) -> int:
	return Game.exchange.sell_gain(resource, amount, level)


## Most the town can sell in one go: its stock, bounded by the Exchange
## volume still left in the rolling minute.
static func max_sell(t: Town, resource: String, now: float = -1.0) -> float:
	if t == null or not RESOURCES.has(resource):
		return 0.0
	var stock: float = maxf(0.0, floorf(float(t.stock.get(resource, 0.0))))
	var at: float = Game.clock if now < 0.0 else now
	return floorf(minf(stock, t.exchange_volume_left(at)))


## "" when the Bank will buy `amount` now, else the same short reason the
## Exchange sell side uses ("Build a Market", "Exchange volume used (N/min)").
static func block_reason(t: Town, resource: String, amount: float, now: float = -1.0) -> String:
	if t == null:
		return "No town"
	if t.level("market") < 1:
		return "Build a Market"
	if not RESOURCES.has(resource):
		return "The Bank buys wood, stone, iron and grain"
	return Game.exchange.sell_block_reason(t, resource, amount, now)


## Sells to the Bank. Returns true when the goods moved and the silver was
## credited through Treasury (cap/auto-conversion applies).
static func sell(t: Town, resource: String, amount: float, now: float = -1.0) -> bool:
	if block_reason(t, resource, amount, now) != "":
		return false
	return Game.exchange.sell(t, resource, amount, now)

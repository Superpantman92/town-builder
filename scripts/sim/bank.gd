class_name Bank
extends RefCounted
## The town-centre Bank (docs/REDESIGN_ECONOMY_SLOTS.md sections 13 and 15).
## It is unlocked by Market L1 and is the BUY side the Exchange has always
## had: the Bank stands ready to buy wood / stone / iron / grain at a POOR
## rate, 45% of the shared market mid, paid in whole gold. It still counts
## against the Exchange's rolling volume cap, so it IS the cheap sell side.
## It also posts the occasional discounted resource offer (section 12 J).
##
## Per-unit prices are fractional gold for display; every actual payment is a
## whole-gold TOTAL: sell proceeds floor(total x 45%), purchases ceil(total x
## 130%).

const RESOURCES: Array[String] = ["wood", "stone", "iron", "grain"]


static func config() -> Dictionary:
	return (Defs.econ("market") as Dictionary).get("bank", {}) as Dictionary


static func offer_config() -> Dictionary:
	return (Defs.econ("market") as Dictionary).get("bank_offer", {}) as Dictionary


static func unlocked(t: Town) -> bool:
	return t != null and t.level("market") >= 1


## Gold per unit the Bank pays when it BUYS from you: 45% of the market mid.
## This is a display price; the payment is floored on the whole total.
static func sell_price(resource: String) -> float:
	var share: float = float(config().get("buy_share", 0.45))
	return maxf(0.0, Game.market.price(resource) * share)


## Alias of sell_price kept for old callers/tests.
static func price(resource: String) -> float:
	return sell_price(resource)


## Gold per unit one unit costs when the Bank SELLS to you: 130% of the market
## mid. The payment is ceiled on the whole total.
static func buy_price(resource: String) -> float:
	if not RESOURCES.has(resource):
		return 0.0
	var markup: float = float(config().get("buy_markup", 1.3))
	return maxf(0.0, Game.market.price(resource) * markup)


## Whole gold the Bank pays for `amount` units: floor(total x 45%).
static func sell_gain(resource: String, amount: float) -> int:
	var total: float = Game.market.price(resource) * maxf(0.0, amount)
	return maxi(0, int(floorf(total * float(config().get("buy_share", 0.45)) + 0.000001)))


## Whole gold a purchase of `amount` costs: ceil(total x 130%).
static func buy_cost(resource: String, amount: float) -> int:
	if not RESOURCES.has(resource):
		return 0
	var total: float = Game.market.price(resource) * maxf(0.0, amount) * float(config().get("buy_markup", 1.3))
	return maxi(1, int(ceili(total - 0.000001))) if amount > 0.0 else 0


static func price_text(resource: String) -> String:
	return Currency.format_price(sell_price(resource))


static func buy_price_text(resource: String) -> String:
	return Currency.format_price(buy_price(resource))


## Free room for `resource`, or INF when the store is unbounded.
static func room(t: Town, resource: String) -> float:
	if t == null:
		return 0.0
	var cap: float = Economy.cap(t, resource)
	if is_inf(cap):
		return INF
	return maxf(0.0, cap - float(t.stock.get(resource, 0.0)))


## Most units the town can buy right now: room, the Exchange volume left and
## what its treasury can pay for.
static func max_buy(t: Town, resource: String, now: float = -1.0) -> float:
	if t == null or not RESOURCES.has(resource):
		return 0.0
	var at: float = Game.clock if now < 0.0 else now
	var fit: float = floorf(minf(room(t, resource), t.exchange_volume_left(at)))
	if fit < 1.0:
		return 0.0
	var unit: float = buy_price(resource)
	if unit <= 0.0:
		return 0.0
	var affordable: float = floorf(float(Treasury.gold(t)) / unit)
	while affordable > 0.0 and buy_cost(resource, affordable) > Treasury.gold(t):
		affordable -= 1.0
	while affordable + 1.0 <= fit and buy_cost(resource, affordable + 1.0) <= Treasury.gold(t):
		affordable += 1.0
	return floorf(minf(fit, affordable))


## Whole gold the Bank pays for `amount` units at the current standing price.
static func gain(resource: String, amount: float) -> int:
	return sell_gain(resource, amount)


## Most the town can sell in one go: its stock, bounded by the Exchange
## volume still left in the rolling minute.
static func max_sell(t: Town, resource: String, now: float = -1.0) -> float:
	if t == null or not RESOURCES.has(resource):
		return 0.0
	var stock: float = maxf(0.0, floorf(float(t.stock.get(resource, 0.0))))
	var at: float = Game.clock if now < 0.0 else now
	return floorf(minf(stock, t.exchange_volume_left(at)))


## Reserve kept when selling a surplus: max(50, 25% of the storage cap).
## Grain also keeps at least two minutes of the town's current upkeep, so a
## one-click grain sale never starves the army.
static func surplus_reserve(t: Town, resource: String) -> float:
	if t == null:
		return 0.0
	var cfg: Dictionary = config()
	var reserve: float = float(cfg.get("surplus_reserve", 50.0))
	var cap: float = Economy.cap(t, resource)
	if not is_inf(cap):
		reserve = maxf(reserve, cap * float(cfg.get("surplus_cap_share", 0.25)))
	if resource == "grain":
		var minutes: float = float(cfg.get("grain_reserve_upkeep_minutes", 2.0))
		reserve = maxf(reserve, ceilf(Economy.upkeep(t) * minutes))
	return floorf(reserve)


## Units above the surplus reserve (before the Exchange volume cap).
static func surplus_amount(t: Town, resource: String) -> float:
	if t == null or not RESOURCES.has(resource):
		return 0.0
	return maxf(0.0, floorf(float(t.stock.get(resource, 0.0)) - surplus_reserve(t, resource)))


## "" when the Bank will buy `amount` now, else the same short reason the
## Exchange sell side uses ("Build a Market", "Exchange volume used (N/min)").
static func block_reason(t: Town, resource: String, amount: float, now: float = -1.0) -> String:
	if t == null:
		return "No town"
	if t.level("market") < 1:
		return "Build a Market"
	if not RESOURCES.has(resource):
		return "The Bank buys wood, stone, iron and grain"
	if amount <= 0.0:
		return "Choose an amount"
	if float(t.stock.get(resource, 0.0)) < amount:
		return "Not enough %s (need %d)" % [resource.capitalize(), ceili(amount)]
	var at: float = Game.clock if now < 0.0 else now
	if amount > t.exchange_volume_left(at) + 0.000001:
		return "Exchange volume used (%d/min)" % Market.exchange_volume_per_min(t.level("market"))
	return ""


## Sells to the Bank. Returns true when the goods moved and the whole-gold
## proceeds (floored) were credited through Treasury.
static func sell(t: Town, resource: String, amount: float, now: float = -1.0) -> bool:
	var at: float = Game.clock if now < 0.0 else now
	if block_reason(t, resource, amount, at) != "":
		return false
	var earned: int = sell_gain(resource, amount)
	if not t.spend_exchange_volume(amount, at):
		return false
	t.stock[resource] = float(t.stock[resource]) - amount
	Treasury.add(t, earned)
	Game.market.nudge(resource, amount, -1)
	return true


## "" when the town may buy `amount` of `resource` from the Bank now, else a
## short UI reason. The Bank only fills what fits in the store: like the old
## Exchange buy, a request larger than the room buys the room and charges for
## it, while an already-full store is blocked.
static func buy_block_reason(t: Town, resource: String, amount: float, now: float = -1.0) -> String:
	if t == null:
		return "No town"
	if t.level("market") < 1:
		return "Build a Market"
	if not RESOURCES.has(resource):
		return "Can't trade that"
	if amount <= 0.0:
		return "Choose an amount"
	if buy_price(resource) <= 0.0:
		return "No price for %s" % resource.capitalize()
	var room_now: float = room(t, resource)
	if room_now <= 0.0:
		return "Storage full for %s" % resource.capitalize()
	var filled: float = minf(amount, room_now)
	var cost: int = buy_cost(resource, filled)
	if not Treasury.can_pay(t, cost):
		return "Not enough money (need %s)" % Currency.format(cost)
	var at: float = Game.clock if now < 0.0 else now
	if filled > t.exchange_volume_left(at) + 0.000001:
		return "Exchange volume used (%d/min)" % Market.exchange_volume_per_min(t.level("market"))
	return ""


## Buys from the Bank at 130% of the market mid (whole-total ceil), paid
## through Treasury. Fills only the free room and shares the Exchange volume
## cap with the sell side.
static func buy(t: Town, resource: String, amount: float, now: float = -1.0) -> bool:
	var at: float = Game.clock if now < 0.0 else now
	if buy_block_reason(t, resource, amount, at) != "":
		return false
	var filled: float = minf(maxf(amount, 0.0), room(t, resource))
	if filled < 1.0:
		return false
	var cost: int = buy_cost(resource, filled)
	if not Treasury.pay(t, cost):
		return false
	if not t.spend_exchange_volume(filled, at):
		Treasury.add(t, cost)
		return false
	t.stock[resource] = float(t.stock.get(resource, 0.0)) + filled
	Game.market.nudge(resource, filled, 1)
	return true


# --- The occasional discounted offer (section 12 J) ------------------------

## Resource with the largest global stock relative to its base price, i.e. the
## lowest current price ratio. The Bank sells that surplus cheap.
static func offer_resource() -> String:
	var base: Dictionary = Market.base_prices()
	var best: String = "wood"
	var best_ratio: float = INF
	for r: String in RESOURCES:
		var b: float = maxf(float(base.get(r, 1.0)), 0.001)
		var ratio: float = Game.market.price(r) / b
		if ratio < best_ratio - 0.000001:
			best_ratio = ratio
			best = r
	return best


static func offer_ready(now: float = -1.0) -> bool:
	var cfg: Dictionary = offer_config()
	var at: float = Game.clock if now < 0.0 else now
	return at + 0.000001 >= float(cfg.get("first_at_s", 120.0))


## One discounted resource-for-gold offer, or {} when there is none.
## 20 units in 5-unit lots at 70% of the market mid; a town may take 10 units.
static func make_offer(id: int, now: float) -> Dictionary:
	var cfg: Dictionary = offer_config()
	var resource: String = offer_resource()
	var units: int = int(cfg.get("units", 20))
	var lot: int = maxi(1, int(cfg.get("lot_size", 5)))
	var lots: int = maxi(1, units / lot)
	var discount: float = float(cfg.get("discount", 0.7))
	var per_lot: int = maxi(1, Currency.round_half_up(Game.market.price(resource) * discount * float(lot)))
	return {
		"id": id,
		"owner": "bank",
		"town_id": "",
		"from": "",
		"bank": true,
		"give": resource,
		"want": "gold",
		"accepts": [{"res": "gold", "per_lot": per_lot}],
		"give_per_lot": lot,
		"want_per_lot": per_lot,
		"lot_size": lot,
		"give_amount": float(lot * lots),
		"want_amount": float(per_lot * lots),
		"ratio_g": 1,
		"ratio_w": 1,
		"lots_total": lots,
		"lots_left": lots,
		"per_player_cap": int(cfg.get("per_player_cap", 10)),
		"taken_by": {},
		"trader_level": 1,
		"created_at": now,
		"expiry_s": float(cfg.get("lifetime_s", 90.0)),
		"discount": discount,
	}


## Units of this bank offer `buyer` has already taken and may still take.
static func taken_by(offer: Dictionary, buyer: Town) -> int:
	if buyer == null:
		return 0
	return int((offer.get("taken_by", {}) as Dictionary).get(buyer.id, 0))


static func units_left_for(offer: Dictionary, buyer: Town) -> int:
	if buyer == null or not bool(offer.get("bank", false)):
		return 0
	var cap: int = int(offer.get("per_player_cap", 10))
	return maxi(0, cap - taken_by(offer, buyer))

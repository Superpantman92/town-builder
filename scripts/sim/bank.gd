class_name Bank
extends RefCounted
## The town-centre Bank (docs/REDESIGN_ECONOMY_SLOTS.md section 13). It is
## unlocked by Market L1 and is the BUY side the Exchange has always had:
## the Bank stands ready to buy wood / stone / iron / grain at a POOR rate,
## 45% of the shared market mid, paid in silver/gold coins. It still counts
## against the Exchange's rolling volume cap, so it IS the cheap sell side.
## It also posts the occasional discounted resource offer (section 12 J).

const RESOURCES: Array[String] = ["wood", "stone", "iron", "grain"]


static func config() -> Dictionary:
	return (Defs.econ("market") as Dictionary).get("bank", {}) as Dictionary


static func offer_config() -> Dictionary:
	return (Defs.econ("market") as Dictionary).get("bank_offer", {}) as Dictionary


static func unlocked(t: Town) -> bool:
	return t != null and t.level("market") >= 1


## Whole silver the Bank pays per unit of `resource` now. 45% of the market
## mid, floored: wood at 10s pays 4s, iron at 20s pays 9s.
static func price(resource: String, _level: int = 1) -> int:
	var share: float = float(config().get("buy_share", 0.45))
	return maxi(0, int(floorf(Game.market.price(resource) * share + 0.000001)))


static func price_text(resource: String, level: int = 1) -> String:
	return Currency.format(price(resource, level))


## Silver the Bank pays for `amount` units at the current standing price.
static func gain(resource: String, amount: float, level: int = 1) -> int:
	return maxi(0, int(floorf(float(price(resource, level)) * maxf(0.0, amount) + 0.000001)))


## Most the town can sell in one go: its stock, bounded by the Exchange
## volume still left in the rolling minute.
static func max_sell(t: Town, resource: String, now: float = -1.0) -> float:
	if t == null or not RESOURCES.has(resource):
		return 0.0
	var stock: float = maxf(0.0, floorf(float(t.stock.get(resource, 0.0))))
	var at: float = Game.clock if now < 0.0 else now
	return floorf(minf(stock, t.exchange_volume_left(at)))


## Reserve kept when selling a surplus: max(50, 25% of the storage cap).
static func surplus_reserve(t: Town, resource: String) -> float:
	if t == null:
		return 0.0
	var cfg: Dictionary = config()
	var reserve: float = float(cfg.get("surplus_reserve", 50.0))
	var cap: float = Economy.cap(t, resource)
	if not is_inf(cap):
		reserve = maxf(reserve, cap * float(cfg.get("surplus_cap_share", 0.25)))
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


## Sells to the Bank. Returns true when the goods moved and the silver was
## credited through Treasury (cap/auto-conversion applies).
static func sell(t: Town, resource: String, amount: float, now: float = -1.0) -> bool:
	var at: float = Game.clock if now < 0.0 else now
	if block_reason(t, resource, amount, at) != "":
		return false
	var earned: int = gain(resource, amount, t.level("market"))
	if not t.spend_exchange_volume(amount, at):
		return false
	t.stock[resource] = float(t.stock[resource]) - amount
	Treasury.add(t, earned)
	Game.market.nudge(resource, amount, -1)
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


## One discounted resource-for-silver offer, or {} when there is none.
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

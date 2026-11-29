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


## Spread by Market level: 5% / 3% / 1% at L1 / L2 / L3.
func buy_price(resource: String, level: int = 1) -> float:
	return mid_price(resource) * (1.0 + Market.exchange_spread_for(level) / 2.0)


func sell_price(resource: String, level: int = 1) -> float:
	return mid_price(resource) * (1.0 - Market.exchange_spread_for(level) / 2.0)


## Whole silver a buy costs: the displayed per-unit buy price rounds up, then
## scales with the amount.
func buy_cost(resource: String, amount: float, level: int = 1) -> int:
	var unit: int = maxi(1, ceili(buy_price(resource, level) - 0.000001))
	return maxi(1, ceili(float(unit) * maxf(0.0, amount) - 0.000001))


## Whole silver a sell pays: the displayed per-unit sell price rounds down.
func sell_gain(resource: String, amount: float, level: int = 1) -> int:
	var unit: int = maxi(0, int(floorf(sell_price(resource, level) + 0.000001)))
	return maxi(0, int(floorf(float(unit) * maxf(0.0, amount) + 0.000001)))


## Town buys `amount` of `resource`. Fills only what fits in the store and
## charges for that amount; returns false when nothing fits or it can't pay.
func buy(t: Town, resource: String, amount: float, now: float = -1.0) -> bool:
	var at: float = _now(now)
	if buy_block_reason(t, resource, amount, at) != "":
		return false
	var cap: float = Economy.cap(t, resource)
	var room: float = INF if is_inf(cap) else maxf(0.0, cap - float(t.stock.get(resource, 0.0)))
	var filled: float = minf(amount, room)
	var cost: int = buy_cost(resource, filled, t.level("market"))
	if not t.spend_exchange_volume(filled, at):
		return false
	t.stock["gold"] = int(t.stock["gold"]) - cost
	t.stock[resource] = float(t.stock[resource]) + filled
	market.nudge(resource, filled, 1)
	return true


## "" when the town may buy `amount` now, else a short UI reason. With no
## Market the Exchange is closed; volume is a rolling per-minute allowance.
func buy_block_reason(t: Town, resource: String, amount: float, now: float = -1.0) -> String:
	if t == null:
		return "No town"
	if t.level("market") < 1:
		return "Build a Market"
	if resource == "gold" or not Market.base_prices().has(resource):
		return "Can't trade that"
	if amount <= 0.0:
		return "Choose an amount"
	var cap: float = Economy.cap(t, resource)
	var room: float = INF if is_inf(cap) else maxf(0.0, cap - float(t.stock.get(resource, 0.0)))
	var filled: float = minf(amount, room)
	if filled <= 0.0:
		return "Storage full for %s" % resource.capitalize()
	var cost: int = buy_cost(resource, filled, t.level("market"))
	if int(t.stock.get("gold", 0.0)) < cost:
		return "Not enough gold (need %s)" % Currency.format(cost)
	if filled > t.exchange_volume_left(_now(now)) + 0.000001:
		return _volume_reason(t)
	return ""


func sell(t: Town, resource: String, amount: float, now: float = -1.0) -> bool:
	var at: float = _now(now)
	if sell_block_reason(t, resource, amount, at) != "":
		return false
	var gain: int = sell_gain(resource, amount, t.level("market"))
	if not t.spend_exchange_volume(amount, at):
		return false
	t.stock[resource] = float(t.stock[resource]) - amount
	t.stock["gold"] = int(t.stock.get("gold", 0)) + gain
	market.nudge(resource, amount, -1)
	return true


## "" when the town may sell `amount` now, else a short UI reason.
func sell_block_reason(t: Town, resource: String, amount: float, now: float = -1.0) -> String:
	if t == null:
		return "No town"
	if t.level("market") < 1:
		return "Build a Market"
	if resource == "gold" or not Market.base_prices().has(resource):
		return "Can't trade that"
	if amount <= 0.0:
		return "Choose an amount"
	if float(t.stock.get(resource, 0.0)) < amount:
		return "Not enough %s (need %d)" % [resource.capitalize(), ceili(amount)]
	if amount > t.exchange_volume_left(_now(now)) + 0.000001:
		return _volume_reason(t)
	return ""


# --- L3 Bulk Sell ----------------------------------------------------------

## "" when the town may bulk sell now. L3 only, one resource, up to 50 units,
## once per 60s, at the mid price (no spread).
func bulk_sell_block_reason(t: Town, resource: String, amount: float, now: float = -1.0) -> String:
	if t == null:
		return "No town"
	var cfg: Dictionary = Market.bulk_sell_config()
	if t.level("market") < int(cfg.get("level", 3)):
		return "Needs Market %d" % int(cfg.get("level", 3))
	if resource == "gold" or not Market.base_prices().has(resource):
		return "Can't trade that"
	if amount <= 0.0:
		return "Choose an amount"
	var max_amount: float = float(cfg.get("max_amount", 50))
	if amount > max_amount + 0.000001:
		return "Bulk Sell allows %d at once" % int(max_amount)
	if float(t.stock.get(resource, 0.0)) < amount:
		return "Not enough %s (need %d)" % [resource.capitalize(), ceili(amount)]
	var at: float = _now(now)
	var cooldown: float = float(cfg.get("cooldown_s", 60.0))
	if at - t.bulk_sell_at < cooldown - 0.000001:
		return "Bulk Sell ready in %s" % Game.format_clock(ceilf(cooldown - (at - t.bulk_sell_at)))
	if bool(cfg.get("count_volume", true)) and amount > t.exchange_volume_left(at) + 0.000001:
		return _volume_reason(t)
	return ""


## Sells `amount` at the market mid (no spread). Cooldown and volume checked.
func bulk_sell(t: Town, resource: String, amount: float, now: float = -1.0) -> bool:
	var at: float = _now(now)
	if bulk_sell_block_reason(t, resource, amount, at) != "":
		return false
	if bool(Market.bulk_sell_config().get("count_volume", true)) and not t.spend_exchange_volume(amount, at):
		return false
	var gain: int = Currency.round_half_up(mid_price(resource) * amount)
	t.stock[resource] = float(t.stock[resource]) - amount
	t.stock["gold"] = int(t.stock.get("gold", 0)) + gain
	t.bulk_sell_at = at
	market.nudge(resource, amount, -1)
	return true


func _volume_reason(t: Town) -> String:
	return "Exchange volume used (%d/min)" % Market.exchange_volume_per_min(t.level("market"))


func _now(now: float) -> float:
	return Game.clock if now < 0.0 else now


## Mean-reverts the shared market toward its base prices.
func drift(dt: float) -> void:
	market.tick(dt)

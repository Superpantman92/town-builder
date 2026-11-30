class_name Market
extends RefCounted
## Market-tier configuration (docs/REDESIGN_ECONOMY_SLOTS.md section 16).
##
## Market v3 prices are no longer a global nudged mid: the order book
## (`Game.order_book`) sets every rate from the cheapest standing ask. This
## class keeps the data-driven trader limits, the trade-bonus shares/caps and
## the legacy rolling-volume helpers the Town class still reads.

## Market-tier trade limits (data/economy.json -> market.trader).
static func config() -> Dictionary:
	return Defs.economy.get("market", {})


static func trader_config() -> Dictionary:
	return (config().get("trader", {}) as Dictionary)


## Exchange volume per game minute at Market level `level`, 0 without a Market.
## Market v3 does not charge a volume cap; this stays for old save/UI helpers.
static func exchange_volume_per_min(level: int) -> int:
	if level < 1:
		return 0
	var arr: Array = trader_config().get("exchange_volume_per_min_by_level", [0])
	return int(arr[clampi(level, 1, arr.size()) - 1])


static func exchange_volume_window() -> float:
	return maxf(1.0, float(trader_config().get("exchange_volume_window_s", 60.0)))


static func trade_rewards() -> Dictionary:
	return (config().get("trade_rewards", {}) as Dictionary)


## Seller share by Market level: 10% / 12% / 15%.
static func seller_bonus_share(level: int) -> float:
	if level < 1:
		return 0.0
	var arr: Array = trade_rewards().get("seller_bonus_by_level", [0.1, 0.12, 0.15])
	return float(arr[clampi(level, 1, arr.size()) - 1])


## Taker share by Market level: 5% / 6% / 8%.
static func taker_bonus_share(level: int) -> float:
	if level < 1:
		return 0.0
	var arr: Array = trade_rewards().get("taker_bonus_by_level", [0.05, 0.06, 0.08])
	return float(arr[clampi(level, 1, arr.size()) - 1])


## Rolling trade-bonus cap in whole gold for a Market level (4 / 8 / 15g).
static func trade_bonus_cap(level: int) -> int:
	if level < 1:
		return 0
	var arr: Array = trade_rewards().get("cap_gold_by_level", [4, 8, 15])
	return int(arr[clampi(level, 1, arr.size()) - 1])


static func trade_bonus_window() -> float:
	return maxf(1.0, float(trade_rewards().get("window_s", 60.0)))


## A trade worth at least this much always pays at least 1g of bonus.
static func min_bonus_value() -> float:
	return maxf(0.0, float(trade_rewards().get("min_bonus_value_g", 5.0)))

class_name Market
extends RefCounted
## One shared market price per produced resource, in silver per unit
## (docs/REDESIGN_ECONOMY_SLOTS.md section 11). Base prices, the clamp band,
## trade nudges and mean reversion all live in data/economy.json -> "market".
##
## Prices are floats internally so small trades can move them, then clamped to
## [base x clamp_min, base x clamp_max]. The top bar, trade board, fees and the
## Lumbria Exchange all read this one object (Game.market).

var prices: Dictionary = {}


func _init() -> void:
	reset()


func reset() -> void:
	prices.clear()
	for r: String in base_prices():
		prices[r] = base_price(r)


static func config() -> Dictionary:
	return Defs.economy.get("market", {})


## Market-tier trade limits (data/economy.json -> market.trader). Kept here with
## the Market rather than in the AI file so every tier value has one source.
static func trader_config() -> Dictionary:
	return (config().get("trader", {}) as Dictionary)


## Exchange volume per game minute at Market level `level`, 0 without a Market.
static func exchange_volume_per_min(level: int) -> int:
	if level < 1:
		return 0
	var arr: Array = trader_config().get("exchange_volume_per_min_by_level", [0])
	return int(arr[clampi(level, 1, arr.size()) - 1])


## Rolling window for the Exchange volume allowance, in game seconds.
static func exchange_volume_window() -> float:
	return maxf(1.0, float(trader_config().get("exchange_volume_window_s", 60.0)))


static func base_prices() -> Dictionary:
	return config().get("base_prices", {})


static func base_price(resource: String) -> float:
	return float(base_prices().get(resource, 0.0))


static func silver_per_gold() -> int:
	return maxi(1, int(config().get("silver_per_gold", 10)))


static func clamp_min() -> float:
	return maxf(0.01, float(config().get("clamp_min", 0.7)))


static func clamp_max() -> float:
	return maxf(clamp_min(), float(config().get("clamp_max", 1.5)))


static func trade_bonus_share() -> float:
	return maxf(0.0, float(config().get("trade_bonus_share", 0.1)))


static func trade_fee_share() -> float:
	return maxf(0.0, float(config().get("trade_fee_share", 0.05)))


static func exchange_spread() -> float:
	return clampf(float(config().get("exchange_spread", 0.05)), 0.0, 1.0)


## Current market mid in silver per unit.
func price(resource: String) -> float:
	if not prices.has(resource):
		prices[resource] = base_price(resource)
	return float(prices[resource])


## Market value of `amount` units in silver.
func value(resource: String, amount: float) -> float:
	return price(resource) * maxf(0.0, amount)


## The integer silver shown to the player (prices are never raw numbers in UI).
func price_text(resource: String) -> String:
	return Currency.format_amount(price(resource))


## A trade moved `units` of a produced resource. Buying (direction +1) lifts the
## price, selling (-1) lowers it. The step scales with the lot but is capped so
## one big lot cannot jump the whole band.
func nudge(resource: String, units: float, direction: int) -> void:
	if direction == 0 or units <= 0.0 or not base_prices().has(resource):
		return
	var cfg: Dictionary = config()
	var base: float = base_price(resource)
	var share: float = minf(float(cfg.get("max_nudge_per_trade", 0.04)),
		maxf(0.0, units * float(cfg.get("nudge_per_unit", 0.002))))
	var next: float = price(resource) + base * share * signf(float(direction))
	prices[resource] = clampf(next, base * clamp_min(), base * clamp_max())


## Slow mean reversion toward the base price. `dt` is game seconds.
func tick(dt: float) -> void:
	if dt <= 0.0:
		return
	var rate: float = clampf(float(config().get("mean_reversion_per_min", 0.1)) * dt / 60.0, 0.0, 1.0)
	for r: String in base_prices():
		var base: float = base_price(r)
		prices[r] = clampf(lerpf(price(r), base, rate), base * clamp_min(), base * clamp_max())

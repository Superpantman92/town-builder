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
## Price history for the L2 trend view: resource -> Array[{"t", "p"}].
var history: Dictionary = {}
## Game seconds accumulated by tick() (Market has no clock of its own).
var time: float = 0.0
var _history_clock: float = -1000.0


func _init() -> void:
	reset()


func reset() -> void:
	prices.clear()
	history.clear()
	time = 0.0
	_history_clock = -1000.0
	for r: String in base_prices():
		prices[r] = base_price(r)
		history[r] = [{"t": 0.0, "p": prices[r]}]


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


static func trade_rewards() -> Dictionary:
	return (config().get("trade_rewards", {}) as Dictionary)


## Seller / taker bonus share by Market level (L1..L3).
static func seller_bonus_share(level: int) -> float:
	if level < 1:
		return 0.0
	var arr: Array = trade_rewards().get("seller_bonus_by_level", [0.2, 0.25, 0.3])
	return float(arr[clampi(level, 1, arr.size()) - 1])


static func taker_bonus_share(level: int) -> float:
	if level < 1:
		return 0.0
	var arr: Array = trade_rewards().get("taker_bonus_by_level", [0.1, 0.13, 0.16])
	return float(arr[clampi(level, 1, arr.size()) - 1])


## Rolling trade-bonus cap in silver for a Market level (L1 40s, L2 80s, L3 150s).
static func trade_bonus_cap(level: int) -> int:
	if level < 1:
		return 0
	var arr: Array = trade_rewards().get("cap_silver_by_level", [40, 80, 150])
	return int(arr[clampi(level, 1, arr.size()) - 1])


static func trade_bonus_window() -> float:
	return maxf(1.0, float(trade_rewards().get("window_s", 60.0)))


## Exchange spread by Market level (L1 5%, L2 3%, L3 1%).
static func exchange_spread_for(level: int) -> float:
	var lv: int = maxi(level, 1)
	var arr: Array = config().get("exchange_spread_by_level", [0.05, 0.03, 0.01])
	return clampf(float(arr[clampi(lv, 1, arr.size()) - 1]), 0.0, 1.0)


## Fallback spread without a Market (the old 5%) for display helpers.
static func exchange_spread() -> float:
	return exchange_spread_for(1)


static func trend_window() -> float:
	return maxf(1.0, float(config().get("trend_window_s", 120.0)))


static func guild_config() -> Dictionary:
	return (config().get("guild", {}) as Dictionary)


static func bulk_sell_config() -> Dictionary:
	return (config().get("bulk_sell", {}) as Dictionary)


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
	_record(resource)


## Slow mean reversion toward the base price. `dt` is game seconds.
func tick(dt: float) -> void:
	if dt <= 0.0:
		return
	time += dt
	var rate: float = clampf(float(config().get("mean_reversion_per_min", 0.1)) * dt / 60.0, 0.0, 1.0)
	for r: String in base_prices():
		var base: float = base_price(r)
		prices[r] = clampf(lerpf(price(r), base, rate), base * clamp_min(), base * clamp_max())
	if time - _history_clock >= 5.0:
		_record_all()


## % change over the last `window` seconds (default 120). Positive = rising.
func trend(resource: String, window: float = -1.0) -> float:
	var span: float = trend_window() if window < 0.0 else maxf(window, 0.001)
	var rows: Array = history.get(resource, [])
	if rows.is_empty():
		return 0.0
	var cutoff: float = maxf(time - span, 0.0)
	var old: float = float(rows[0].get("p", 0.0))
	for row: Dictionary in rows:
		if float(row.get("t", 0.0)) >= cutoff:
			old = float(row.get("p", 0.0))
			break
	if old <= 0.000001:
		return 0.0
	return (price(resource) - old) / old * 100.0


func _record_all() -> void:
	_history_clock = time
	for r: String in base_prices():
		_record(r)
	_prune()


func _record(resource: String) -> void:
	if not base_prices().has(resource):
		return
	var rows: Array = history.get(resource, [])
	rows.append({"t": time, "p": price(resource)})
	history[resource] = rows
	_prune()


func _prune() -> void:
	var cutoff: float = time - maxf(trend_window(), 60.0) * 2.0
	for r: String in history:
		var rows: Array = history[r]
		while rows.size() > 2 and float(rows[0].get("t", 0.0)) < cutoff:
			rows.remove_at(0)

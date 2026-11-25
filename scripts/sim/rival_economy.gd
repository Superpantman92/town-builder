class_name RivalEconomy
extends RefCounted
## Session simulation. The caller advances production in seconds and closes each in-game day.

signal town_changed(town: RivalTown)
signal traded(town: RivalTown, good: StringName, amount: int, sold: bool)

const PERSONALITIES: Array[RivalTown.Personality] = [
	RivalTown.Personality.TIMBER, RivalTown.Personality.QUARRY, RivalTown.Personality.MINING,
	RivalTown.Personality.TIMBER, RivalTown.Personality.QUARRY, RivalTown.Personality.MINING,
]

var towns: Array[RivalTown] = []
var _settings: RivalEconomySettings
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _market: BankMarket
var _bank_is_open: Callable
var _trading_time: float = 0.0
var _next_trade_times: Array[float] = []


func _init(settings: RivalEconomySettings = null, trade_seed: int = 0) -> void:
	_settings = settings if settings != null else RivalEconomySettings.new()
	_rng.seed = trade_seed
	for site_index: int in range(1, LumbriaMap.TOWN_SITES.size()):
		towns.append(RivalTown.new(site_index, PERSONALITIES[site_index - 1], _settings))
		_next_trade_times.append(_roll_delay())


## Shares the bank's inventory and only spends time on trade visits while it is open.
func bind_market(market: BankMarket, bank_is_open: Callable) -> void:
	_market = market
	_bank_is_open = bank_is_open


func advance(delta: float, day_length: float = DayClock.DEFAULT_DAY_LENGTH) -> void:
	if delta <= 0.0 or not is_finite(delta) or day_length <= 0.0 or not is_finite(day_length):
		return
	if _market == null or not _bank_is_open.call():
		_produce(delta / day_length)
		return

	# Advance to each visit before trading so large steps use the stock that
	# would have been on hand at the same instant during ordinary ticks.
	var end_time: float = _trading_time + delta
	var next_site: int = _next_trade_site()
	while _next_trade_times[next_site] <= end_time:
		var visit_time: float = _next_trade_times[next_site]
		_produce((visit_time - _trading_time) / day_length)
		_trading_time = visit_time
		_next_trade_times[next_site] = visit_time + _roll_delay()
		_trade(towns[next_site])
		next_site = _next_trade_site()
	_produce((end_time - _trading_time) / day_length)
	_trading_time = end_time


func _produce(day_fraction: float) -> void:
	for town: RivalTown in towns:
		town.produce(day_fraction)


func finish_day() -> void:
	for town: RivalTown in towns:
		if town.finish_day(_settings):
			town_changed.emit(town)


func _roll_delay() -> float:
	var minimum: float = maxf(0.1, _settings.min_trade_delay)
	return _rng.randf_range(minimum, maxf(minimum, _settings.max_trade_delay))


func _next_trade_site() -> int:
	var first: int = 0
	for index: int in range(1, _next_trade_times.size()):
		if _next_trade_times[index] < _next_trade_times[first]:
			first = index
	return first


func _trade(town: RivalTown) -> void:
	var batch_limit: int = clampi(_settings.max_trade_batch, 1, 5)
	_sell_surplus(town, batch_limit)
	_buy_shortage(town, batch_limit)


func _sell_surplus(town: RivalTown, batch_limit: int) -> void:
	var good: StringName = town.main_good
	var amount: int = mini(batch_limit, town.stock[good] - maxi(0, _settings.main_good_reserve))
	if not _market.can_sell(good, amount):
		return
	if _market.quote_sell(good) < _market.base_price_of(good) * _settings.min_sell_price_ratio:
		return
	town.gold += _market.sell(good, amount)
	town.stock[good] -= amount
	traded.emit(town, good, amount, true)


func _buy_shortage(town: RivalTown, batch_limit: int) -> void:
	for good: StringName in RivalTown.GOODS:
		var shortage: int = _settings.other_good_target - town.stock[good]
		if good == town.main_good or shortage <= 0:
			continue
		var price: int = _market.quote_buy(good)
		if price <= 0 or price > _market.base_price_of(good) * _settings.max_buy_price_ratio:
			continue
		@warning_ignore("integer_division")
		var affordable: int = town.gold / price
		var amount: int = mini(mini(shortage, batch_limit), mini(affordable, _market.stock_of(good)))
		if amount <= 0:
			continue
		var bought: int = _market.buy(good, amount)
		town.gold -= bought * price
		town.stock[good] += bought
		traded.emit(town, good, bought, false)
		return

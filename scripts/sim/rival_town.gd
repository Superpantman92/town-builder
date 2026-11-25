class_name RivalTown
extends RefCounted
## One site's treasury, goods, and population. Its first day starts with no goods or gold.

signal changed(town: RivalTown)

enum Personality { TIMBER, QUARRY, MINING }

const GOODS: Array[StringName] = [BankMarket.PLANKS, BankMarket.SLABS, BankMarket.INGOTS]

var site_index: int
var name: String
var personality: Personality
var main_good: StringName
var gold: int = 0
var stock: Dictionary[StringName, int] = {
	BankMarket.PLANKS: 0, BankMarket.SLABS: 0, BankMarket.INGOTS: 0,
}
var population: int
var mood: String = "Steady"

var _weights: Vector3
var _fractional_stock: Array[float] = [0.0, 0.0, 0.0]
var _last_daily_gold: int = 0


func _init(index: int, town_personality: Personality, settings: RivalEconomySettings) -> void:
	site_index = index
	name = LumbriaMap.TOWN_SITES[index]["name"]
	personality = town_personality
	population = clampi(settings.starting_population, 1, settings.population_cap)
	match personality:
		Personality.TIMBER:
			main_good = BankMarket.PLANKS
			_weights = settings.timber_weights
		Personality.QUARRY:
			main_good = BankMarket.SLABS
			_weights = settings.quarry_weights
		Personality.MINING:
			main_good = BankMarket.INGOTS
			_weights = settings.mining_weights


func produce(day_fraction: float) -> void:
	for index: int in GOODS.size():
		var total: float = _fractional_stock[index] + population * maxf(0.0, _weights[index]) * day_fraction
		# A whole unit can land just below an integer after many small ticks.
		var units: int = floori(total + 0.000000001)
		_fractional_stock[index] = maxf(0.0, total - units)
		stock[GOODS[index]] += units


## Compares closing gold with the previous day's balance and reports visible changes.
func finish_day(settings: RivalEconomySettings) -> void:
	var grew: bool = population < settings.population_cap and gold >= settings.growth_gold_per_resident * population
	if grew:
		population += 1

	var previous_mood: String = mood
	if gold > _last_daily_gold:
		mood = "Thriving"
	elif gold < _last_daily_gold:
		mood = "Struggling"
	else:
		mood = "Steady"
	_last_daily_gold = gold
	if grew or mood != previous_mood:
		changed.emit(self)

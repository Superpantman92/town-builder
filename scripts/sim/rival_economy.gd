class_name RivalEconomy
extends RefCounted
## Session simulation. The caller advances production in seconds and closes each in-game day.

signal town_changed(town: RivalTown)

const PERSONALITIES: Array[RivalTown.Personality] = [
	RivalTown.Personality.TIMBER, RivalTown.Personality.QUARRY, RivalTown.Personality.MINING,
	RivalTown.Personality.TIMBER, RivalTown.Personality.QUARRY, RivalTown.Personality.MINING,
]

var towns: Array[RivalTown] = []
var _settings: RivalEconomySettings


func _init(settings: RivalEconomySettings = null) -> void:
	_settings = settings if settings != null else RivalEconomySettings.new()
	for site_index: int in range(1, LumbriaMap.TOWN_SITES.size()):
		towns.append(RivalTown.new(site_index, PERSONALITIES[site_index - 1], _settings))


func advance(delta: float, day_length: float = 300.0) -> void:
	if delta <= 0.0 or not is_finite(delta) or day_length <= 0.0 or not is_finite(day_length):
		return
	var day_fraction: float = delta / day_length
	for town: RivalTown in towns:
		town.produce(day_fraction)


func finish_day() -> void:
	for town: RivalTown in towns:
		if town.finish_day(_settings):
			town_changed.emit(town)

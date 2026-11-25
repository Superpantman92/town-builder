class_name RivalEconomySettings
extends Resource
## Tunable rival economy rules shared by the six sites in a session.

@export_group("Population")
## Population at the start of day 1.
@export_range(1, 16, 1, "or_greater") var starting_population: int = 4
## Each town can gain one resident at the end of a day, up to this cap.
@export_range(1, 16, 1, "or_greater") var population_cap: int = 16
## Growth requires this much gold per current resident. Growth spends no gold.
@export_range(0, 100, 1, "or_greater") var growth_gold_per_resident: int = 40

@export_group("Production")
## Goods per resident per day, ordered as planks, slabs, and ingots.
@export var timber_weights: Vector3 = Vector3(5.0, 0.25, 0.25)
## Goods per resident per day, ordered as planks, slabs, and ingots.
@export var quarry_weights: Vector3 = Vector3(0.25, 4.0, 0.25)
## Goods per resident per day, ordered as planks, slabs, and ingots.
@export var mining_weights: Vector3 = Vector3(0.25, 0.25, 3.0)

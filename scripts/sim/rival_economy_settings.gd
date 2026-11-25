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

@export_group("Trading")
## Each site rolls a new delay in this range after every visit, in seconds.
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var min_trade_delay: float = 20.0
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var max_trade_delay: float = 40.0
## Keep this many units of the main good and sell only the surplus.
@export_range(0, 20, 1, "or_greater") var main_good_reserve: int = 2
## Buy other goods when their stock falls below this target.
@export_range(0, 20, 1, "or_greater") var other_good_target: int = 2
## An order is at least one whole unit and at most this many.
@export_range(1, 5) var max_trade_batch: int = 5
## Require at least this fraction of the base price to sell.
@export_range(0.0, 2.5, 0.01) var min_sell_price_ratio: float = 0.8
## Pay at most this fraction of the base price to buy.
@export_range(0.0, 3.0, 0.01) var max_buy_price_ratio: float = 1.2

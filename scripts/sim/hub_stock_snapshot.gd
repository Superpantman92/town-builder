class_name HubStockSnapshot
extends RefCounted
## A point-in-time view for the stock board.

class ResourceSlot:
	extends RefCounted

	var value: int = 0
	var unlocked: bool = false


class WeaponsSlot:
	extends RefCounted

	var swords: int = 0
	var bows: int = 0
	var value: int:
		get:
			return swords + bows
	var unlocked: bool = false


## Spendable planks at the hub. `planks.unlocked` turns on with the first deposit.
var planks: ResourceSlot = ResourceSlot.new()
var stone: int
## The lumber yard's raw-log input pile.
var pile_wood: int
var pile_capacity: int
var pile_full: bool:
	get:
		return pile_wood >= pile_capacity
## The lumber yard's plank output rack (not spendable).
var yard_planks: int = 0
var yard_output_capacity: int = HubEconomy.DEFAULT_OUTPUT_CAPACITY
var output_full: bool = false
var has_yard: bool = true
var sawyer_assigned: bool = false
var worker_count: int
var worker_cap: int
var worker_display: String:
	get:
		return "%d/%d" % [worker_count, worker_cap]
var autopilot: bool
## Stonemasons (#49): their own roster and cap, never lumber slots.
var mason_count: int = 0
var mason_cap: int = HubEconomy.MAX_MASONS
var mason_display: String:
	get:
		return "%d/%d" % [mason_count, mason_cap]
## Spendable slabs at the hub. `slabs.unlocked` turns on with the first deposit.
var slabs: ResourceSlot = ResourceSlot.new()
var has_masonhouse: bool = false
## The masonhouse's raw-stone input pile and slab output rack (neither spendable).
var mason_input: int = 0
var mason_input_capacity: int = HubEconomy.DEFAULT_MASON_CAPACITY
var mason_input_full: bool = false
var mason_output: int = 0
var mason_output_capacity: int = HubEconomy.DEFAULT_MASON_CAPACITY
var mason_output_full: bool = false
var cutter_assigned: bool = false
var iron: ResourceSlot = ResourceSlot.new()
var tools: ResourceSlot = ResourceSlot.new()
var weapons: WeaponsSlot = WeaponsSlot.new()
var gold: ResourceSlot = ResourceSlot.new()
var tax_pot: int


func _init(
	spendable_planks: int, spendable_stone: int, count: int, cap: int, autopilot_enabled: bool,
	treasury_gold: int, uncollected_tax: int, staged_wood: int, storage_capacity: int
) -> void:
	planks.value = spendable_planks
	planks.unlocked = spendable_planks > 0
	stone = spendable_stone
	pile_wood = staged_wood
	pile_capacity = storage_capacity
	worker_count = count
	worker_cap = cap
	autopilot = autopilot_enabled
	gold.value = treasury_gold
	gold.unlocked = treasury_gold > 0
	tax_pot = uncollected_tax

class_name HubStockSnapshot
extends RefCounted
## A point-in-time view for the stock board.

class ResourceSlot:
	extends RefCounted

	var value: int = 0
	var unlocked: bool = false


var wood: int
var stone: int
var pile_wood: int
var pile_capacity: int
var pile_full: bool:
	get:
		return pile_wood >= pile_capacity
var worker_count: int
var worker_cap: int
var worker_display: String:
	get:
		return "%d/%d" % [worker_count, worker_cap]
var autopilot: bool
var iron: ResourceSlot = ResourceSlot.new()
var gold: ResourceSlot = ResourceSlot.new()
var food: ResourceSlot = ResourceSlot.new()
var tax_pot: int


func _init(
	spendable_wood: int, spendable_stone: int, count: int, cap: int, autopilot_enabled: bool,
	treasury_gold: int, uncollected_tax: int, staged_wood: int, storage_capacity: int
) -> void:
	wood = spendable_wood
	stone = spendable_stone
	pile_wood = staged_wood
	pile_capacity = storage_capacity
	worker_count = count
	worker_cap = cap
	autopilot = autopilot_enabled
	gold.value = treasury_gold
	gold.unlocked = treasury_gold > 0
	tax_pot = uncollected_tax

class_name HubStockSnapshot
extends RefCounted
## A point-in-time view for the stock board.

class ResourceSlot:
	extends RefCounted

	var value: int = 0
	var unlocked: bool = false


var wood: int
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
	spendable_wood: int, count: int, cap: int, autopilot_enabled: bool,
	treasury_gold: int = 0, uncollected_tax: int = 0
) -> void:
	wood = spendable_wood
	worker_count = count
	worker_cap = cap
	autopilot = autopilot_enabled
	gold.value = treasury_gold
	gold.unlocked = treasury_gold > 0
	tax_pot = uncollected_tax

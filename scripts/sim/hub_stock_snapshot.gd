class_name HubStockSnapshot
extends RefCounted
## A point-in-time view for the stock board.

class ResourceSlot:
	extends RefCounted

	var value: int = 0
	var unlocked: bool = false


var wood: int
var stone: int
var worker_count: int
var worker_cap: int
var worker_display: String:
	get:
		return "%d/%d" % [worker_count, worker_cap]
var autopilot: bool
var iron: ResourceSlot = ResourceSlot.new()
var gold: ResourceSlot = ResourceSlot.new()
var food: ResourceSlot = ResourceSlot.new()


func _init(
	spendable_wood: int, spendable_stone: int, count: int, cap: int, autopilot_enabled: bool
) -> void:
	wood = spendable_wood
	stone = spendable_stone
	worker_count = count
	worker_cap = cap
	autopilot = autopilot_enabled

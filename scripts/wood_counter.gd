class_name WoodCounter
extends Label
## A plain on-screen spendable planks total that follows the town sim.

@export var town: Town


func _ready() -> void:
	show_total(0)
	if town != null:
		town.planks_changed.connect(show_total)
		show_total(town.sim.hub_planks)


func show_total(total: int) -> void:
	text = "Planks: %d" % total

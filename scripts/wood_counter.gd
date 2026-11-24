class_name WoodCounter
extends Label
## A plain on-screen wood total that follows the town sim.

@export var town: Town


func _ready() -> void:
	show_total(0)
	if town != null:
		town.wood_changed.connect(show_total)
		show_total(town.sim.stock.wood)


func show_total(total: int) -> void:
	text = "Wood: %d" % total

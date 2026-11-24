class_name TownStock
extends RefCounted
## Session-only town resource totals. Presentation listens to `wood_changed`.

signal wood_changed(total: int)

var wood: int = 0


func add_wood(amount: int) -> void:
	if amount <= 0:
		return
	wood += amount
	wood_changed.emit(wood)

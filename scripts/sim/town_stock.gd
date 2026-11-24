class_name TownStock
extends RefCounted
## Session-only town resource totals.

signal wood_changed(total: int)

var wood: int = 0
var gold: int = 0


func add_gold(amount: int) -> void:
	gold += maxi(amount, 0)


func add_wood(amount: int) -> void:
	if amount <= 0:
		return
	wood += amount
	wood_changed.emit(wood)


## Removes up to `amount` wood, clamped to what is in stock. Returns how much
## was actually taken so callers know whether the pile had anything to give.
func try_take_wood(amount: int) -> int:
	if amount <= 0:
		return 0
	var taken: int = clampi(amount, 0, wood)
	if taken > 0:
		wood -= taken
		wood_changed.emit(wood)
	return taken

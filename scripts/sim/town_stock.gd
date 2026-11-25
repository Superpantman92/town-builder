class_name TownStock
extends RefCounted
## Session-only town resource totals.

signal wood_changed(total: int)
signal stone_changed(total: int)
signal iron_changed(total: int)
## Processed materials: planks from the lumber yard, slabs from later buildings.
signal materials_changed()

var wood: int = 0
var stone: int = 0
var iron: int = 0
var gold: int = 0
var planks: int = 0
var slabs: int = 0
var tools: int = 0
var weapons: Dictionary[WeaponType.Kind, int] = {
	WeaponType.Kind.SWORD: 0,
	WeaponType.Kind.BOW: 0,
}


func add_gold(amount: int) -> void:
	gold += maxi(amount, 0)


## Spends the full amount or leaves the balance unchanged.
func try_take_gold(amount: int) -> bool:
	if amount <= 0 or amount > gold:
		return false
	gold -= amount
	return true


func try_take_weapons(kind: WeaponType.Kind, amount: int) -> bool:
	if amount <= 0 or weapons.get(kind, 0) < amount:
		return false
	weapons[kind] -= amount
	return true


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


func add_stone(amount: int) -> void:
	if amount <= 0:
		return
	stone += amount
	stone_changed.emit(stone)


## Removes up to `amount` stone, clamped to what is in stock. Returns how much
## was actually taken.
func try_take_stone(amount: int) -> int:
	if amount <= 0:
		return 0
	var taken: int = clampi(amount, 0, stone)
	if taken > 0:
		stone -= taken
		stone_changed.emit(stone)
	return taken


func add_iron(amount: int) -> void:
	if amount > 0:
		iron += amount
		iron_changed.emit(iron)


func try_take_iron(amount: int) -> int:
	var taken: int = clampi(amount, 0, iron)
	if taken > 0:
		iron -= taken
		iron_changed.emit(iron)
	return taken


func add_planks(amount: int) -> void:
	if amount > 0:
		planks += amount
		materials_changed.emit()


## Removes up to `amount` planks, clamped to what is in stock. Returns how many were taken.
func try_take_planks(amount: int) -> int:
	if amount <= 0:
		return 0
	var taken: int = clampi(amount, 0, planks)
	if taken > 0:
		planks -= taken
		materials_changed.emit()
	return taken


func add_slabs(amount: int) -> void:
	if amount > 0:
		slabs += amount
		materials_changed.emit()


func has_materials(plank_cost: int, slab_cost: int) -> bool:
	return planks >= maxi(plank_cost, 0) and slabs >= maxi(slab_cost, 0)


## All-or-nothing: spends both costs, or nothing when either one is short.
func try_spend_materials(plank_cost: int, slab_cost: int) -> bool:
	if not has_materials(plank_cost, slab_cost):
		return false
	planks -= maxi(plank_cost, 0)
	slabs -= maxi(slab_cost, 0)
	if plank_cost > 0 or slab_cost > 0:
		materials_changed.emit()
	return true

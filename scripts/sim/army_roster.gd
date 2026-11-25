class_name ArmyRoster
extends RefCounted
## Tracks living units separately from the economy's workers.

signal unit_recruited(slot: int, kind: Kind)
signal unit_removed(slot: int)
signal changed()

enum Kind { FOOT, RANGED, SIEGE }

const DEFAULT_CAP: int = 12

class RecruitCost:
	extends RefCounted

	var gold: int
	var weapon_kind: WeaponType.Kind
	var weapons: int
	var planks: int
	var iron: int

	func _init(coins: int, weapon: WeaponType.Kind = WeaponType.Kind.NONE,
			weapon_count: int = 0, plank_count: int = 0, iron_count: int = 0) -> void:
		gold = maxi(coins, 0)
		weapon_kind = weapon
		weapons = maxi(weapon_count, 0)
		planks = maxi(plank_count, 0)
		iron = maxi(iron_count, 0)

	func label() -> String:
		var parts: PackedStringArray = ["%d gold" % gold]
		if weapons > 0:
			var weapon: String = WeaponType.label(weapon_kind)
			parts.append("%d %s%s" % [weapons, weapon, "s" if weapons > 1 else ""])
		if planks > 0:
			parts.append("%d planks" % planks)
		if iron > 0:
			parts.append("%d iron" % iron)
		return " + ".join(parts)


var capacity: int:
	get:
		return _capacity

var _economy: HubEconomy
var _capacity: int
var _costs: Dictionary[Kind, RecruitCost] = {
	Kind.FOOT: RecruitCost.new(10, WeaponType.Kind.SWORD, 1),
	Kind.RANGED: RecruitCost.new(12, WeaponType.Kind.BOW, 1),
	Kind.SIEGE: RecruitCost.new(15, WeaponType.Kind.NONE, 0, 5, 2),
}
var _units: Dictionary[int, Kind] = {}
var _paying: bool = false


func _init(economy: HubEconomy, cap: int = DEFAULT_CAP) -> void:
	_economy = economy
	_capacity = maxi(cap, 1)


func set_cost(kind: Kind, cost: RecruitCost) -> void:
	_costs[kind] = cost


func cost_label(kind: Kind) -> String:
	return _costs[kind].label()


func size() -> int:
	return _units.size()


func count(kind: Kind) -> int:
	return _units.values().count(kind)


func recruitment_problem(kind: Kind) -> String:
	if size() >= capacity:
		return "Army is full (%d/%d)" % [size(), capacity]
	if _paying:
		return "Recruitment in progress"
	var cost: RecruitCost = _costs[kind]
	return _economy.recruitment_shortage(cost.gold, cost.weapon_kind, cost.weapons, cost.planks, cost.iron)


## Returns an empty string on success or the reason a press was rejected.
func recruit(kind: Kind) -> String:
	var problem: String = recruitment_problem(kind)
	if not problem.is_empty():
		return problem
	var cost: RecruitCost = _costs[kind]
	# The hub emits board_changed during payment. A listener cannot start a
	# second purchase before this one claims its slot.
	_paying = true
	var paid: bool = _economy.try_pay_for_recruitment(cost.gold, cost.weapon_kind, cost.weapons, cost.planks, cost.iron)
	_paying = false
	if not paid:
		return "Recruitment payment failed"
	var slot: int = 0
	while _units.has(slot):
		slot += 1
	_units[slot] = kind
	unit_recruited.emit(slot, kind)
	changed.emit()
	return ""


## Frees a living slot for the next recruit and refreshes the army board.
func remove(slot: int) -> void:
	if _units.erase(slot):
		unit_removed.emit(slot)
		changed.emit()

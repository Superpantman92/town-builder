class_name Health
extends RefCounted
## Integer health shared by combatants and any future damageable worker.

signal changed(hp: int)
signal damaged()
signal died()

var max_hp: int:
	get: return _max_hp
var hp: int:
	get: return _hp

var _max_hp: int
var _hp: int


func _init(maximum: int) -> void:
	_max_hp = maxi(1, maximum)
	_hp = _max_hp


## Returns true only for the hit that reduces HP to zero.
func take_damage(amount: int) -> bool:
	if amount <= 0 or is_dead():
		return false
	_hp = maxi(0, _hp - amount)
	var killed: bool = is_dead()
	changed.emit(_hp)
	damaged.emit()
	if killed:
		died.emit()
	return killed


func is_dead() -> bool:
	return _hp == 0


func restore_full() -> void:
	if _hp != _max_hp:
		_hp = _max_hp
		changed.emit(_hp)

class_name CombatAttack
extends Resource
## Tuning for an automatic attack. The defaults describe a foot soldier.

@export_range(1, 100, 1, "or_greater") var damage: int = 6
## Seconds between strikes. The first attack is ready immediately.
@export_range(0.05, 10.0, 0.05, "or_greater", "suffix:s") var cooldown: float = 1.0
## Distance from the attacker to the target at which the attack can land.
@export_range(0.1, 20.0, 0.1, "or_greater", "suffix:m") var reach: float = 1.6
## Distance at which the attacker will notice and chase an enemy.
@export_range(0.1, 20.0, 0.1, "or_greater", "suffix:m") var aggro_radius: float = 10.0


func _init(hit_damage: int = 6, seconds: float = 1.0, range_metres: float = 1.6,
		aggro_metres: float = 10.0) -> void:
	damage = hit_damage
	cooldown = seconds
	reach = range_metres
	aggro_radius = aggro_metres

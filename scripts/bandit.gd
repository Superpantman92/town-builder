class_name Bandit
extends StaticBody3D
## Hostile combatant shared by raids and manually placed test encounters.

signal killed(point: Vector3)

const SCARF: Color = Color(0.78, 0.15, 0.12)
const FALL_SECONDS: float = 0.23
const REMOVAL_DELAY: float = 0.30

@export_range(1, 100, 1, "or_greater") var max_hp: int = 25
@export_range(0.1, 10.0, 0.1, "suffix:m/s") var walk_speed: float = 3.0
## Melee attack with a 10 m aggro radius.
@export var attack: CombatAttack = CombatAttack.new(5, 1.2, 1.6, 10.0)

@onready var _visual: CharacterVisual = $Visual

var combatant: Combatant
var is_retreating: bool = false
var _combat: CombatSim
var _retreat_route: Array[Vector3] = []


func _ready() -> void:
	combatant = Combatant.new(global_position, Combatant.Faction.HOSTILE, max_hp, attack, walk_speed)
	combatant.facing = global_rotation.y
	_visual.sword.state = Sword.State.DRAWN
	BuildPalette.block(_visual.rig, Vector3(0.0, 1.48, 0.0), Vector3(0.49, 0.13, 0.40), SCARF)
	var scarf_tail: MeshInstance3D = BuildPalette.block(_visual.rig, Vector3(-0.16, 1.33, 0.20),
		Vector3(0.16, 0.25, 0.055), SCARF)
	scarf_tail.rotation.z = -0.18
	add_child(CombatFeedback.new(combatant.health, _visual, 2.1))
	combatant.health.died.connect(_die)
	combatant.attacked.connect(_play_attack)


func bind(combat: CombatSim) -> void:
	_combat = combat
	_combat.add_combatant(combatant)


func receive_sword_hit(amount: int) -> void:
	combatant.health.take_damage(amount)


func begin_retreat(route: Array[Vector3]) -> void:
	is_retreating = true
	combatant.attack = null
	_retreat_route = route


func _physics_process(delta: float) -> void:
	if is_retreating:
		combatant.move_along(_retreat_route, delta)
		if _retreat_route.is_empty():
			_leave_combat()
			queue_free()
	global_position = combatant.position
	_visual.global_rotation.y = lerp_angle(_visual.global_rotation.y, combatant.facing, minf(12.0 * delta, 1.0))
	_visual.update_motion(combatant.speed, delta)


func _play_attack(_target: Vector3) -> void:
	_visual.play_sword_swing()


func _die() -> void:
	_leave_combat()
	remove_from_group(&"damageable")
	set_deferred("collision_layer", 0)
	set_physics_process(false)
	global_position = combatant.position
	killed.emit(global_position)
	var fall: Tween = create_tween()
	fall.tween_property(_visual.rig, "rotation:z", PI * 0.5, FALL_SECONDS).set_trans(Tween.TRANS_QUAD)
	fall.tween_interval(REMOVAL_DELAY)
	fall.tween_callback(queue_free)


func _exit_tree() -> void:
	_leave_combat()


func _leave_combat() -> void:
	if _combat != null:
		_combat.remove_combatant(combatant)
		_combat = null

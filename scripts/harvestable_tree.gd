class_name HarvestableTree
extends StaticBody3D
## A pine that a worker can fell. The sim's `TreeRecord` decides when; this shows it.

@export var wood_yield: int = 1
@export var fall_seconds: float = 0.6

@onready var standing: Node3D = $Standing
@onready var stump: Node3D = $Stump
@onready var trunk_collision: CollisionShape3D = $TrunkCollision

var record: TreeRecord


func bind(tree_record: TreeRecord) -> void:
	record = tree_record
	record.spent.connect(_on_spent)
	if record.is_spent:
		_show_stump(false)


func _on_spent() -> void:
	_show_stump(true)


func _show_stump(animate: bool) -> void:
	stump.visible = true
	# The stump keeps a low collider; the full-height trunk is gone.
	trunk_collision.position.y = 0.2
	(trunk_collision.shape as CylinderShape3D).height = 0.4
	if not animate or not is_inside_tree():
		standing.visible = false
		return
	var tween: Tween = create_tween()
	tween.tween_property(standing, "rotation:z", -PI * 0.5, fall_seconds) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(standing.hide)

class_name HarvestableTree
extends StaticBody3D
## A pine that a worker can fell. The sim's `TreeRecord` decides when; this shows it.

@export var wood_yield: int = 1
@export var fall_seconds: float = 0.6
@export_range(0.1, 120.0, 0.1, "or_greater", "suffix:s")
var regrow_seconds: float = TreeRecord.DEFAULT_REGROW_SECONDS

@onready var standing: Node3D = $Standing
@onready var stump: Node3D = $Stump
@onready var trunk_collision: CollisionShape3D = $TrunkCollision
@onready var _trunk_shape: CylinderShape3D = trunk_collision.shape as CylinderShape3D
@onready var _standing_height: float = _trunk_shape.height
@onready var _standing_center_y: float = trunk_collision.position.y

var record: TreeRecord
var _fall_tween: Tween


func bind(tree_record: TreeRecord) -> void:
	if record != null:
		record.growth_changed.disconnect(_show_growth)
	record = tree_record
	record.growth_changed.connect(_show_growth)
	_show_growth(record.growth_stage, false)


func _show_growth(stage: TreeRecord.GrowthStage, animate: bool = true) -> void:
	if _fall_tween != null:
		_fall_tween.kill()
		_fall_tween = null
	var full_grown: bool = stage == TreeRecord.GrowthStage.STANDING
	stump.visible = stage == TreeRecord.GrowthStage.STUMP
	standing.visible = not stump.visible
	standing.rotation.z = 0.0
	standing.scale = Vector3.ONE * (0.35 if stage == TreeRecord.GrowthStage.SAPLING else 1.0)
	trunk_collision.position.y = _standing_center_y if full_grown else 0.2
	_trunk_shape.height = _standing_height if full_grown else 0.4
	if stump.visible and animate and fall_seconds > 0.0 and is_inside_tree():
		standing.show()
		_fall_tween = create_tween()
		_fall_tween.tween_property(standing, "rotation:z", -PI * 0.5, fall_seconds) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_fall_tween.tween_callback(standing.hide)

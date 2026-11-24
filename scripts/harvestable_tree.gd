class_name HarvestableTree
extends StaticBody3D
## Presents regrowth, the toppling trunk, and logs at a tree's harvest site.

const CUT_LOG: PackedScene = preload("res://scenes/props/cut_log.tscn")
const CUT_HEIGHT: float = 0.38

@export_range(1, 12) var wood_yield: int = TreeRecord.DEFAULT_WOOD_YIELD
@export_range(0.1, 10.0, 0.1, "or_greater", "suffix:s")
var fall_seconds: float = TreeRecord.DEFAULT_FALL_SECONDS
@export_range(0.1, 120.0, 0.1, "or_greater", "suffix:s")
var regrow_seconds: float = TreeRecord.DEFAULT_REGROW_SECONDS
## The tree's local +X points into the clearing when this is enabled.
@export var use_authored_fall_direction: bool = false

@onready var standing: Node3D = $Standing
@onready var stump: Node3D = $Stump
@onready var trunk_collision: CollisionShape3D = $TrunkCollision
@onready var fall_site: Node3D = $FallSite
@onready var ground_logs: Node3D = $FallSite/GroundLogs
@onready var impact: AudioStreamPlayer3D = $Impact
@onready var _trunk_shape: CylinderShape3D = trunk_collision.shape as CylinderShape3D
@onready var _standing_height: float = _trunk_shape.height
@onready var _standing_center_y: float = trunk_collision.position.y

var record: TreeRecord
var fallen_trunk: Node3D
var _fallen_crowns: Array[Node3D]


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	fallen_trunk = standing.duplicate() as Node3D
	fallen_trunk.name = "FallenTrunk"
	fallen_trunk.position.y = CUT_HEIGHT
	for part: Node3D in fallen_trunk.get_children():
		part.position.y -= CUT_HEIGHT
	_fallen_crowns = [fallen_trunk.get_node("CrownLow"), fallen_trunk.get_node("CrownHigh")]
	fallen_trunk.hide()
	fall_site.add_child(fallen_trunk)


func bind(tree_record: TreeRecord) -> void:
	if record != null:
		record.growth_changed.disconnect(_on_growth_changed)
		record.harvest_changed.disconnect(_show_harvest)
	record = tree_record
	record.fall_seconds = fall_seconds
	if use_authored_fall_direction:
		var direction: Vector3 = global_basis.x
		direction.y = 0.0
		record.preferred_fall_direction = direction.normalized()
	record.growth_changed.connect(_on_growth_changed)
	record.harvest_changed.connect(_show_harvest)
	_show_growth(record.growth_stage)
	_show_harvest()


func _on_growth_changed(stage: TreeRecord.GrowthStage) -> void:
	_show_growth(stage)
	if stage == TreeRecord.GrowthStage.STUMP:
		impact.play()


func _show_growth(stage: TreeRecord.GrowthStage) -> void:
	var full_grown: bool = stage == TreeRecord.GrowthStage.STANDING
	stump.visible = stage == TreeRecord.GrowthStage.FALLING or stage == TreeRecord.GrowthStage.STUMP
	standing.visible = not stump.visible
	standing.scale = Vector3.ONE if full_grown else Vector3.ONE * 0.35
	trunk_collision.position.y = _standing_center_y if full_grown else 0.2
	_trunk_shape.height = _standing_height if full_grown else 0.4


func _show_harvest() -> void:
	var direction: Vector3 = global_basis.inverse() * record.fall_direction
	fall_site.rotation.y = atan2(-direction.z, direction.x)
	fallen_trunk.visible = record.has_fallen_trunk
	fallen_trunk.rotation.z = Tween.interpolate_value(
		0.0, -PI * 0.5, record.fall_progress, 1.0, Tween.TRANS_QUAD, Tween.EASE_IN
	)
	# The branches compress on impact, exposing the worker above the fallen crown.
	var compression: float = smoothstep(0.75, 1.0, record.fall_progress)
	for crown: Node3D in _fallen_crowns:
		crown.scale.x = lerpf(1.0, 0.38, compression)
	while ground_logs.get_child_count() > record.ground_logs:
		var log_view: Node = ground_logs.get_child(-1)
		ground_logs.remove_child(log_view)
		log_view.queue_free()
	for index: int in range(ground_logs.get_child_count(), record.ground_logs):
		var log_view: Node3D = CUT_LOG.instantiate() as Node3D
		var row: int = floori(index / 3.0)
		var column: int = index % 3
		log_view.position = Vector3(0.75 + row * 0.84, 0.115, (column - 1) * 0.26)
		ground_logs.add_child(log_view)


## A bucked log waiting at the felling site. The player can take one; the
## lumberjack's own `take_logs()` call shares the same counter, so whoever
## claims a log first is the one who gets it.
func can_interact(actor: Node) -> bool:
	return record != null and record.ground_logs > 0 and _actor_can_carry(actor)


func prompt_text(_actor: Node) -> String:
	return "[E] Pick up log"


func interact(actor: Node) -> void:
	if record == null or not actor.has_method("pick_up_log"):
		return
	if record.take_logs(1) > 0:
		actor.call("pick_up_log")


func interact_position() -> Vector3:
	return fall_site.global_position


static func _actor_can_carry(actor: Node) -> bool:
	return not actor.has_method("can_carry_more") or bool(actor.call("can_carry_more"))

class_name HarvestableTree
extends StaticBody3D
## Presents regrowth, the toppling tree, and logs at its harvest site.

const CUT_LOG: PackedScene = preload("res://scenes/props/cut_log.tscn")
const SAPLING_SCALE: float = 0.35
const STUMP_HEIGHT: float = 0.4
const STUMP_RADIUS: float = 0.72
## Radius around the fitted trunk axis at shoulder height in the unscaled broadleaf.
const BROADLEAF_CHEST_RADIUS: float = 0.20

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
@onready var toppling: Node3D = $FallSite/Toppling
@onready var fallen_trunk: MeshInstance3D = $FallSite/FallenTrunk
@onready var ground_logs: Node3D = $FallSite/GroundLogs
@onready var impact: AudioStreamPlayer3D = $Impact
@onready var _trunk_shape: CylinderShape3D = trunk_collision.shape as CylinderShape3D
@onready var _standing_height: float = _trunk_shape.height
@onready var _standing_radius: float = _trunk_shape.radius
@onready var _standing_offset: Vector3 = Vector3(
	trunk_collision.position.x, 0.0, trunk_collision.position.z
)
@onready var _broadleaf: Node3D = $Standing/Broadleaf

var record: TreeRecord


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(tree_record: TreeRecord) -> void:
	if record != null:
		record.growth_changed.disconnect(_on_growth_changed)
		record.harvest_changed.disconnect(_show_harvest)
	record = tree_record
	record.fall_seconds = fall_seconds
	record.trunk_center_offset = global_basis * _standing_offset
	record.trunk_visual_radius = BROADLEAF_CHEST_RADIUS * _broadleaf.scale.x * global_basis.x.length()
	record.fallen_trunk_midpoint = fallen_trunk.position.x * global_basis.x.length()
	record.fallen_trunk_radius = (fallen_trunk.mesh as CylinderMesh).bottom_radius * global_basis.x.length()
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
	var size: float = SAPLING_SCALE if stage == TreeRecord.GrowthStage.SAPLING else 1.0
	stump.visible = stage == TreeRecord.GrowthStage.FALLING or stage == TreeRecord.GrowthStage.STUMP
	standing.visible = not stump.visible
	standing.scale = Vector3.ONE * size
	_trunk_shape.radius = STUMP_RADIUS if stump.visible else _standing_radius * size
	_trunk_shape.height = STUMP_HEIGHT if stump.visible else _standing_height * size
	trunk_collision.position = Vector3.UP * (_trunk_shape.height * 0.5)
	if not stump.visible:
		trunk_collision.position += _standing_offset * size
	record.collision_center = trunk_collision.global_position
	record.collision_radius = _trunk_shape.radius * global_basis.x.length()


func _show_harvest() -> void:
	var direction: Vector3 = global_basis.inverse() * record.fall_direction
	fall_site.rotation.y = atan2(-direction.z, direction.x)
	toppling.visible = record.has_fallen_trunk and record.fall_progress < 1.0
	# On impact, show a short log so the worker stays visible while bucking.
	fallen_trunk.visible = record.has_fallen_trunk and not toppling.visible
	toppling.rotation.z = Tween.interpolate_value(
		0.0, -PI * 0.5, record.fall_progress, 1.0, Tween.TRANS_QUAD, Tween.EASE_IN
	)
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
	return record != null and record.ground_logs > 0 and CarryItem.can_pick_up(actor, true)


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Pick up log"


func interact(actor: Node) -> void:
	if not can_interact(actor) or not actor.has_method("pick_up_log"):
		return
	if record.take_logs(1) > 0:
		actor.call("pick_up_log")


func interact_position() -> Vector3:
	return fall_site.global_position

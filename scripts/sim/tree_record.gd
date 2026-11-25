class_name TreeRecord
extends RefCounted
## Sim-side record of a tree, its current harvest, and its regrowth.

signal growth_changed(stage: GrowthStage)
signal harvest_changed

enum GrowthStage { STANDING, FALLING, STUMP, SAPLING }

## `claimed_by` value when no worker has claimed the tree.
const UNCLAIMED: int = -1
const DEFAULT_WOOD_YIELD: int = 3
const DEFAULT_FALL_SECONDS: float = 1.2
const DEFAULT_REGROW_SECONDS: float = 20.0
const AXE_CLEARANCE: float = 0.5

var position: Vector3
var wood_yield: int
var regrow_seconds: float
var fall_seconds: float = DEFAULT_FALL_SECONDS
## An authored direction lets a tree near an obstacle fall into clear space.
var preferred_fall_direction: Vector3 = Vector3.ZERO
var fall_direction: Vector3 = Vector3.RIGHT
var fall_progress: float = 0.0
var has_fallen_trunk: bool = false
var ground_logs: int = 0
## Reach for sim trees without bound trunk geometry.
var reach: float = 0.9
var trunk_center_offset: Vector3 = Vector3.ZERO
var trunk_visual_radius: float = 0.0
var collision_center: Vector3
var collision_radius: float = 0.0
var fallen_trunk_midpoint: float = 0.0
var fallen_trunk_radius: float = 0.0
var growth_stage: GrowthStage = GrowthStage.STANDING
var is_spent: bool:
	get:
		return growth_stage != GrowthStage.STANDING
## The claim lasts until the harvest has been delivered, even if the tree regrows first.
var claimed_by: int = UNCLAIMED

var _regrow_elapsed: float = 0.0
var _fall_elapsed: float = 0.0


func _init(
	tree_position: Vector3 = Vector3.ZERO,
	tree_yield: int = DEFAULT_WOOD_YIELD,
	tree_regrow_seconds: float = DEFAULT_REGROW_SECONDS
) -> void:
	position = tree_position
	wood_yield = tree_yield
	regrow_seconds = tree_regrow_seconds


func is_available() -> bool:
	return not is_spent and claimed_by == UNCLAIMED and not has_fallen_trunk and ground_logs == 0


## Approach the near side of the bark. Leave room for an authored fall if
## approaching along its path.
func work_position(from: Vector3) -> Vector3:
	if trunk_visual_radius <= 0.0:
		return position
	var center: Vector3 = position + trunk_center_offset
	var approach: Vector3 = from - center
	approach.y = 0.0
	approach = approach.normalized()
	if approach.is_zero_approx():
		approach = Vector3.RIGHT
	if approach.dot(preferred_fall_direction) > sqrt(0.5):
		var side: Vector3 = _near_side(preferred_fall_direction, from)
		approach = (preferred_fall_direction + side).normalized()
	return center + approach * (trunk_visual_radius + AXE_CLEARANCE)


func buck_target() -> Vector3:
	return position + fall_direction * fallen_trunk_midpoint


func buck_position(from: Vector3) -> Vector3:
	if fallen_trunk_radius <= 0.0:
		return from
	return buck_target() + _near_side(fall_direction, from) * (fallen_trunk_radius + AXE_CLEARANCE)


func _near_side(direction: Vector3, from: Vector3) -> Vector3:
	var side: Vector3 = direction.cross(Vector3.UP)
	return -side if side.dot(from - position) < 0.0 else side


func begin_fall(worker_position: Vector3) -> void:
	if is_spent or has_fallen_trunk or ground_logs > 0:
		return
	var away: Vector3 = position - worker_position
	away.y = 0.0
	fall_direction = preferred_fall_direction
	if fall_direction.is_zero_approx():
		fall_direction = away.normalized() if not away.is_zero_approx() else Vector3.RIGHT
	_fall_elapsed = 0.0
	fall_progress = 0.0
	has_fallen_trunk = true
	_set_growth_stage(GrowthStage.FALLING)
	harvest_changed.emit()


func buck() -> void:
	if growth_stage == GrowthStage.FALLING or not has_fallen_trunk:
		return
	has_fallen_trunk = false
	ground_logs = maxi(wood_yield, 0)
	harvest_changed.emit()


func take_logs(amount: int) -> int:
	var taken: int = clampi(amount, 0, ground_logs)
	ground_logs -= taken
	if taken > 0:
		harvest_changed.emit()
	return taken


func advance(delta: float) -> void:
	match growth_stage:
		GrowthStage.FALLING:
			_fall_elapsed += delta
			fall_progress = minf(_fall_elapsed / fall_seconds, 1.0) if fall_seconds > 0.0 else 1.0
			harvest_changed.emit()
			if fall_progress >= 1.0:
				_regrow_elapsed = 0.0
				_set_growth_stage(GrowthStage.STUMP)
		GrowthStage.STUMP, GrowthStage.SAPLING:
			_regrow_elapsed += delta
			if _regrow_elapsed >= regrow_seconds:
				_set_growth_stage(GrowthStage.STANDING)
			elif growth_stage == GrowthStage.STUMP and _regrow_elapsed >= regrow_seconds * 0.5:
				_set_growth_stage(GrowthStage.SAPLING)


func _set_growth_stage(stage: GrowthStage) -> void:
	growth_stage = stage
	growth_changed.emit(stage)

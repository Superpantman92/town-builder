class_name TreeRecord
extends RefCounted
## Sim-side record of a harvestable tree and its stump-to-sapling regrowth.

signal growth_changed(stage: GrowthStage)

enum GrowthStage { STANDING, STUMP, SAPLING }

## `claimed_by` value when no worker has claimed the tree.
const UNCLAIMED: int = -1
const DEFAULT_REGROW_SECONDS: float = 20.0

var position: Vector3
var wood_yield: int = 1
var regrow_seconds: float
## How close a worker must stand to the trunk to chop it.
var reach: float = 0.9
var growth_stage: GrowthStage = GrowthStage.STANDING
var is_spent: bool:
	get:
		return growth_stage != GrowthStage.STANDING
## Id of the worker heading to or chopping this tree, so two workers never share one.
## An id rather than a reference, so tree and worker do not keep each other alive.
var claimed_by: int = UNCLAIMED

var _regrow_elapsed: float = 0.0


func _init(
	tree_position: Vector3 = Vector3.ZERO,
	tree_yield: int = 1,
	tree_regrow_seconds: float = DEFAULT_REGROW_SECONDS
) -> void:
	position = tree_position
	wood_yield = tree_yield
	regrow_seconds = tree_regrow_seconds


func is_available() -> bool:
	return not is_spent and claimed_by == UNCLAIMED


## Fells the tree and returns the wood it gave. A spent tree gives nothing.
func chop() -> int:
	if is_spent:
		return 0
	_regrow_elapsed = 0.0
	claimed_by = UNCLAIMED
	_set_growth_stage(GrowthStage.STUMP)
	return wood_yield


func advance(delta: float) -> void:
	if not is_spent:
		return
	_regrow_elapsed += delta
	if _regrow_elapsed >= regrow_seconds:
		_set_growth_stage(GrowthStage.STANDING)
	elif growth_stage == GrowthStage.STUMP and _regrow_elapsed >= regrow_seconds * 0.5:
		_set_growth_stage(GrowthStage.SAPLING)


func _set_growth_stage(stage: GrowthStage) -> void:
	growth_stage = stage
	growth_changed.emit(stage)

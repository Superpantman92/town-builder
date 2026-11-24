class_name TreeRecord
extends RefCounted
## Sim-side record of one harvestable tree: standing or spent, and its yield.
##
## Trees do not respawn. Once chopped, `chop()` returns 0 for good.

signal spent

## `claimed_by` value when no worker has claimed the tree.
const UNCLAIMED: int = -1

var position: Vector3
var wood_yield: int = 1
## How close a worker must stand to the trunk to chop it.
var reach: float = 0.9
var is_spent: bool = false
## Id of the worker heading to or chopping this tree, so two workers never share one.
## An id rather than a reference, so tree and worker do not keep each other alive.
var claimed_by: int = UNCLAIMED


func _init(tree_position: Vector3 = Vector3.ZERO, tree_yield: int = 1) -> void:
	position = tree_position
	wood_yield = tree_yield


func is_available() -> bool:
	return not is_spent and claimed_by == UNCLAIMED


## Fells the tree and returns the wood it gave. A spent tree gives nothing.
func chop() -> int:
	if is_spent:
		return 0
	is_spent = true
	claimed_by = UNCLAIMED
	spent.emit()
	return wood_yield

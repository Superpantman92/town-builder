class_name PlannerAction
extends RefCounted
## One step a goal wants to take. `execute` returns true / a non-empty string
## when it changed the match. Actions only call the public `Game` API; a goal
## may read the sim (Town / Economy / Military) to decide what to do.

var id: String = ""
var label: String = ""
var goal_id: String = ""
## Utility cost, used for the per-think action budget and the debug trace.
var cost: float = 1.0
var _precondition: Callable
var _execute: Callable


func _init(p_id: String, p_label: String, p_cost: float,
		p_precondition: Callable, p_execute: Callable, p_goal_id: String = "") -> void:
	id = p_id
	label = p_label
	cost = maxf(p_cost, 0.0)
	_precondition = p_precondition
	_execute = p_execute
	goal_id = p_goal_id


## True when the action still applies to the world it was planned for.
func available() -> bool:
	if not _precondition.is_valid():
		return true
	return bool(_precondition.call())


## Runs the action. Returns false / "" when it did nothing.
func execute() -> Variant:
	if not _execute.is_valid():
		return false
	return _execute.call()

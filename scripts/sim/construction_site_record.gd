class_name ConstructionSiteRecord
extends RefCounted
## Rules for one construction site, free of meshes so tests can drive it.
##
## A log-paid site waits for its logs first. Then work moves it through
## foundation, frame, and the finished model rising. Work only comes from
## someone at the site (a player's hammer strike or a worker's time there),
## so a site with nobody on it never finishes.

signal logs_changed(delivered: int, required: int)
signal stage_changed(stage: Stage)
signal worked(amount: float)
signal completed()

enum Stage { AWAITING_LOGS, FOUNDATION, FRAME, RISING, COMPLETE }

var recipe: BuildingRecipe
## Centre of the footprint on the ground.
var position: Vector3
## Where workers stand to hammer, just outside the footprint.
var work_position: Vector3
var logs_delivered: int = 0
var stage: Stage = Stage.FOUNDATION
## Work seconds spent in the current stage.
var stage_work: float = 0.0


func _init(building_recipe: BuildingRecipe, site_position: Vector3, worker_point: Vector3) -> void:
	recipe = building_recipe
	position = site_position
	work_position = worker_point
	stage = Stage.AWAITING_LOGS if recipe.pays_with_logs() else Stage.FOUNDATION


func logs_required() -> int:
	return recipe.log_cost


func needs_logs() -> bool:
	return stage == Stage.AWAITING_LOGS


func accepts_work() -> bool:
	return stage == Stage.FOUNDATION or stage == Stage.FRAME or stage == Stage.RISING


func is_complete() -> bool:
	return stage == Stage.COMPLETE


## Returns false (and keeps nothing) when the site does not want logs.
func deliver_log() -> bool:
	if not needs_logs():
		return false
	logs_delivered += 1
	logs_changed.emit(logs_delivered, logs_required())
	if logs_delivered >= logs_required():
		_set_stage(Stage.FOUNDATION)
	return true


## Adds work seconds; overflow carries into the next stage. Returns work used.
func add_work(amount: float) -> float:
	if amount <= 0.0 or not accepts_work():
		return 0.0
	var used: float = 0.0
	var remaining: float = amount
	while remaining > 0.0 and accepts_work():
		var needed: float = stage_seconds(stage) - stage_work
		var step: float = minf(remaining, needed)
		stage_work += step
		used += step
		remaining -= step
		if stage_work >= stage_seconds(stage) - 1e-6:
			_set_stage(_next_stage())
	worked.emit(used)
	if is_complete():
		completed.emit()
	return used


func stage_seconds(of_stage: Stage) -> float:
	match of_stage:
		Stage.FOUNDATION:
			return recipe.foundation_seconds
		Stage.FRAME:
			return recipe.frame_seconds
		Stage.RISING:
			return recipe.rise_seconds
	return 0.0


## 0..1 through the current stage (1 once complete).
func stage_progress() -> float:
	if is_complete():
		return 1.0
	if needs_logs():
		return float(logs_delivered) / maxf(logs_required(), 1)
	return clampf(stage_work / maxf(stage_seconds(stage), 0.001), 0.0, 1.0)


## How far a stage is built: 0 before it starts, 1 once it is done.
func progress_of(of_stage: Stage) -> float:
	if stage > of_stage:
		return 1.0
	if stage < of_stage:
		return 0.0
	return stage_progress()


func stage_name() -> String:
	match stage:
		Stage.AWAITING_LOGS:
			return "Logs %d/%d" % [logs_delivered, logs_required()]
		Stage.FOUNDATION:
			return "Foundation"
		Stage.FRAME:
			return "Frame"
		Stage.RISING:
			return "Raising"
	return "Done"


func _next_stage() -> Stage:
	match stage:
		Stage.FOUNDATION:
			return Stage.FRAME
		Stage.FRAME:
			return Stage.RISING
	return Stage.COMPLETE


func _set_stage(new_stage: Stage) -> void:
	stage = new_stage
	stage_work = 0.0
	stage_changed.emit(stage)

class_name RefinerySmelter
extends RefCounted
## One furnace and hopper. A worker at the furnace can pull the same lever
## as the player. The bench and the trip to the hall are handled in the scene.

signal changed()
signal ingot_finished()
signal operator_changed(worker: WorkerAgent)

enum StartStatus { STARTED, BUSY, NO_ORE, NO_FUEL }

const FUEL_PLANKS: int = 1

var work_position: Vector3
var duration: float
var ore: int = 0
var remaining: float = 0.0
var operator: WorkerAgent

var _stock: TownStock


func _init(stock: TownStock, position: Vector3, smelt_seconds: float) -> void:
	_stock = stock
	work_position = position
	duration = maxf(smelt_seconds, 0.01)


func set_operator(worker: WorkerAgent) -> void:
	operator = worker
	operator_changed.emit(worker)


func is_smelting() -> bool:
	return remaining > 0.0


func stage_ore() -> bool:
	if is_smelting():
		return false
	ore += 1
	changed.emit()
	return true


func start_status() -> StartStatus:
	if is_smelting():
		return StartStatus.BUSY
	if ore == 0:
		return StartStatus.NO_ORE
	if _stock.planks < FUEL_PLANKS:
		return StartStatus.NO_FUEL
	return StartStatus.STARTED


func try_start() -> StartStatus:
	var status: StartStatus = start_status()
	if status != StartStatus.STARTED:
		return status
	# Commit the batch before spending fuel emits the town stock signals.
	ore -= 1
	remaining = duration
	_stock.try_take_planks(FUEL_PLANKS)
	changed.emit()
	return status


func advance(delta: float) -> void:
	var elapsed: float = maxf(delta, 0.0)
	while true:
		if not is_smelting():
			if operator == null or operator.task != WorkerAgent.Task.SMELT:
				return
			if try_start() != StartStatus.STARTED:
				return
		if elapsed < remaining:
			remaining -= elapsed
			return
		elapsed -= remaining
		remaining = 0.0
		ingot_finished.emit()
		changed.emit()
		if elapsed <= 0.0:
			return

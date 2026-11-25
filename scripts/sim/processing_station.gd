class_name ProcessingStation
extends RefCounted
## One worker-operated processing building without meshes: a raw-material
## input pile, an output rack, and a bench where an assigned operator turns
## `inputs_per_batch` raw items into `outputs_per_batch` finished goods every
## `batch_seconds`. Nothing is processed unless the operator is at the bench
## and calls `work()`.
##
## This is the #63 lumber-yard pattern (input pile, output rack, assign
## control) as a reusable record. The masonhouse uses it for stone -> slabs.

signal changed()
signal output_changed(total: int)
signal operator_changed(worker: WorkerAgent)

var input: int:
	get:
		return _input
var output: int:
	get:
		return _output
var input_capacity: int = 30:
	set(value):
		input_capacity = maxi(value, maxi(_input, 1))
		changed.emit()
var output_capacity: int = 30:
	set(value):
		output_capacity = maxi(value, maxi(_output, 1))
		changed.emit()
var inputs_per_batch: int = 1:
	set(value):
		inputs_per_batch = maxi(value, 1)
var outputs_per_batch: int = 1:
	set(value):
		outputs_per_batch = maxi(value, 1)
var batch_seconds: float = 4.0:
	set(value):
		batch_seconds = maxf(value, 0.01)
## Seconds banked toward the current batch. Kept while paused.
var progress: float = 0.0
## The worker assigned to the bench, or null.
var operator: WorkerAgent:
	get:
		return _operator
	set(value):
		if value != _operator:
			_operator = value
			operator_changed.emit(value)
			changed.emit()
var input_full: bool:
	get:
		return _input >= input_capacity
## The bench stops once the rack cannot take another whole batch.
var output_full: bool:
	get:
		return output_capacity - _output < outputs_per_batch

var _input: int = 0
var _output: int = 0
var _operator: WorkerAgent = null


func add_input(amount: int) -> int:
	var added: int = clampi(amount, 0, input_capacity - _input)
	if added > 0:
		_input += added
		changed.emit()
	return added


func try_take_input(amount: int) -> int:
	var taken: int = clampi(amount, 0, _input)
	if taken > 0:
		_input -= taken
		changed.emit()
	return taken


func add_output(amount: int) -> int:
	var added: int = clampi(amount, 0, output_capacity - _output)
	if added > 0:
		_output += added
		output_changed.emit(_output)
		changed.emit()
	return added


func try_take_output(amount: int) -> int:
	var taken: int = clampi(amount, 0, _output)
	if taken > 0:
		_output -= taken
		output_changed.emit(_output)
		changed.emit()
	return taken


func can_process() -> bool:
	return _input >= inputs_per_batch and not output_full


## Called by the operator's job while they stand at the bench. Returns true
## while the bench is actually working.
func work(delta: float) -> bool:
	if _operator == null or not can_process():
		return false
	progress += maxf(delta, 0.0)
	while progress >= batch_seconds and can_process():
		progress -= batch_seconds
		_input -= inputs_per_batch
		add_output(outputs_per_batch)
	return true

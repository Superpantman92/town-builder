class_name BankControl
extends StaticBody3D
## Layer 2 follows the hall and blacksmith controls. Separate world-layer walls
## and counters block movement while these bodies give the camera ray a target.

@export var open_prompt: String
@export var open_feedback: String

@onready var _bank: BankOfLumbria = get_parent() as BankOfLumbria

var _feedback_timer: SceneTreeTimer
var _feedback_was_open: bool


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func can_interact(actor: Node) -> bool:
	return actor is Player and (not _bank.is_open() or not open_prompt.is_empty())


func prompt_text(actor: Node) -> String:
	if not can_interact(actor):
		return ""
	var open: bool = _bank.is_open()
	var showing_feedback: bool = (_feedback_timer != null and _feedback_timer.time_left > 0.0
		and open == _feedback_was_open)
	if open:
		return open_feedback if showing_feedback else "[Click / E] " + open_prompt
	var status: String = "Locked" if showing_feedback else "Closed"
	return "%s — opens on day %d" % [status, BankOfLumbria.OPENING_DAY]


func interact(actor: Node) -> void:
	if can_interact(actor):
		_feedback_was_open = _bank.is_open()
		_feedback_timer = get_tree().create_timer(2.5, false)

class_name InteractPrompt
extends Label
## A short contextual "[Click / E] ..." prompt that follows the player's
## current interaction target. Hidden when there is nothing to do; never eats
## clicks.

@export var player: Player


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_show_text("")


func _process(_delta: float) -> void:
	_show_text(player.current_prompt_text() if player != null else "")


func _show_text(prompt: String) -> void:
	text = prompt
	visible = prompt != ""

extends Node3D
## Minimal `Interactable` double for targeting tests. Not a test itself
## (GUT only runs `test_*.gd` files), just a fixture the tests instantiate.

var allow_interact: bool = true
var times_interacted: int = 0


func can_interact(_actor: Node) -> bool:
	return allow_interact


func prompt_text(_actor: Node) -> String:
	return "[E] Test"


func interact(_actor: Node) -> void:
	times_interacted += 1

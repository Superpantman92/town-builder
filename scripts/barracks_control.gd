class_name BarracksControl
extends StaticBody3D
## A ray target with a physical button face. The owning board supplies its
## prompt and action, returning a message when a press is rejected.

const SIZE: Vector3 = Vector3(2.34, 0.29, 0.13)
const ACTIVE: Color = Color(0.24, 0.43, 0.22)

var _prompt: Callable
var _action: Callable
var _color: Color
var _active: bool = false
var _face: Node3D
var _cap: MeshInstance3D
var _feedback: Tween
var _text: String


func _init(text: String, color: Color, prompt: Callable, action: Callable) -> void:
	_text = text
	_color = color
	_prompt = prompt
	_action = action
	# Construction leaves buttons inert until Town adopts the finished model.
	collision_layer = 0
	collision_mask = 0


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = SIZE
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
	BuildPalette.block(self, Vector3(0.0, 0.0, -0.045), SIZE + Vector3(0.07, 0.04, 0.0), BuildPalette.TIMBER)
	_face = Node3D.new()
	add_child(_face)
	_cap = BuildPalette.block(_face, Vector3.ZERO, SIZE, _color)
	var label: Label3D = BuildPalette.label(_face, _text, Vector3(0.0, 0.0, 0.073), 44)
	label.pixel_size = 0.0028
	label.outline_size = 5
	for x: float in [-1.09, 1.09]:
		BuildPalette.block(_face, Vector3(x, 0.0, 0.068), Vector3(0.05, 0.12, 0.02), BuildPalette.ROPE)


func open() -> void:
	collision_layer = CarryItem.LAYER


func can_interact(actor: Node) -> bool:
	return collision_layer != 0 and actor is Player


func prompt_text(_actor: Node) -> String:
	return String(_prompt.call())


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var problem: String = String(_action.call())
	if _feedback != null:
		_feedback.kill()
	_reset_face()
	_feedback = create_tween()
	if problem.is_empty():
		_feedback.tween_property(_face, "position:z", -0.07, 0.07)
		_feedback.tween_property(_face, "position:z", -0.03 if _active else 0.0, 0.15)
	else:
		_cap.material_override = BuildPalette.material(BuildPalette.CANCEL)
		_feedback.tween_interval(0.28)
		_feedback.tween_callback(_reset_face)


func set_active(active: bool) -> void:
	if _feedback != null:
		_feedback.kill()
	_active = active
	_reset_face()


func _reset_face() -> void:
	_cap.material_override = BuildPalette.material(ACTIVE if _active else _color)
	_face.position.z = -0.03 if _active else 0.0

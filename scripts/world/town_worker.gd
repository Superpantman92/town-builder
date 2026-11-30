class_name TownWorker
extends Node3D
## Small shared figure for the work sites and town foot traffic.

var _legs: Array[Node3D] = []
var _hammer_arm: Node3D
var _wheels: Array[Node3D] = []


func build(color: Color, hammer: bool = false, cart: bool = false) -> void:
	MeshKit.cylinder(self, 0.19, 0.42, Vector3(0, 0.61, 0), color, 6, 0.25)
	MeshKit.sphere(self, 0.16, Vector3(0, 0.94, 0.02), Color(0.78, 0.58, 0.39))
	MeshKit.cone(self, 0.20, 0.14, Vector3(0, 1.07, 0), Palette.WHEAT, 6)
	for side: int in [-1, 1]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.11, 0.41, 0)
		add_child(leg)
		MeshKit.box(leg, Vector3(0.13, 0.38, 0.15), Vector3(0, -0.19, 0), Palette.WOOD_DARK)
		_legs.append(leg)
	if hammer:
		_hammer_arm = Node3D.new()
		_hammer_arm.position = Vector3(0.22, 0.72, 0)
		add_child(_hammer_arm)
		MeshKit.box(_hammer_arm, Vector3(0.13, 0.13, 0.28), Vector3(0, 0, 0.14), color)
		MeshKit.cylinder(_hammer_arm, 0.035, 0.38, Vector3(0, 0.10, 0.30), Palette.TIMBER, 5)
		MeshKit.box(_hammer_arm, Vector3(0.19, 0.10, 0.11), Vector3(0, 0.28, 0.30), Palette.STONE_DARK)
	if cart:
		_build_cart()
	for node: Node in find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_cart() -> void:
	MeshKit.box(self, Vector3(0.90, 0.28, 0.85), Vector3(0, 0.40, -0.98), Palette.TIMBER)
	MeshKit.box(self, Vector3(0.65, 0.22, 0.59), Vector3(0, 0.63, -1.0), Palette.WHEAT, 0.08)
	for side: int in [-1, 1]:
		MeshKit.box(self, Vector3(0.08, 0.08, 0.76), Vector3(side * 0.29, 0.47, -0.37), Palette.WOOD_DARK)
		var wheel := Node3D.new()
		wheel.position = Vector3(side * 0.49, 0.27, -1.03)
		add_child(wheel)
		MeshKit.cylinder(wheel, 0.27, 0.11, Vector3.ZERO, Palette.WOOD_DARK, 8).rotation.z = PI / 2.0
		MeshKit.box(wheel, Vector3(0.12, 0.44, 0.06), Vector3.ZERO, Palette.TIMBER)
		_wheels.append(wheel)


func walk(distance: float) -> void:
	var swing: float = sin(distance * 8.0) * 0.5
	_legs[0].rotation.x = swing
	_legs[1].rotation.x = -swing
	for wheel: Node3D in _wheels:
		wheel.rotation.x = distance / 0.27


func hammer_swing(phase: float) -> void:
	_hammer_arm.rotation.x = lerpf(-1.35, 0.65, phase * phase)

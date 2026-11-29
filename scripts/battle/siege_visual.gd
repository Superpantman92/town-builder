extends Node3D
## Catapult (wooden frame with a throwing arm) or Siege Engine (covered ram)
## for one siege soldier. The arm swings when the catapult throws.

var soldier: BattleSim.Soldier
var _arm: Node3D
var _ram: Node3D


func build(p_soldier: BattleSim.Soldier, color: Color) -> void:
	soldier = p_soldier
	var wood: Color = Palette.TIMBER
	if soldier.structures_only:
		MeshKit.box(self, Vector3(2.0, 0.3, 3.2), Vector3(0, 0.5, 0), wood)
		MeshKit.roof(self, Vector3(2.4, 1.4, 3.4), Vector3(0, 1.5, 0), Palette.WOOD_DARK, PI * 0.5)
		MeshKit.box(self, Vector3(2.5, 0.2, 0.6), Vector3(0, 2.3, 0), color)
		_ram = Node3D.new()
		add_child(_ram)
		MeshKit.cylinder(_ram, 0.2, 3.6, Vector3.ZERO, Palette.WOOD_DARK, 6).rotation.x = PI * 0.5
		_ram.position = Vector3(0, 1.0, -0.6)
		for c: int in 4:
			MeshKit.cylinder(self, 0.4, 0.2, Vector3((c % 2 - 0.5) * 2.2, 0.4, (c / 2 - 0.5) * 2.4), Palette.WOOD_DARK, 8).rotation.z = PI * 0.5
	else:
		MeshKit.box(self, Vector3(1.6, 0.3, 2.4), Vector3(0, 0.45, 0), wood)
		for side: float in [-0.6, 0.6]:
			MeshKit.box(self, Vector3(0.2, 1.4, 0.2), Vector3(side, 1.1, 0.2), wood)
		MeshKit.box(self, Vector3(1.4, 0.15, 0.15), Vector3(0, 1.75, 0.2), wood)
		MeshKit.box(self, Vector3(0.8, 0.5, 0.6), Vector3(0, 0.85, 0.9), color)
		for c: int in 4:
			MeshKit.cylinder(self, 0.35, 0.15, Vector3((c % 2 - 0.5) * 1.8, 0.35, (c / 2 - 0.5) * 2.0), Palette.WOOD_DARK, 8).rotation.z = PI * 0.5
		_arm = Node3D.new()
		_arm.position = Vector3(0, 0.75, 0.2)
		add_child(_arm)
		MeshKit.box(_arm, Vector3(0.18, 0.18, 2.4), Vector3(0, 0, 0.9), wood)
		MeshKit.sphere(_arm, 0.25, Vector3(0, 0.15, 2.0), Palette.ROCK)


func _process(_delta: float) -> void:
	if soldier == null:
		return
	var pos: Vector3 = Vector3(soldier.pos.x, 0.0, -soldier.pos.y)
	position = pos
	rotation.y = atan2(-soldier.facing.x, soldier.facing.y)
	if not soldier.alive:
		rotation.z = minf(soldier.since_death * 2.0, 0.5)
		modulate_dead()
		return
	if _arm != null:
		# Arm rests back, whips forward over 0.25 s on a throw, then winds back.
		var k: float = clampf(soldier.since_attack / 0.25, 0.0, 1.0)
		var wind: float = clampf((soldier.since_attack - 0.25) / maxf(soldier.interval - 0.5, 0.1), 0.0, 1.0)
		_arm.rotation.x = lerpf(-1.4, 0.3, wind) if k >= 1.0 else lerpf(0.3, -1.4, k)
	if _ram != null:
		_ram.position.z = -0.6 - maxf(0.0, 1.0 - soldier.since_attack * 3.0) * 0.9


func modulate_dead() -> void:
	if has_meta("dead"):
		return
	set_meta("dead", true)
	for c: Node in get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).material_override = MeshKit.material(Palette.WOOD_DARK.darkened(0.5))

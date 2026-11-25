class_name SoldierView
extends Node3D
## Presents an army agent with the same rig and walk cycle as the leader.

const CHARACTER: PackedScene = preload("res://scenes/character_visual.tscn")
const FOOT_TUNIC: Color = Color(0.13, 0.46, 0.51)
const RANGED_TUNIC: Color = Color(0.57, 0.27, 0.17)
const STEEL: Color = Color(0.46, 0.54, 0.57)
const TRACER_COLOR: Color = Color(1.0, 0.79, 0.39, 0.9)
const TRACER_SECONDS: float = 0.15

var agent: SoldierAgent
var _kind: ArmyRoster.Kind
var _visual: CharacterVisual


func _init(soldier: SoldierAgent, kind: ArmyRoster.Kind) -> void:
	agent = soldier
	_kind = kind


func _ready() -> void:
	_visual = CHARACTER.instantiate() as CharacterVisual
	_visual.scale = Vector3.ONE * 0.91
	_visual.shirt_color = FOOT_TUNIC if _kind == ArmyRoster.Kind.FOOT else RANGED_TUNIC
	_visual.show_sword = _kind == ArmyRoster.Kind.FOOT
	add_child(_visual)
	_visual.global_rotation.y = agent.facing
	_equip_helmet()
	if _kind == ArmyRoster.Kind.RANGED:
		_equip_bow()
	else:
		_visual.sword.state = Sword.State.DRAWN
	add_child(CombatFeedback.new(agent.health, _visual, 2.1))
	agent.attacked.connect(_play_attack)


func sync(delta: float) -> void:
	global_position = agent.position
	_visual.global_rotation.y = lerp_angle(_visual.global_rotation.y, agent.facing, minf(12.0 * delta, 1.0))
	_visual.update_motion(agent.speed, delta)


func _play_attack(target: Vector3) -> void:
	if _kind == ArmyRoster.Kind.FOOT:
		_visual.play_sword_swing()
		return
	var start: Vector3 = agent.position + Vector3.UP * 1.2
	var end: Vector3 = target + Vector3.UP * 1.05
	var direction: Vector3 = end - start
	if direction.length_squared() < 0.0025:
		return
	var tracer: Node3D = Node3D.new()
	tracer.name = "ArrowTracer"
	tracer.top_level = true
	add_child(tracer)
	var up: Vector3 = Vector3.RIGHT if absf(direction.normalized().y) > 0.95 else Vector3.UP
	tracer.look_at_from_position(start.lerp(end, 0.5), end, up)
	var streak: MeshInstance3D = BuildPalette.block(tracer, Vector3.ZERO,
		Vector3(0.035, 0.035, direction.length()), TRACER_COLOR)
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lifetime: Tween = tracer.create_tween()
	lifetime.tween_interval(TRACER_SECONDS)
	lifetime.tween_callback(tracer.queue_free)


func _equip_helmet() -> void:
	var crown: CylinderMesh = CylinderMesh.new()
	crown.top_radius = 0.19
	crown.bottom_radius = 0.255
	crown.height = 0.19
	crown.radial_segments = 8
	crown.rings = 0
	var helm: MeshInstance3D = MeshInstance3D.new()
	helm.mesh = crown
	helm.material_override = BuildPalette.material(STEEL)
	helm.position = Vector3(0.0, 1.86, 0.0)
	_visual.rig.add_child(helm)
	BuildPalette.block(_visual.rig, Vector3(0.0, 1.775, 0.16), Vector3(0.48, 0.065, 0.23), STEEL)
	BuildPalette.block(_visual.rig, Vector3(0.0, 1.81, 0.282), Vector3(0.15, 0.08, 0.04), BuildPalette.ROPE)


func _equip_bow() -> void:
	var bow: Node3D = Node3D.new()
	bow.name = "Bow"
	bow.position = Vector3(-0.08, -0.49, 0.05)
	_visual.arm_left.add_child(bow)
	BuildPalette.block(bow, Vector3(0.0, 0.0, 0.0), Vector3(0.065, 0.30, 0.06), BuildPalette.FRESH_WOOD)
	for direction: float in [-1.0, 1.0]:
		var limb: MeshInstance3D = BuildPalette.block(bow, Vector3(0.0, 0.245 * direction, -0.067),
			Vector3(0.06, 0.29, 0.06), BuildPalette.FRESH_WOOD)
		limb.rotation.x = -0.55 * direction
	BuildPalette.block(bow, Vector3(0.0, 0.0, -0.13), Vector3(0.015, 0.73, 0.012), BuildPalette.ROPE)

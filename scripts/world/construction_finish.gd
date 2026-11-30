class_name ConstructionFinish
extends Node3D
## One short-lived effect at the finished work site.

const DURATION := 1.15

var footprint: Vector2
var team_color: Color
var upgraded: bool


static func play(visual: Node3D, size: Vector2, color: Color, upgrade: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var camera: Camera3D = visual.get_viewport().get_camera_3d()
	if not WorldDetail.near_camera(camera, visual.global_position, WorldDetail.AMBIENT_DISTANCE, size.length()):
		return
	var effect := ConstructionFinish.new()
	effect.name = "ConstructionFinish"
	effect.footprint = size
	effect.team_color = color
	effect.upgraded = upgrade
	effect.transform = visual.transform
	visual.get_parent().add_child(effect)

	var pop: Tween = visual.create_tween()
	var resting_scale: Vector3 = visual.scale
	visual.scale = resting_scale * Vector3(0.96, 0.86, 0.96)
	pop.tween_property(visual, "scale", resting_scale * Vector3(1.035, 1.13, 1.035), 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	pop.tween_property(visual, "scale", resting_scale, 0.29).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _ready() -> void:
	var radius: float = maxf(footprint.x, footprint.y) * 0.45
	var dust: CPUParticles3D = TownParticles.puffs(self, 18, 0.68, Color(0.82, 0.70, 0.52, 0.70), 1.0)
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3.UP
	dust.emission_ring_radius = radius
	dust.emission_ring_inner_radius = radius * 0.78
	dust.emission_ring_height = 0.16
	dust.position.y = 0.18
	dust.gravity = Vector3(0, 0.7, 0)
	dust.one_shot = true
	dust.explosiveness = 0.95
	if Settings.particles_enabled():
		dust.restart()

	var sparks: CPUParticles3D = TownParticles.puffs(self, 11, 0.72, Color(1.0, 0.84, 0.37), 0.24)
	sparks.emission_shape = dust.emission_shape
	sparks.emission_ring_axis = Vector3.UP
	sparks.emission_ring_radius = radius
	sparks.emission_ring_inner_radius = radius * 0.84
	sparks.emission_ring_height = 0.2
	sparks.position.y = 0.65
	sparks.initial_velocity_min = 2.2
	sparks.initial_velocity_max = 4.1
	sparks.spread = 25.0
	sparks.gravity = Vector3(0, -2, 0)
	sparks.one_shot = true
	sparks.explosiveness = 0.84
	if Settings.particles_enabled():
		sparks.restart()

	var lifetime: Tween = create_tween()
	lifetime.tween_interval(DURATION)
	lifetime.tween_callback(queue_free)
	if upgraded and not Settings.reduce_motion:
		_raise_banner(radius)
		_sweep(radius)


func _raise_banner(radius: float) -> void:
	var standard := Node3D.new()
	standard.position = Vector3(-0.4, 0.08, radius)
	add_child(standard)
	MeshKit.banner(standard, Vector3.ZERO, team_color.lightened(0.14), 3.5)
	standard.scale.y = 0.06
	var raise: Tween = standard.create_tween()
	raise.tween_property(standard, "scale:y", 1.0, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	raise.tween_interval(0.35)
	raise.tween_property(standard, "scale:y", 0.06, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)


func _sweep(radius: float) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.09
	mesh.outer_radius = radius + 0.09
	mesh.rings = 28
	mesh.ring_segments = 6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(1.0, 0.66, 0.25, 0.70)
	mesh.material = material
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.22
	add_child(ring)
	var sweep: Tween = ring.create_tween().set_parallel()
	sweep.tween_property(ring, "position:y", 3.9, 0.68).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	sweep.tween_property(ring, "scale", Vector3.ONE * 1.24, 0.68)
	sweep.tween_property(material, "albedo_color:a", 0.0, 0.68)

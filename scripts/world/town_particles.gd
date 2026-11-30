class_name TownParticles
extends RefCounted
## Small, shadowless CPU emitters shared by town effects in GL Compatibility.

static var _puff_mesh: QuadMesh


class Chimney extends CPUParticles3D:
	const FULL_COUNT := 7
	var _elapsed: float = 0.0

	func _process(delta: float) -> void:
		_elapsed += delta
		if _elapsed < WorldDetail.AMBIENT_INTERVAL:
			return
		_elapsed = fmod(_elapsed, WorldDetail.AMBIENT_INTERVAL)
		update_detail()

	func update_detail() -> void:
		var near: bool = Settings.particles_enabled() and WorldDetail.near_camera(get_viewport().get_camera_3d(), global_position,
			WorldDetail.AMBIENT_DISTANCE, 5.0)
		if emitting != near:
			emitting = near
		visible = near

	func apply_quality() -> void:
		var desired: int = Settings.particle_count(FULL_COUNT)
		if amount != desired:
			amount = desired
		update_detail()


static func puffs(parent: Node3D, amount: int, lifetime: float, color: Color, size: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	_style_puffs(particles, amount, lifetime, color, size)
	parent.add_child(particles)
	return particles


static func _style_puffs(particles: CPUParticles3D, amount: int, lifetime: float, color: Color, size: float) -> void:
	if _puff_mesh == null:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.vertex_color_use_as_albedo = true
		material.albedo_texture = PlotFire.soft_texture()
		_puff_mesh = QuadMesh.new()
		_puff_mesh.material = material
	particles.emitting = false
	particles.amount = Settings.particle_count(amount)
	particles.lifetime = lifetime
	particles.mesh = _puff_mesh
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.fixed_fps = 20
	particles.scale_amount_min = size * 0.65
	particles.scale_amount_max = size
	particles.direction = Vector3.UP
	particles.gravity = Vector3(0.35, 0.45, 0.15)
	particles.initial_velocity_min = 0.35
	particles.initial_velocity_max = 0.8
	var fade := Gradient.new()
	var transparent := Color(color, 0.0)
	fade.set_color(0, transparent)
	fade.set_color(1, transparent)
	fade.add_point(0.16, color)
	particles.color_ramp = fade


static func chimney(parent: Node3D, outlet: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var smoke := Chimney.new()
	_style_puffs(smoke, Chimney.FULL_COUNT, 3.2, Color(0.63, 0.60, 0.56, 0.55), 0.74)
	smoke.fixed_fps = 12
	smoke.name = "ChimneySmoke"
	smoke.position = outlet
	smoke.spread = 15.0
	smoke.initial_velocity_min = 0.65
	smoke.initial_velocity_max = 1.2
	var spread := Curve.new()
	spread.add_point(Vector2(0, 0.45))
	spread.add_point(Vector2(1, 2.15))
	smoke.scale_amount_curve = spread
	parent.add_child(smoke)
	Settings.changed.connect(smoke.apply_quality)
	smoke.update_detail()


static func chimney_on_model(parent: Node3D, model: Node3D) -> void:
	var outlet: Node3D = model.find_child("ChimneyTop", true, false) as Node3D
	if outlet != null:
		chimney(parent, parent.to_local(outlet.global_position))

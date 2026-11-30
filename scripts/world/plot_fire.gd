class_name PlotFire
extends Node3D
## Fire on a burned (raided) plot, visual only (issue #139). Two stages:
## - "blaze": licking flames, rising smoke, embers and a flickering light;
## - "smoulder" after BLAZE_SECONDS: low flames, more and darker smoke and a
##   lingering coal glow, so a raid that moved on still reads as damage
##   until the plot is repaired.
## Charred ground with ash and glowing coals sits under both. Web-safe:
## CPUParticles3D with small counts, unshaded billboards, one small shadowless
## OmniLight3D (at most MAX_LIGHTS fires light up at once), no Forward+ bits.

const BLAZE_SECONDS := 25.0
const MAX_LIGHTS := 6

## Footprint (metres) the fire spreads over: 7 for fields, ~3 for buildings.
@export var size: float = 7.0
## Seconds since the plot burned (TownVisual keeps it across rebuilds).
@export var age: float = 0.0

var stage: String = ""
var flames: CPUParticles3D
var smoke: CPUParticles3D
var embers: CPUParticles3D
var light: OmniLight3D
var _coal_mat: StandardMaterial3D
var _t: float = 0.0
var _seed: float = 0.0
var _visibility_wait: float = 0.0
var _near: bool = true

static var lights_in_use: int = 0
static var _soft: Texture2D
static var _billboard_materials: Dictionary[bool, StandardMaterial3D] = {}


func _ready() -> void:
	_seed = float(hash(get_path()) % 1000) * 0.37
	_build_ground()
	flames = _particles("Flames", 0.0)
	smoke = _particles("Smoke", 0.0)
	embers = _particles("Embers", 0.0)
	_style_flames()
	_style_smoke()
	_style_embers()
	if lights_in_use < MAX_LIGHTS:
		lights_in_use += 1
		light = OmniLight3D.new()
		light.name = "FireLight"
		light.light_color = Color(1.0, 0.55, 0.22)
		light.shadow_enabled = false
		light.position = Vector3(0, 1.2, 0)
		add_child(light)
	Settings.changed.connect(_apply_quality)
	_update_visibility()
	set_stage("blaze" if age < BLAZE_SECONDS else "smoulder")


func _exit_tree() -> void:
	if light != null:
		lights_in_use = maxi(0, lights_in_use - 1)
		light = null


## Soft round sprite shared by every fire particle.
static func soft_texture() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_soft = tex
	return _soft


static func _billboard(additive: bool) -> StandardMaterial3D:
	if _billboard_materials.has(additive):
		return _billboard_materials[additive]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft_texture()
	m.no_depth_test = false
	m.disable_receive_shadows = true
	_billboard_materials[additive] = m
	return m


func _particles(p_name: String, quad: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = p_name
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := QuadMesh.new()
	mesh.size = Vector2(maxf(quad, 0.1), maxf(quad, 0.1))
	p.mesh = mesh
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.local_coords = false
	add_child(p)
	return p


static func _ramp(colors: Array[Color], offsets: Array[float]) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	return g


static func _curve(points: Array[Vector2]) -> Curve:
	var c := Curve.new()
	for pt: Vector2 in points:
		c.add_point(pt)
	return c


func _style_flames() -> void:
	(flames.mesh as QuadMesh).size = Vector2(1.1, 1.4) * clampf(size / 7.0, 0.5, 1.0)
	(flames.mesh as QuadMesh).material = _billboard(true)
	flames.emission_box_extents = Vector3(size * 0.32, 0.1, size * 0.32)
	flames.direction = Vector3.UP
	flames.spread = 12.0
	flames.gravity = Vector3(0, 1.6, 0)
	flames.initial_velocity_min = 0.6
	flames.initial_velocity_max = 1.4
	flames.damping_min = 0.5
	flames.damping_max = 1.0
	flames.scale_amount_min = 0.7
	flames.scale_amount_max = 1.3
	flames.scale_amount_curve = _curve([Vector2(0, 0.5), Vector2(0.25, 1.0), Vector2(1, 0.1)])
	flames.color_ramp = _ramp([Color(1.0, 0.95, 0.7, 0.9), Color(1.0, 0.62, 0.18, 0.85), Color(0.85, 0.22, 0.05, 0.55), Color(0.3, 0.05, 0.02, 0.0)],
		[0.0, 0.25, 0.6, 1.0])
	flames.angle_min = -30.0
	flames.angle_max = 30.0


func _style_smoke() -> void:
	(smoke.mesh as QuadMesh).size = Vector2(1.8, 1.8) * clampf(size / 7.0, 0.6, 1.0)
	(smoke.mesh as QuadMesh).material = _billboard(false)
	smoke.emission_box_extents = Vector3(size * 0.3, 0.3, size * 0.3)
	smoke.position = Vector3(0, 1.0, 0)
	smoke.direction = Vector3.UP
	smoke.spread = 18.0
	# A light breeze leans the column.
	smoke.gravity = Vector3(0.45, 0.5, 0.25)
	smoke.initial_velocity_min = 0.9
	smoke.initial_velocity_max = 1.7
	smoke.damping_min = 0.2
	smoke.damping_max = 0.4
	smoke.scale_amount_min = 0.8
	smoke.scale_amount_max = 1.4
	smoke.scale_amount_curve = _curve([Vector2(0, 0.4), Vector2(1, 2.4)])
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	smoke.angular_velocity_min = -20.0
	smoke.angular_velocity_max = 20.0


func _style_embers() -> void:
	(embers.mesh as QuadMesh).size = Vector2(0.14, 0.14)
	(embers.mesh as QuadMesh).material = _billboard(true)
	embers.emission_box_extents = Vector3(size * 0.3, 0.2, size * 0.3)
	embers.position = Vector3(0, 0.4, 0)
	embers.direction = Vector3.UP
	embers.spread = 35.0
	embers.gravity = Vector3(0.3, 0.4, 0.1)
	embers.initial_velocity_min = 1.8
	embers.initial_velocity_max = 3.6
	embers.damping_min = 0.6
	embers.damping_max = 1.2
	embers.tangential_accel_min = -1.5
	embers.tangential_accel_max = 1.5
	embers.color_ramp = _ramp([Color(1.0, 0.9, 0.5, 1.0), Color(1.0, 0.45, 0.1, 0.9), Color(0.6, 0.1, 0.02, 0.0)], [0.0, 0.5, 1.0])


## "blaze" or "smoulder": retunes the emitters and the light.
func set_stage(s: String) -> void:
	if s == stage:
		return
	stage = s
	var blaze: bool = s == "blaze"
	_apply_quality()
	flames.lifetime = 0.9 if blaze else 0.6
	flames.scale_amount_max = 1.3 if blaze else 0.7
	flames.gravity = Vector3(0, 1.6 if blaze else 0.7, 0)
	smoke.lifetime = 3.2 if blaze else 4.5
	smoke.color_ramp = _ramp([Color(0.25, 0.22, 0.2, 0.0), Color(0.22, 0.2, 0.19, 0.5 if blaze else 0.6), Color(0.45, 0.43, 0.42, 0.0)], [0.0, 0.2, 1.0]) if blaze \
		else _ramp([Color(0.35, 0.33, 0.32, 0.0), Color(0.4, 0.38, 0.37, 0.55), Color(0.6, 0.6, 0.6, 0.0)], [0.0, 0.25, 1.0])
	embers.lifetime = 1.8 if blaze else 1.2
	for p: CPUParticles3D in [flames, smoke, embers]:
		# Start mid-cycle so a rebuilt plot does not "ignite" from nothing.
		p.preprocess = p.lifetime
		if _near:
			p.restart()
	if light != null:
		light.omni_range = size * (1.0 if blaze else 0.65)
	if _coal_mat != null:
		_coal_mat.albedo_color = Color(1.0, 0.42, 0.1) if blaze else Color(0.85, 0.25, 0.06)


func _apply_quality() -> void:
	var blaze: bool = stage == "blaze"
	var k: float = clampf(size / 7.0, 0.45, 1.0)
	_set_amount(flames, maxi(4, roundi((18.0 if blaze else 7.0) * k)))
	_set_amount(smoke, maxi(4, roundi((10.0 if blaze else 14.0) * k)))
	_set_amount(embers, maxi(2, roundi((10.0 if blaze else 4.0) * k)))


static func _set_amount(particles: CPUParticles3D, full_count: int) -> void:
	var desired: int = Settings.particle_count(full_count)
	if particles.amount != desired:
		particles.amount = desired


func _update_visibility() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	_near = Settings.particles_enabled() and WorldDetail.near_camera(camera, global_position, WorldDetail.AMBIENT_DISTANCE, size + 8.0)
	for particles: CPUParticles3D in [flames, smoke, embers]:
		particles.visible = _near
		if particles.emitting != _near:
			if _near:
				particles.restart()
			else:
				particles.emitting = false
	if light != null:
		light.visible = _near


func _process(delta: float) -> void:
	_t += delta
	age += delta
	if stage == "blaze" and age >= BLAZE_SECONDS:
		set_stage("smoulder")
	_visibility_wait -= delta
	if _visibility_wait <= 0.0:
		_update_visibility()
		_visibility_wait = WorldDetail.AMBIENT_INTERVAL
	if not _near:
		return
	# Layered sines read as an irregular flicker without random noise per frame.
	var f: float = 0.0 if Settings.reduce_motion else 0.55 * sin(_t * 11.0 + _seed) + 0.3 * sin(_t * 17.3 + _seed * 2.0) + 0.15 * sin(_t * 31.0)
	var blaze: bool = stage == "blaze"
	if light != null:
		light.light_energy = (1.6 if blaze else 0.55) + (0.45 if blaze else 0.2) * f
		light.position.y = 1.2 + 0.08 * f
	if _coal_mat != null:
		var glow: float = 0.75 + 0.25 * sin(_t * (3.0 if blaze else 1.6) + _seed)
		_coal_mat.albedo_color.a = glow


## Charred ground: a scorched base, irregular ash and soot patches, and a few
## glowing coals that pulse (shared material, one update per fire).
func _build_ground() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name) + roundi(size * 10.0)
	var half: float = size / 2.0
	MeshKit.box(self, Vector3(size, 0.1, size), Vector3(0, 0.05, 0), Color(0.09, 0.075, 0.065))
	for i: int in 7:
		var s := Vector3(rng.randf_range(0.8, 2.2) * size / 7.0, 0.04, rng.randf_range(0.6, 1.8) * size / 7.0)
		var p := Vector3(rng.randf_range(-half * 0.7, half * 0.7), 0.11 + 0.005 * i, rng.randf_range(-half * 0.7, half * 0.7))
		var c: Color = Color(0.3, 0.28, 0.26) if i % 3 == 0 else Color(0.05, 0.045, 0.04)
		MeshKit.box(self, s, p, c, rng.randf() * TAU)
	_coal_mat = StandardMaterial3D.new()
	_coal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_coal_mat.albedo_color = Color(1.0, 0.42, 0.1)
	for i: int in 6:
		var coal: MeshInstance3D = MeshKit.box(self, Vector3(0.35, 0.08, 0.3) * rng.randf_range(0.7, 1.4),
			Vector3(rng.randf_range(-half * 0.6, half * 0.6), 0.14, rng.randf_range(-half * 0.6, half * 0.6)), Color.ORANGE, rng.randf() * TAU)
		coal.material_override = _coal_mat

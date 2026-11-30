class_name CombatFx
extends Node3D
## Scene-wide pools shared by visible fights. Particle MultiMeshes keep the
## same rendering budget on quiet roads and crowded battlefields.

signal casualty_visible(battle: Engagement, soldier: BattleSim.Soldier)

const PROJECTILE_CAP := 64 # Per projectile kind across the map.
const DUST_CAP := 96
const SPARK_CAP := 48
const FLASH_CAP := 32
const STREAK_CAP := 32
const SMOKE_CAP := 64
const CASUALTY_CAP := 24
const FLAG_CAP := 4
const FALL_TIME := 0.38
const BODY_LIFETIME := 1.7
const FLAG_LIFETIME := 2.4
const HIT_BURSTS: Array[int] = [2, 4, 6] # Per effect between rendered frames.
const PROJECTILE_COLORS := {
	"arrow": Color(1.0, 0.91, 0.62),
	"bolt": Color(0.82, 0.84, 0.92),
	"sling": Color(0.72, 0.67, 0.55),
	"stone": Color(0.52, 0.48, 0.42),
}

enum Cue { CLASH, ARROW, SLING, COUNTER, SHIELD, FALL, COMMANDER }
enum Impact { HIT, COUNTER, VOLLEY, SHIELD, RESISTED }

class Particle:
	var battle_id: int = -1
	var born: float = 0.0
	var lifetime: float = 0.0
	var origin: Vector3
	var velocity: Vector3
	var size: float
	var tint: Color


class ParticleBatch:
	var instances: MultiMesh
	var slots: Array[Particle] = []
	var serial: int = 0
	var gravity: float
	var active: bool = false

	func _init(parent: Node3D, label: String, mesh: Mesh, capacity: int, acceleration: float) -> void:
		instances = CombatFx._batch(parent, label, mesh, capacity, Color.WHITE, true)
		gravity = acceleration
		for i: int in capacity:
			slots.append(Particle.new())

	func emit(battle_id: int, at: Vector3, now: float, count: int, size: float,
			lift: float, life: float, tint: Color, direction: Vector3 = Vector3.ZERO) -> void:
		if not Settings.particles_enabled():
			return
		for index: int in Settings.particle_count(slots.size()):
			var p: Particle = slots[index]
			if p.lifetime > now - p.born:
				continue
			# Spread successive particles evenly with a deterministic variation in speed.
			var angle: float = serial * 2.399963
			var spread: float = 0.45 + 0.1 * (serial % 7)
			active = true
			p.battle_id = battle_id
			p.born = now
			p.lifetime = life * (0.78 + 0.23 * spread)
			p.origin = at
			p.velocity = Vector3(cos(angle) * size, lift * spread, sin(angle) * size) * spread
			if direction != Vector3.ZERO:
				p.origin += Vector3(cos(angle), 0.2 * sin(angle), sin(angle)) * spread - direction * 0.7
				p.velocity = direction * (10.0 + 4.0 * spread)
			p.size = size * (0.30 + 0.4 * spread)
			p.tint = tint
			serial += 1
			count -= 1
			if count <= 0:
				break

	func draw(now: float, streaks: bool = false) -> void:
		if not active:
			return
		if not Settings.particles_enabled():
			clear()
			instances.visible_instance_count = 0
			return
		var used: int = 0
		for index: int in Settings.particle_count(slots.size()):
			var p: Particle = slots[index]
			var age: float = now - p.born
			if age >= p.lifetime:
				continue
			var k: float = age / p.lifetime
			var pos: Vector3 = p.origin + p.velocity * age + Vector3(0.0, gravity * age * age, 0.0)
			pos.y = maxf(pos.y, 0.12)
			var scale: Vector3 = Vector3.ONE * p.size * lerpf(0.55, 1.55, k)
			if gravity < 0.0:
				scale *= Vector3(0.28, 1.8, 0.28) * (1.0 - 0.55 * k)
			var tint: Color = p.tint
			tint.a *= (1.0 - k) * (1.0 - k)
			var basis := Basis(Vector3.FORWARD, p.velocity.x * 0.23)
			if streaks:
				basis = Basis.looking_at(p.velocity)
				scale *= Vector3(0.12, 0.12, 3.2)
			instances.set_instance_transform(used, Transform3D(basis.scaled_local(scale), pos))
			instances.set_instance_color(used, tint)
			used += 1
		instances.visible_instance_count = used
		active = used > 0

	func clear(battle_id: int = -1) -> void:
		if not active:
			return
		for p: Particle in slots:
			if battle_id < 0 or p.battle_id == battle_id:
				p.lifetime = 0.0


class Casualty:
	var battle_id: int = -1
	var born: float = 0.0
	var figure: MeshInstance3D
	var material: StandardMaterial3D
	var origin: Vector3
	var heading: Basis
	var ground_offset: Vector2


class Flag:
	var battle_id: int = -1
	var born: float = 0.0
	var root: Node3D
	var cloth: MeshInstance3D
	var ground: Vector3


var _time: float = 0.0
var _projectiles: Dictionary[String, MultiMesh] = {}
var _projectile_counts: Dictionary[String, int] = {}
var _dust: ParticleBatch
var _sparks: ParticleBatch
var _flashes: ParticleBatch
var _streaks: ParticleBatch
var _smoke: ParticleBatch
var _casualties: Array[Casualty] = []
var _flags: Array[Flag] = []
var _fallen_flags: Array[Flag] = []
var _next_cue := PackedFloat32Array()
var _hit_bursts := PackedInt32Array()
var _event_battles: Dictionary[int, Engagement] = {}


func _ready() -> void:
	_next_cue.resize(Cue.size())
	_hit_bursts.resize(Impact.size())
	for kind: String in PROJECTILE_COLORS:
		_projectiles[kind] = _batch(self, "Projectiles_" + kind, _projectile_mesh(kind),
				PROJECTILE_CAP, PROJECTILE_COLORS[kind])
		_projectile_counts[kind] = 0
	_dust = ParticleBatch.new(self, "Dust", _pebble(0.75), DUST_CAP, 0.0)
	var chip := BoxMesh.new()
	_sparks = ParticleBatch.new(self, "Sparks", chip, SPARK_CAP, -6.0)
	_flashes = ParticleBatch.new(self, "ShieldFlashes", _pebble(0.75), FLASH_CAP, 0.0)
	_streaks = ParticleBatch.new(self, "VolleyStreaks", chip, STREAK_CAP, 0.0)
	_smoke = ParticleBatch.new(self, "DefeatSmoke", _pebble(0.75), SMOKE_CAP, 0.0)
	for i: int in FLAG_CAP:
		_flags.append(_make_flag("VictoryFlag%d" % i))
		_fallen_flags.append(_make_flag("CommanderFlag%d" % i, 0.66))
	Game.combat_hit.connect(_on_hit)
	Game.combat_casualty.connect(_on_casualty)
	Game.combat_rout.connect(_on_rout)
	Game.commander_down.connect(_on_commander_down)


func _free_casualty() -> Casualty:
	var cap: int = Settings.particle_count(CASUALTY_CAP)
	for i: int in mini(cap, _casualties.size()):
		if not _casualties[i].figure.visible:
			return _casualties[i]
	if _casualties.size() >= cap:
		return null
	var c := Casualty.new()
	c.figure = MeshInstance3D.new()
	c.figure.name = "Casualty%d" % _casualties.size()
	c.figure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.figure.hide()
	c.material = StandardMaterial3D.new()
	c.material.vertex_color_use_as_albedo = true
	c.material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	c.figure.material_override = c.material
	add_child(c.figure)
	_casualties.append(c)
	return c


func _make_flag(label: String, size: float = 1.0) -> Flag:
	var f := Flag.new()
	f.root = Node3D.new()
	f.root.name = label
	f.root.scale = Vector3.ONE * size
	MeshKit.cylinder(f.root, 0.11, 5.5, Vector3(0, 2.75, 0), Palette.WOOD_DARK, 5)
	f.cloth = MeshKit.box(f.root, Vector3(2.6, 1.45, 0.10), Vector3(1.27, 4.55, 0), Color.WHITE)
	MeshKit.box(f.root, Vector3(2.6, 0.12, 0.14), Vector3(1.27, 3.87, 0), Palette.WHEAT)
	for part: MeshInstance3D in f.root.get_children():
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.root.hide()
	add_child(f.root)
	return f


func begin_frame(delta: float) -> void:
	_time += delta
	for kind: String in _projectile_counts:
		_projectile_counts[kind] = 0
	_hit_bursts.fill(0)
	_event_battles.clear()


func add_projectiles(e: Engagement, tick_offset: float) -> void:
	if Settings.reduce_motion:
		return
	var cap: int = Settings.particle_count(PROJECTILE_CAP)
	for pr: BattleSim.Projectile in e.sim.projectiles:
		var kind: String = "sling" if pr.shooter_unit == "slinger" else pr.kind
		var count: int = _projectile_counts.get(kind, PROJECTILE_CAP)
		if count >= cap:
			continue
		_projectiles[kind].set_instance_transform(count, _flight(e, pr, kind, tick_offset))
		_projectile_counts[kind] = count + 1


func end_frame() -> void:
	for kind: String in _projectiles:
		_projectiles[kind].visible_instance_count = _projectile_counts[kind]
	if Settings.reduce_motion:
		_dust.clear()
		_sparks.clear()
		_flashes.clear()
		_streaks.clear()
		_smoke.clear()
	_dust.draw(_time)
	_sparks.draw(_time)
	_flashes.draw(_time)
	_streaks.draw(_time, true)
	_smoke.draw(_time)
	for c: Casualty in _casualties:
		if c.figure.visible:
			_draw_casualty(c)
	for f: Flag in _flags:
		if f.root.visible:
			_draw_flag(f)
	for f: Flag in _fallen_flags:
		if not f.root.visible:
			continue
		var age: float = _time - f.born
		var tip: float = 1.0 if Settings.reduce_motion else smoothstep(0.0, FALL_TIME, age)
		f.root.rotation.x = tip * PI * 0.5
		f.root.visible = age < FLAG_LIFETIME


## The signals arrive during BattleSim's tick, before its final view can be removed.
func _event_battle(battle_id: int, at: Vector3) -> Engagement:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if not _event_battles.has(battle_id):
		var e: Engagement = Game.engagement(battle_id)
		if e == null or Game.view_far(e) or not Game.engagement_visible(e, Game.PLAYER_TOWN) \
				or not WorldDetail.near_camera(camera, e.center, WorldDetail.BATTLE_FX_DISTANCE, WorldDetail.BATTLE_VIEW_RADIUS):
			e = null
		_event_battles[battle_id] = e
	var battle: Engagement = _event_battles[battle_id]
	if battle == null or not WorldDetail.near_camera(camera, at, WorldDetail.BATTLE_FX_DISTANCE, 3.0):
		return null
	return battle


static func impact_for_tag(tag: String, was_counter: bool = false) -> Impact:
	match tag:
		"counter": return Impact.COUNTER
		"volley": return Impact.VOLLEY
		"shield_wall": return Impact.SHIELD
		"resisted": return Impact.RESISTED
	return Impact.COUNTER if was_counter else Impact.HIT


func _on_hit(battle_id: int, attacker: int, _defender: int, unit: String, _damage: float,
		was_counter: bool, tag: String, at: Vector3) -> void:
	var kind: Impact = impact_for_tag(tag, was_counter)
	if _hit_bursts[kind] >= HIT_BURSTS[Settings.graphics_quality]:
		return
	var e: Engagement = _event_battle(battle_id, at)
	if e == null:
		return
	_hit_bursts[kind] += 1
	var point: Vector3 = at + Vector3.UP
	match kind:
		Impact.COUNTER:
			var melee: bool = Defs.unit(unit).get("class") == "infantry"
			if melee:
				cue(Cue.COUNTER)
			if not Settings.reduce_motion:
				_sparks.emit(battle_id, point, _time, Settings.particle_count(8 if melee else 4),
					1.25, 4.5, 0.35, Color(1.0, 0.69, 0.2, 0.95))
		Impact.VOLLEY:
			cue(Cue.SLING if unit == "slinger" else Cue.ARROW)
			if not Settings.reduce_motion:
				var direction: Vector3 = -e.fwd if attacker == Engagement.GARRISON_KEY \
					or e.sides[1].any(func(a: Army) -> bool: return a.id == attacker) else e.fwd
				_streaks.emit(battle_id, point, _time, Settings.particle_count(5), 1.0,
					0.0, 0.24, Color(1.0, 0.91, 0.62, 0.9), direction)
		Impact.SHIELD:
			cue(Cue.SHIELD)
			if not Settings.reduce_motion:
				_flashes.emit(battle_id, point, _time, Settings.particle_count(5), 1.2,
					0.4, 0.24, Color(0.30, 0.65, 1.0, 0.85))
		Impact.RESISTED:
			cue(Cue.SHIELD)
			if not Settings.reduce_motion:
				_flashes.emit(battle_id, point, _time, Settings.particle_count(2), 0.8,
					0.2, 0.20, Color(0.73, 0.74, 0.77, 0.65))
		Impact.HIT:
			hit(battle_id, point)


func _on_casualty(battle_id: int, _killer: int, victim: int, _killer_unit: String,
		victim_unit: String, at: Vector3) -> void:
	var battle: Engagement = _event_battle(battle_id, at)
	if battle == null:
		return
	cue(Cue.FALL)
	# The casualty signal carries ground coordinates. Recover the figure's
	# facing and height from the soldier already marked dead on this tick.
	var local: Vector2 = battle.to_local(at)
	for s: BattleSim.Soldier in battle.sim.soldiers:
		if s.alive or s.since_death != 0.0 or s.army_id != victim or s.unit != victim_unit \
				or s.pos.distance_squared_to(local) > 0.00001:
			continue
		at = battle.soldier_world(s)
		casualty_visible.emit(battle, s)
		break
	dust(battle_id, at, 5, 1.1)


func _on_rout(battle_id: int, _army: int, _unit: String, at: Vector3) -> void:
	if _event_battle(battle_id, at) != null:
		dust(battle_id, at, 6, 1.2)


func _on_commander_down(battle_id: int, army_id: int, _killed: bool, at: Vector3) -> void:
	if _event_battle(battle_id, at) == null:
		return
	cue(Cue.COMMANDER)
	for f: Flag in _fallen_flags:
		if f.root.visible:
			continue
		var army: Army = Game.army(army_id)
		var home: Town = Game.town(army.origin) if army != null else null
		var tint: Color = home.color if home != null else Palette.WHEAT
		f.battle_id = battle_id
		f.born = _time
		f.ground = at
		f.root.position = at + Vector3.UP * 0.10
		f.root.rotation.x = PI * 0.5 if Settings.reduce_motion else 0.0
		f.cloth.material_override = MeshKit.material(tint)
		f.root.show()
		return


func hit(battle_id: int, at: Vector3) -> void:
	if not Settings.reduce_motion:
		_sparks.emit(battle_id, at, _time, Settings.particle_count(4), 1.05, 4.5, 0.35, Color(1.0, 0.82, 0.38, 0.95))


func dust(battle_id: int, at: Vector3, amount: int, size: float) -> void:
	if not Settings.reduce_motion:
		_dust.emit(battle_id, at, _time, Settings.particle_count(amount), size, 1.0, 1.25, Color(0.64, 0.54, 0.39, 0.60))


func fall(battle_id: int, mesh: Mesh, at: Vector3, heading: Basis, tint: Color) -> void:
	var c: Casualty = _free_casualty()
	if c == null:
		return
	c.battle_id = battle_id
	c.born = _time
	c.figure.mesh = mesh
	c.origin = at
	c.heading = heading
	var bounds: AABB = mesh.get_aabb()
	c.ground_offset = Vector2(-bounds.position.y, -bounds.position.z)
	c.material.albedo_color = tint.darkened(0.28)
	_draw_casualty(c)


func resolve(winner_at: Vector3, loser_at: Vector3, tint: Color) -> void:
	if not Settings.reduce_motion:
		_smoke.emit(-1, loser_at, _time, Settings.particle_count(16), 2.5, 4.6, FLAG_LIFETIME, Color(0.23, 0.22, 0.20, 0.78))
	for f: Flag in _flags:
		if f.root.visible:
			continue
		f.born = _time
		f.ground = winner_at
		f.cloth.material_override = MeshKit.material(tint.lightened(0.14))
		_draw_flag(f)
		break


func cue(kind: Cue) -> void:
	if _time < _next_cue[kind]:
		return
	match kind:
		Cue.CLASH:
			_next_cue[kind] = _time + 0.24
			Sfx.clash()
		Cue.ARROW:
			_next_cue[kind] = _time + 0.48
			Sfx.arrow_volley()
		Cue.SLING:
			_next_cue[kind] = _time + 0.45
			Sfx.sling_whoosh()
		Cue.COUNTER:
			_next_cue[kind] = _time + 0.35
			Sfx.combat_impact(Sfx.counter_stream)
		Cue.SHIELD:
			_next_cue[kind] = _time + 0.42
			Sfx.combat_impact(Sfx.shield_stream)
		Cue.FALL:
			_next_cue[kind] = _time + 0.50
			Sfx.combat_impact(Sfx.fall_stream)
		Cue.COMMANDER:
			_next_cue[kind] = _time + 0.75
			Sfx.combat_impact(Sfx.commander_down_stream)


func clear_battle(battle_id: int = -1) -> void:
	_dust.clear(battle_id)
	_sparks.clear(battle_id)
	_flashes.clear(battle_id)
	_streaks.clear(battle_id)
	for f: Flag in _fallen_flags:
		if battle_id < 0 or f.battle_id == battle_id:
			f.root.hide()
	for c: Casualty in _casualties:
		if battle_id < 0 or c.battle_id == battle_id:
			c.figure.hide()
			c.figure.mesh = null
	if battle_id < 0:
		_event_battles.clear()
		_smoke.clear()
		for f: Flag in _flags:
			f.root.hide()
		_next_cue.fill(0.0)


func _draw_casualty(c: Casualty) -> void:
	var age: float = _time - c.born
	if age >= BODY_LIFETIME:
		c.figure.hide()
		c.figure.mesh = null
		return
	var tip: float = 1.0 if Settings.reduce_motion else smoothstep(0.0, FALL_TIME, age)
	var basis: Basis = c.heading * Basis(Vector3.RIGHT, -PI * 0.5 * tip)
	var shift := Vector3(0.0, lerpf(c.ground_offset.x, c.ground_offset.y + 0.04, tip), 0.0)
	shift += c.heading.z * (-0.33 * tip)
	c.figure.transform = Transform3D(basis, c.origin + shift)
	c.material.albedo_color.a = 1.0 - smoothstep(0.52, BODY_LIFETIME, age)
	c.figure.show()


func _draw_flag(f: Flag) -> void:
	var age: float = _time - f.born
	f.root.visible = age < FLAG_LIFETIME
	if Settings.reduce_motion:
		f.root.position = f.ground
		f.root.scale = Vector3.ONE
		f.root.rotation.y = 0.0
		return
	var rise: float = 1.0 - pow(1.0 - clampf(age / 0.29, 0.0, 1.0), 3.0)
	var leave: float = smoothstep(FLAG_LIFETIME - 0.34, FLAG_LIFETIME, age)
	f.root.position = f.ground + Vector3(0, sin(rise * PI) * 1.3 - 2.0 * leave, 0)
	f.root.scale = Vector3.ONE * maxf(0.05, (0.18 + rise * 0.82) * (1.0 - leave))
	f.root.rotation.y = sin(age * 5.0) * 0.30


static func _flight(e: Engagement, pr: BattleSim.Projectile, kind: String, offset: float) -> Transform3D:
	var k: float = clampf((pr.t + offset) / pr.duration, 0.0, 1.0)
	var launch_height: float = 1.35 + (e.wall_height if pr.from_wall else 0.0)
	var target_height: float = 0.35
	if pr.hit:
		target_height = 1.0 + (e.wall_height if pr.target != null and pr.target.on_wall else 0.0)
	var start: Vector3 = e.to_world(pr.from) + Vector3.UP * launch_height
	var end: Vector3 = e.to_world(pr.to) + Vector3.UP * target_height
	var arc_ratio: float = 0.19 if kind == "stone" else (0.14 if kind == "sling" else 0.09)
	var arc: float = 0.45 + start.distance_to(end) * arc_ratio
	var pos: Vector3 = start.lerp(end, k) + Vector3.UP * (4.0 * arc * k * (1.0 - k))
	var direction: Vector3 = end - start + Vector3.UP * (4.0 * arc * (1.0 - 2.0 * k))
	if direction.length_squared() < 0.0001:
		direction = e.fwd
	var up: Vector3 = Vector3.UP if absf(direction.normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	return Transform3D(Basis.looking_at(direction, up), pos)


static func _projectile_mesh(kind: String) -> Mesh:
	match kind:
		"sling":
			return _pebble(0.18)
		"stone":
			return _pebble(0.36)
	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.095, 0.095, 1.55 if kind == "arrow" else 1.05)
	return shaft


static func _pebble(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 1.65
	mesh.radial_segments = 5
	mesh.rings = 2
	return mesh


static func _batch(parent: Node3D, label: String, mesh: Mesh, count: int, tint: Color,
		particles: bool = false) -> MultiMesh:
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = particles
	multi.mesh = mesh
	multi.instance_count = count
	multi.visible_instance_count = 0
	instance.multimesh = multi
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if particles:
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	instance.material_override = mat
	parent.add_child(instance)
	return multi

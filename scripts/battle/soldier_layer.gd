extends Node3D
## Draws every infantry and ranged soldier of a BattleSim with a handful of
## shared MultiMeshes (body, legs, head, shield, weapon), so 160 soldiers
## cost a few draw calls in the web build. Procedural animation: bob while
## walking, lunge on attack, flinch when hit, fall over and stay down.

const PARTS: Array[String] = ["legs", "body", "head", "helmet", "shield", "weapon"]
const SKIN := Color(0.93, 0.76, 0.6)
const STEEL := Color(0.72, 0.74, 0.78)
const WOOD := Color(0.5, 0.34, 0.18)

var sim: BattleSim
var colors: Array[Color] = [Color(0.2, 0.4, 0.85), Color(0.62, 0.32, 0.18)]
var _mm: Dictionary = {}
var _soldiers: Array = []


func setup(p_sim: BattleSim, attacker_color: Color, defender_color: Color) -> void:
	sim = p_sim
	colors = [attacker_color, defender_color]
	_soldiers.clear()
	for s: BattleSim.Soldier in sim.soldiers:
		if not s.siege:
			_soldiers.append(s)
	for part: String in PARTS:
		var mmi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _mesh(part)
		mm.instance_count = _soldiers.size()
		mmi.multimesh = mm
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.9
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if part != "body" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mmi)
		_mm[part] = mm
	refresh()


static func _mesh(part: String) -> Mesh:
	match part:
		"legs":
			var b := BoxMesh.new()
			b.size = Vector3(0.46, 0.5, 0.3)
			return b
		"body":
			var b := BoxMesh.new()
			b.size = Vector3(0.6, 0.66, 0.38)
			return b
		"head":
			var s := SphereMesh.new()
			s.radius = 0.19
			s.height = 0.38
			s.radial_segments = 8
			s.rings = 4
			return s
		"helmet":
			var c := CylinderMesh.new()
			c.top_radius = 0.08
			c.bottom_radius = 0.22
			c.height = 0.2
			c.radial_segments = 8
			return c
		"shield":
			var c := CylinderMesh.new()
			c.top_radius = 0.3
			c.bottom_radius = 0.3
			c.height = 0.06
			c.radial_segments = 10
			return c
		_:
			var b := BoxMesh.new()
			b.size = Vector3.ONE
			return b


## Sim plane (x, y) -> world (x, 0, -y).
static func to_world(p: Vector2) -> Vector3:
	return Vector3(p.x, 0.0, -p.y)


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	if sim == null:
		return
	var t: float = sim.time
	for i: int in _soldiers.size():
		var s: BattleSim.Soldier = _soldiers[i]
		var base := Transform3D.IDENTITY
		var yaw: float = atan2(-s.facing.x, s.facing.y)
		base = base.rotated(Vector3.UP, yaw)
		var pos: Vector3 = to_world(s.pos)
		if s.on_wall:
			pos.y = 3.0
		var col: Color = colors[s.team]
		if s.alive:
			if s.moving:
				pos.y += absf(sin(t * 11.0 + s.id)) * 0.14
			# Lunge forward right after an attack, flinch back when hit.
			var lunge: float = maxf(0.0, 1.0 - s.since_attack * 4.0) * (0.35 if not s.ranged else 0.0)
			var flinch: float = maxf(0.0, 1.0 - s.since_hit * 6.0) * 0.15
			pos += Vector3(s.facing.x, 0.0, -s.facing.y) * (lunge - flinch)
			if s.since_hit < 0.12:
				col = col.lerp(Color.WHITE, 0.5)
		else:
			# Topple backwards over 0.4 s, then lie there.
			var fall: float = clampf(s.since_death / 0.4, 0.0, 1.0)
			base = base.rotated_local(Vector3.RIGHT, fall * PI * 0.5)
			pos.y += 0.15 * fall
			col = col.darkened(0.45)
		base.origin = pos
		_put(i, "legs", base, Vector3(0, 0.25, 0), col.darkened(0.4))
		_put(i, "body", base, Vector3(0, 0.83, 0), col)
		_put(i, "head", base, Vector3(0, 1.36, 0), SKIN if s.alive else SKIN.darkened(0.3))
		_put(i, "helmet", base, Vector3(0, 1.5, 0), STEEL)
		if s.ranged:
			# Bow / crossbow held in front.
			var bow := Transform3D(Basis.from_scale(Vector3(0.06, 1.0, 0.08)), Vector3(0.32, 0.95, -0.25))
			if s.projectile == "bolt":
				bow = Transform3D(Basis.from_scale(Vector3(0.6, 0.08, 0.5)), Vector3(0.1, 0.95, -0.4))
			_set_t(i, "weapon", base * bow, WOOD)
			_set_t(i, "shield", base * Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO), col)
		else:
			var length: float = 2.4 if s.spear else 0.9
			var w := Transform3D(Basis.from_scale(Vector3(0.07, 0.07, length)), Vector3(0.34, 0.9, -length * 0.4 + 0.2))
			_set_t(i, "weapon", base * w, WOOD if s.spear else STEEL)
			var sh := Transform3D(Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, 0.25), Vector3(-0.36, 0.85, -0.22))
			_set_t(i, "shield", base * sh, col.lightened(0.25))


func _put(i: int, part: String, base: Transform3D, offset: Vector3, col: Color) -> void:
	_set_t(i, part, base * Transform3D(Basis.IDENTITY, offset), col)


func _set_t(i: int, part: String, xf: Transform3D, col: Color) -> void:
	var mm: MultiMesh = _mm[part]
	mm.set_instance_transform(i, xf)
	mm.set_instance_color(i, col)

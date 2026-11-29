extends Node3D
## Draws the real-time map battles (docs/REDESIGN_ARMIES_UI.md 1.6-1.8): the
## 40 m engagement ring on the ground, a pulsing crossed-swords marker, a
## tug-of-war strength bar, every soldier in one MultiMesh per unit type per
## team (hit flash white, the dead tip over and sink away; archers stand on
## the wall top in a siege, rams lunge at the gate), pooled projectiles on a
## ballistic arc (hidden for far / 5 Hz fights), breach dust, the Town Hall
## capture ring, plus the raid progress ring over looted fields and the faint
## outskirts border of each town in the owner's tint.
## Reads Game and holds no game state.

const SOLDIER_SIZE := Vector3(0.6, 1.7, 0.6)
const MODEL_TURN := Basis(Vector3.UP, PI)
## Crowds can use their imported lower-detail meshes closer to the camera.
const COMBAT_MODEL_LOD_BIAS := 0.25
const COMBAT_MODEL_SHADOW_DISTANCE := 60.0
const FLASH_TIME := 0.12
const TIP_TIME := 0.4
const FADE_START := 1.5
const FADE_TIME := 2.0
## Camera farther than this from a battle: no soldiers, just marker and bar.
const LOD_DISTANCE := 230.0

## engagement id -> {"root", "ring", "marker", "bar_a", "bar_b", "units", "proj", ...}
var _views: Dictionary = {}
## army id -> Label3D raid progress
var _raid_labels: Dictionary = {}
var _borders: Node3D


func _ready() -> void:
	_build_borders()
	Game.site_captured.connect(func(_s: String, _o: String) -> void: _build_borders())


func _process(_delta: float) -> void:
	sync()


func sync() -> void:
	var live: Dictionary = {}
	for e: Engagement in Game.engagements:
		if not Game.engagement_visible(e, Game.PLAYER_TOWN):
			continue
		live[e.id] = true
		if not _views.has(e.id):
			_views[e.id] = _make_view(e)
		_update_view(e, _views[e.id])
	for id: int in _views.keys():
		if not live.has(id):
			var root: Node3D = _views[id]["root"]
			root.hide()
			root.queue_free()
			_views.erase(id)
	_sync_raids()


static func side_color(e: Engagement, side: int) -> Color:
	if e.siege and side == BattleSim.DEFENDER:
		# The garrison fights in the town's colours.
		var site: Town = Game.site(e.site_id)
		if site != null:
			return Color(0.2, 0.4, 0.85) if site.owner == Game.PLAYER_TOWN else (Color(0.62, 0.32, 0.18) if site.owner == "neutral" else site.color)
	for a: Army in e.sides[side]:
		if a.owner == Game.PLAYER_TOWN:
			return Color(0.2, 0.4, 0.85)
		var home: Town = Game.town(a.origin)
		if home != null:
			return home.color
	return Color(0.6, 0.6, 0.6)


func _make_view(e: Engagement) -> Dictionary:
	var root := Node3D.new()
	root.name = "Engagement%d" % e.id
	add_child(root)
	var r: float = float(Defs.mil("engagement_radius"))
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = r - 0.5
	torus.outer_radius = r
	torus.rings = 48
	ring.mesh = torus
	ring.scale = Vector3(1, 0.1, 1)
	ring.position = e.center + Vector3(0, 0.1, 0)
	var rm := MeshKit.material(Color(0.95, 0.25, 0.15))
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = rm
	root.add_child(ring)
	var marker := Label3D.new()
	marker.font = UiTheme.font(false)
	marker.text = "BATTLE"
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.font_size = 96
	marker.outline_size = 12
	marker.pixel_size = 0.05
	marker.modulate = Color(1, 0.85, 0.4)
	marker.position = e.center + Vector3(0, 12, 0)
	if e.siege:
		# Close-up siege view: keep the marker above the gatehouse, smaller.
		marker.pixel_size = 0.03
		marker.position = e.center + Vector3(0, 17, 0)
	root.add_child(marker)
	var bar := Node3D.new()
	bar.position = e.center + Vector3(0, 9, 0)
	root.add_child(bar)
	MeshKit.box(bar, Vector3(10.4, 0.8, 0.2), Vector3.ZERO, Color(0.05, 0.05, 0.07))
	var bar_a: MeshInstance3D = MeshKit.box(bar, Vector3(10, 0.6, 0.3), Vector3.ZERO, side_color(e, 0))
	var bar_b: MeshInstance3D = MeshKit.box(bar, Vector3(10, 0.6, 0.3), Vector3.ZERO, side_color(e, 1))
	# Pooled projectiles: one MultiMesh per kind, drawn on a ballistic arc.
	var proj: Dictionary = {}
	for kind: String in PROJECTILE_KINDS:
		var pm := MultiMeshInstance3D.new()
		pm.name = "Projectiles_" + kind
		var pmulti := MultiMesh.new()
		pmulti.transform_format = MultiMesh.TRANSFORM_3D
		pmulti.mesh = _projectile_mesh(kind)
		pm.multimesh = pmulti
		var mat := StandardMaterial3D.new()
		mat.albedo_color = PROJECTILE_KINDS[kind]
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.material_override = mat
		root.add_child(pm)
		proj[kind] = pm
	var v: Dictionary = {"root": root, "ring": ring, "marker": marker, "bar": bar, "bar_a": bar_a,
		"bar_b": bar_b, "units": {}, "proj": proj, "dust_done": false}
	if e.siege and e.sim.capture_mode:
		var cring := MeshInstance3D.new()
		cring.name = "CaptureRing"
		var ct := TorusMesh.new()
		ct.inner_radius = e.sim.capture_radius - 0.35
		ct.outer_radius = e.sim.capture_radius
		ct.rings = 40
		cring.mesh = ct
		cring.scale = Vector3(1, 0.12, 1)
		cring.position = e.to_world(e.sim.capture_point) + Vector3(0, 0.15, 0)
		var cm := MeshKit.material(Color(0.89, 0.71, 0.29))
		cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cring.material_override = cm
		cring.visible = false
		root.add_child(cring)
		var cl := Label3D.new()
		cl.font = UiTheme.font(false)
		cl.name = "CaptureLabel"
		cl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		cl.no_depth_test = true
		cl.font_size = 44
		cl.outline_size = 9
		cl.pixel_size = 0.035
		cl.modulate = Color(0.95, 0.8, 0.35)
		cl.position = cring.position + Vector3(0, 7, 0)
		root.add_child(cl)
		v["capture_ring"] = cring
		v["capture_label"] = cl
	return v


const PROJECTILE_KINDS := {"arrow": Color(0.95, 0.9, 0.7), "bolt": Color(0.8, 0.8, 0.85), "stone": Color(0.42, 0.4, 0.37)}


static func _projectile_mesh(kind: String) -> Mesh:
	if kind == "stone":
		var sp := SphereMesh.new()
		sp.radius = 0.35
		sp.height = 0.7
		sp.radial_segments = 6
		sp.rings = 4
		return sp
	var b := BoxMesh.new()
	b.size = Vector3(0.08, 0.08, 1.4 if kind == "arrow" else 1.0)
	return b


## Mesh per unit type (origin at the feet): a ModelLibrary model
## when `unit_<id>` maps to one, else a primitive sized for its class.
static func unit_mesh(unit_id: String) -> Mesh:
	var scene: PackedScene = ModelLibrary.scene_for("unit_" + unit_id)
	if scene != null:
		var n: Node = scene.instantiate()
		var found: Mesh = _first_mesh(n)
		n.free()
		if found != null:
			return found
	var b := BoxMesh.new()
	match unit_id:
		"siege_engine":
			b.size = Vector3(1.8, 1.7, 4.2)
		"catapult":
			b.size = Vector3(2.2, 1.3, 2.6)
		"spearman", "trained_spearman":
			b.size = Vector3(0.5, 1.95, 0.5)
		_:
			b.size = SOLDIER_SIZE if String(Defs.unit(unit_id).get("class", "")) != "ranged" else Vector3(0.5, 1.6, 0.5)
	return b


static func _first_mesh(n: Node) -> Mesh:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return (n as MeshInstance3D).mesh
	for c: Node in n.get_children():
		var m: Mesh = _first_mesh(c)
		if m != null:
			return m
	return null


func _unit_multimesh(v: Dictionary, team: int, unit_id: String) -> MultiMesh:
	var key: String = "%d|%s" % [team, unit_id]
	var units: Dictionary = v["units"]
	if not units.has(key):
		var mm := MultiMeshInstance3D.new()
		mm.name = "Units_%d_%s" % [team, unit_id]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = unit_mesh(unit_id)
		if multi.mesh is ArrayMesh:
			mm.lod_bias = COMBAT_MODEL_LOD_BIAS
		mm.multimesh = multi
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		mm.material_override = sm
		(v["root"] as Node3D).add_child(mm)
		units[key] = mm
	return (units[key] as MultiMeshInstance3D).multimesh


static func _height_of(m: Mesh) -> float:
	return m.get_aabb().size.y if m != null else SOLDIER_SIZE.y


func _update_view(e: Engagement, v: Dictionary) -> void:
	var t: float = Time.get_ticks_msec() / 1000.0
	var pulse: float = 1.0 + 0.2 * sin(t * 6.0)
	var marker: Label3D = v["marker"]
	marker.scale = Vector3(pulse, pulse, pulse)
	if e.deploying():
		marker.text = "DEPLOYING"
	elif e.siege and e.sim.has_wall() and e.sim.gate_open():
		marker.text = "SIEGE - BREACH!"
	elif e.siege and e.sim.has_wall():
		marker.text = "SIEGE - gate %d%%" % roundi(100.0 * e.sim.gate_hp / maxf(e.sim.gate_max_hp, 1.0))
	elif e.siege:
		marker.text = "SIEGE"
	else:
		marker.text = "BATTLE"
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		(v["bar"] as Node3D).look_at(cam.global_position, Vector3.UP, true)
	var bal: float = e.balance()
	var ba: MeshInstance3D = v["bar_a"]
	var bb: MeshInstance3D = v["bar_b"]
	ba.scale = Vector3(maxf(bal, 0.01), 1, 1)
	ba.position.x = -5.0 + 5.0 * bal
	bb.scale = Vector3(maxf(1.0 - bal, 0.01), 1, 1)
	bb.position.x = 5.0 * bal
	# LOD: from far away the marker, bar and army tokens tell the story.
	var distance: float = cam.global_position.distance_to(e.center) if cam != null else 0.0
	var near: bool = distance < LOD_DISTANCE
	_update_soldiers(e, v, near, distance < COMBAT_MODEL_SHADOW_DISTANCE)
	_update_projectiles(e, v, near and not e.sim.far)
	_update_siege(e, v)


func _update_soldiers(e: Engagement, v: Dictionary, near: bool, model_shadows: bool) -> void:
	var colors: Array[Color] = [side_color(e, 0), side_color(e, 1)]
	var buckets: Dictionary = {}
	for s: BattleSim.Soldier in e.sim.soldiers:
		var key: String = "%d|%s" % [s.team, s.unit]
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(s)
	for key: String in (v["units"] as Dictionary).keys():
		if not buckets.has(key):
			((v["units"] as Dictionary)[key] as MultiMeshInstance3D).multimesh.visible_instance_count = 0
	for key: String in buckets:
		var list: Array = buckets[key]
		var first: BattleSim.Soldier = list[0]
		var multi: MultiMesh = _unit_multimesh(v, first.team, first.unit)
		var mmi: MultiMeshInstance3D = (v["units"] as Dictionary)[key]
		mmi.visible = near
		if not near:
			continue
		if multi.mesh is ArrayMesh:
			mmi.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if model_shadows
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if multi.instance_count < list.size():
			multi.instance_count = list.size() + 8
		multi.visible_instance_count = list.size()
		var h: float = _height_of(multi.mesh)
		var from_feet: bool = not (multi.mesh is BoxMesh)
		for i: int in list.size():
			var s: BattleSim.Soldier = list[i]
			multi.set_instance_transform(i, _soldier_xform(e, s, h, from_feet))
			var col: Color = colors[s.team]
			if not s.alive:
				col = col.darkened(0.5)
			elif s.since_hit < FLASH_TIME:
				col = Color.WHITE
			elif s.retreating:
				col = col.lerp(Color(0.9, 0.9, 0.6), 0.4)
			elif s.siege:
				col = col.lerp(Palette.WOOD_DARK, 0.55)
			multi.set_instance_color(i, col)


func _soldier_xform(e: Engagement, s: BattleSim.Soldier, h: float, from_feet: bool) -> Transform3D:
	var p: Vector3 = e.soldier_world(s)
	if s.left_field:
		return Transform3D(Basis().scaled(Vector3.ZERO), p)
	var dir: Vector3 = e.right * s.facing.x + e.fwd * s.facing.y
	var basis := Basis(Vector3.UP, atan2(dir.x, dir.z))
	var y: float = 0.0 if from_feet else h * 0.5
	if s.alive and s.siege and s.since_attack < 0.35:
		# Ram swing / catapult recoil: a visible lunge on every blow.
		p += dir.normalized() * 0.9 * (1.0 - s.since_attack / 0.35) * (1.0 if s.structures_only else -0.4)
	if not s.alive:
		var tip: float = clampf(s.since_death / TIP_TIME, 0.0, 1.0) * PI * 0.5
		basis = basis * Basis(Vector3.RIGHT, tip)
		y = lerpf(y, 0.3, tip / (PI * 0.5))
		var fade: float = clampf((s.since_death - FADE_START) / FADE_TIME, 0.0, 1.0)
		y -= fade * 0.8
		if fade >= 1.0:
			basis = basis.scaled(Vector3.ZERO)
	if from_feet:
		# Imported figures face -Z; the unturned battle basis points along +Z.
		basis = basis * MODEL_TURN
	return Transform3D(basis, p + Vector3(0, y, 0))


func _update_projectiles(e: Engagement, v: Dictionary, show: bool) -> void:
	var by_kind: Dictionary = {}
	if show:
		for pr: BattleSim.Projectile in e.sim.projectiles:
			if not by_kind.has(pr.kind):
				by_kind[pr.kind] = []
			(by_kind[pr.kind] as Array).append(pr)
	for kind: String in v["proj"]:
		var mmi: MultiMeshInstance3D = (v["proj"] as Dictionary)[kind]
		var pmulti: MultiMesh = mmi.multimesh
		var list: Array = by_kind.get(kind, [])
		mmi.visible = show and not list.is_empty()
		if pmulti.instance_count < list.size():
			pmulti.instance_count = list.size() + 16
		pmulti.visible_instance_count = list.size()
		for i: int in list.size():
			var pr: BattleSim.Projectile = list[i]
			var k: float = pr.progress()
			var a3: Vector3 = e.to_world(pr.from) + Vector3(0, e.wall_height if pr.from_wall else 1.4, 0)
			var b3: Vector3 = e.to_world(pr.to) + Vector3(0, 1.0, 0)
			var arc: float = 0.5 + a3.distance_to(b3) * (0.2 if kind == "stone" else 0.12)
			var pos: Vector3 = a3.lerp(b3, k) + Vector3(0, 4.0 * arc * k * (1.0 - k), 0)
			var dir: Vector3 = (b3 - a3) + Vector3(0, 4.0 * arc * (1.0 - 2.0 * k), 0)
			var basis := Basis.looking_at(dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD, Vector3.UP)
			pmulti.set_instance_transform(i, Transform3D(basis, pos))


## Capture ring progress, breach dust and impact puffs on the gate.
func _update_siege(e: Engagement, v: Dictionary) -> void:
	var puffs: int = 0
	for imp: Dictionary in e.sim.impacts:
		var kind: String = imp["kind"]
		if kind == "gate_broken" or kind == "wall_breach":
			spawn_dust(v["root"], e.to_world(imp["pos"]), 90, 4.0)
		elif kind == "wall_hit" and puffs < 3 and e.siege and not e.sim.far:
			puffs += 1
			spawn_dust(v["root"], e.to_world(imp["pos"]) + Vector3(0, 1.5, 0), 10, 1.0)
	e.sim.impacts.clear()
	if not v.has("capture_ring"):
		return
	var cring: MeshInstance3D = v["capture_ring"]
	var cl: Label3D = v["capture_label"]
	cring.visible = e.sim.capture_started
	if not e.sim.capture_started:
		cl.text = ""
		return
	var pct: int = roundi(e.sim.capture_share() * 100.0)
	var segs: int = roundi(e.sim.capture_share() * 10.0)
	cl.text = "Capture %s%s %d%%%s" % ["●".repeat(segs), "○".repeat(10 - segs), pct, "  (paused)" if e.sim.capture_paused else ""]
	var m: StandardMaterial3D = cring.material_override
	m.albedo_color = Color(0.6, 0.6, 0.6) if e.sim.capture_paused else Color(0.89, 0.71, 0.29)


## One-shot dust cloud (breach / stone hits). Frees itself.
static func spawn_dust(parent: Node, at: Vector3, amount: int, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Dust"
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = 1.2 + size * 0.4
	p.position = at
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.5 * size
	p.initial_velocity_max = 3.0 * size
	p.gravity = Vector3(0, -1.2, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = 0.6 * size
	p.scale_amount_max = 1.2 * size
	var mesh := SphereMesh.new()
	mesh.radius = 0.3
	mesh.height = 0.6
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.55, 0.45, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.mesh = mesh
	parent.add_child(p)
	p.emitting = true
	if p.is_inside_tree():
		p.get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)
	return p


## "Looting 63%" ring label over each field being raided.
func _sync_raids() -> void:
	var live: Dictionary = {}
	for a: Army in Game.visible_armies(Game.PLAYER_TOWN):
		if a.state != Army.State.RAIDING or a.raid.is_empty():
			continue
		live[a.id] = true
		if not _raid_labels.has(a.id):
			var l := Label3D.new()
			l.font = UiTheme.font(false)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.font_size = 40
			l.outline_size = 8
			l.pixel_size = 0.05
			l.modulate = Color(1, 0.6, 0.2)
			add_child(l)
			_raid_labels[a.id] = l
		var lbl: Label3D = _raid_labels[a.id]
		var pct: float = Game.raid_progress(a)
		var segs: int = roundi(pct * 8.0)
		lbl.text = "Burning %s%s %d%%" % ["●".repeat(segs), "○".repeat(8 - segs), roundi(pct * 100.0)] if pct > 0.0 else ""
		lbl.position = a.world_pos + Vector3(0, 6, 0)
	for id: int in _raid_labels.keys():
		if not live.has(id):
			(_raid_labels[id] as Node).queue_free()
			_raid_labels.erase(id)


## Faint dashed outskirts border around each town in the owner's tint.
func _build_borders() -> void:
	if _borders != null:
		_borders.queue_free()
	_borders = Node3D.new()
	_borders.name = "OutskirtsBorders"
	add_child(_borders)
	var r: float = Outskirts.outer_radius()
	var dashes: int = 36
	for id: String in Game.town_order:
		var t: Town = Game.town(id)
		var c: Vector3 = Game.roads.position_of(id)
		var tint: Color = Color(0.2, 0.4, 0.85) if t.owner == Game.PLAYER_TOWN else t.color
		tint.a = 0.45
		for i: int in dashes:
			var a: float = TAU * float(i) / float(dashes)
			var p: Vector3 = c + Vector3(sin(a) * r, 0.05, cos(a) * r)
			var m: MeshInstance3D = MeshKit.box(_borders, Vector3(0.35, 0.06, TAU * r / float(dashes) * 0.5), p, tint, a + PI * 0.5)
			var mat: StandardMaterial3D = MeshKit.material(tint)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.material_override = mat

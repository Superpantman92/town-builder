extends Node3D
## Draws the real-time map battles (docs/REDESIGN_ARMIES_UI.md 1.8): the
## 40 m engagement ring on the ground, a pulsing crossed-swords marker, a
## tug-of-war strength bar, every soldier (hit flash white, the dead tip over
## and sink away), arrows in flight, plus the raid progress ring over looted
## fields and the faint outskirts border of each town in the owner's tint.
## Placeholder primitives only; reads Game, holds no game state.

const SOLDIER_SIZE := Vector3(0.6, 1.7, 0.6)
const FLASH_TIME := 0.12
const TIP_TIME := 0.4
const FADE_START := 1.5
const FADE_TIME := 2.0

## engagement id -> {"root", "ring", "marker", "bar_a", "bar_b", "mm", "proj"}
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
		live[e.id] = true
		if not _views.has(e.id):
			_views[e.id] = _make_view(e)
		_update_view(e, _views[e.id])
	for id: int in _views.keys():
		if not live.has(id):
			((_views[id] as Dictionary)["root"] as Node).queue_free()
			_views.erase(id)
	_sync_raids()


static func side_color(e: Engagement, side: int) -> Color:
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
	marker.text = "⚔"
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.font_size = 96
	marker.outline_size = 12
	marker.pixel_size = 0.05
	marker.modulate = Color(1, 0.85, 0.4)
	marker.position = e.center + Vector3(0, 12, 0)
	root.add_child(marker)
	var bar := Node3D.new()
	bar.position = e.center + Vector3(0, 9, 0)
	root.add_child(bar)
	MeshKit.box(bar, Vector3(10.4, 0.8, 0.2), Vector3.ZERO, Color(0.05, 0.05, 0.07))
	var bar_a: MeshInstance3D = MeshKit.box(bar, Vector3(10, 0.6, 0.3), Vector3.ZERO, side_color(e, 0))
	var bar_b: MeshInstance3D = MeshKit.box(bar, Vector3(10, 0.6, 0.3), Vector3.ZERO, side_color(e, 1))
	var mm := MultiMeshInstance3D.new()
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	var box := BoxMesh.new()
	box.size = SOLDIER_SIZE
	multi.mesh = box
	mm.multimesh = multi
	var sm := StandardMaterial3D.new()
	sm.vertex_color_use_as_albedo = true
	mm.material_override = sm
	root.add_child(mm)
	var proj := MultiMeshInstance3D.new()
	var pmulti := MultiMesh.new()
	pmulti.transform_format = MultiMesh.TRANSFORM_3D
	pmulti.use_colors = true
	var arrow := BoxMesh.new()
	arrow.size = Vector3(0.08, 0.08, 1.4)
	pmulti.mesh = arrow
	proj.multimesh = pmulti
	var pm := StandardMaterial3D.new()
	pm.vertex_color_use_as_albedo = true
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	proj.material_override = pm
	root.add_child(proj)
	return {"root": root, "ring": ring, "marker": marker, "bar": bar, "bar_a": bar_a, "bar_b": bar_b, "mm": mm, "proj": proj}


func _update_view(e: Engagement, v: Dictionary) -> void:
	var t: float = Time.get_ticks_msec() / 1000.0
	var pulse: float = 1.0 + 0.2 * sin(t * 6.0)
	(v["marker"] as Label3D).scale = Vector3(pulse, pulse, pulse)
	(v["marker"] as Label3D).text = "⚔ DEPLOYING" if e.deploying() else "⚔"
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
	var colors: Array[Color] = [side_color(e, 0), side_color(e, 1)]
	var multi: MultiMesh = (v["mm"] as MultiMeshInstance3D).multimesh
	var list: Array[BattleSim.Soldier] = e.sim.soldiers
	if multi.instance_count != list.size():
		multi.instance_count = list.size()
	for i: int in list.size():
		var s: BattleSim.Soldier = list[i]
		var p: Vector3 = e.to_world(s.pos)
		var dir: Vector3 = (e.right * s.facing.x + e.fwd * s.facing.y)
		var yaw: float = atan2(dir.x, dir.z)
		var basis := Basis(Vector3.UP, yaw)
		var col: Color = colors[s.team]
		var y: float = SOLDIER_SIZE.y * 0.5
		if s.left_field:
			multi.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), p))
			continue
		if not s.alive:
			var tip: float = clampf(s.since_death / TIP_TIME, 0.0, 1.0) * PI * 0.5
			basis = basis * Basis(Vector3.RIGHT, tip)
			y = lerpf(SOLDIER_SIZE.y * 0.5, 0.3, tip / (PI * 0.5))
			var fade: float = clampf((s.since_death - FADE_START) / FADE_TIME, 0.0, 1.0)
			y -= fade * 0.8
			col = col.darkened(0.5)
			if fade >= 1.0:
				basis = basis.scaled(Vector3.ZERO)
		elif s.since_hit < FLASH_TIME:
			col = Color.WHITE
		elif s.retreating:
			col = col.lerp(Color(0.9, 0.9, 0.6), 0.4)
		if s.siege:
			basis = basis.scaled(Vector3(2.5, 0.8, 3.0))
		multi.set_instance_transform(i, Transform3D(basis, p + Vector3(0, y, 0)))
		multi.set_instance_color(i, col)
	var pmulti: MultiMesh = (v["proj"] as MultiMeshInstance3D).multimesh
	var projs: Array[BattleSim.Projectile] = e.sim.projectiles
	if pmulti.instance_count != projs.size():
		pmulti.instance_count = projs.size()
	for i: int in projs.size():
		var pr: BattleSim.Projectile = projs[i]
		var k: float = pr.progress()
		var a3: Vector3 = e.to_world(pr.from)
		var b3: Vector3 = e.to_world(pr.to)
		var arc: float = 0.5 + a3.distance_to(b3) * 0.12
		var pos: Vector3 = a3.lerp(b3, k) + Vector3(0, 1.4 + 4.0 * arc * k * (1.0 - k), 0)
		var dir: Vector3 = (b3 - a3) + Vector3(0, 4.0 * arc * (1.0 - 2.0 * k), 0)
		var basis := Basis.looking_at(dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD, Vector3.UP)
		if pr.kind == "stone":
			basis = basis.scaled(Vector3(6, 6, 0.4))
		pmulti.set_instance_transform(i, Transform3D(basis, pos))
		pmulti.set_instance_color(i, Color(0.95, 0.9, 0.7) if pr.kind != "stone" else Color(0.4, 0.38, 0.35))


## "Looting 63%" ring label over each field being raided.
func _sync_raids() -> void:
	var live: Dictionary = {}
	for a: Army in Game.armies:
		if a.state != Army.State.RAIDING or a.raid.is_empty():
			continue
		live[a.id] = true
		if not _raid_labels.has(a.id):
			var l := Label3D.new()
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
		lbl.text = "🔥 %s%s %d%%" % ["●".repeat(segs), "○".repeat(8 - segs), roundi(pct * 100.0)] if pct > 0.0 else ""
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

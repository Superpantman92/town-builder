extends Node3D
## Draws battles, siege and raid progress, and the outskirts borders.
## Close-up combat reads the existing soldier clocks and projectile/impact hooks.

const SOLDIER_SIZE := Vector3(0.6, 1.7, 0.6)
const MODEL_TURN := Basis(Vector3.UP, PI)
## Crowds can use their imported lower-detail meshes closer to the camera.
const COMBAT_MODEL_LOD_BIAS := 0.25
const COMBAT_MODEL_SHADOW_DISTANCE := 60.0
const FLASH_TIME := 0.20
const LOD_DISTANCE := 230.0
const MAX_HIT_BURSTS := 6

## Set before adding the layer to the tree. Headless still draws markers and bars.
var combat_fx_enabled: bool = DisplayServer.get_name() != "headless"
var _fx: CombatFx
var _views: Dictionary = {}
var _unit_meshes: Dictionary[String, Mesh] = {}
var _player_sieges: Dictionary[int, bool] = {}
## army id -> Label3D raid progress
var _raid_labels: Dictionary = {}
var _borders: Node3D


func _ready() -> void:
	if combat_fx_enabled:
		_fx = CombatFx.new()
		_fx.name = "CombatFx"
		add_child(_fx)
	_build_borders()
	Game.site_captured.connect(func(_s: String, _o: String) -> void: _build_borders())
	Game.match_started.connect(_reset_battles)
	Game.engagement_started.connect(_remember_defender)
	Game.engagement_ended.connect(_on_engagement_ended)
	for e: Engagement in Game.engagements:
		_remember_defender(e)


func _process(delta: float) -> void:
	sync(delta)


func sync(delta: float = 0.0) -> void:
	if _fx != null:
		_fx.begin_frame(delta)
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
			if _fx != null:
				_fx.clear_battle(id)
			_remove_view(id)
	if _fx != null:
		_fx.end_frame()
	_sync_raids()


func _remove_view(id: int) -> void:
	if _views.has(id):
		var root: Node3D = _views[id]["root"]
		remove_child(root)
		root.queue_free()
		_views.erase(id)


func _reset_battles() -> void:
	for id: int in _views.keys():
		_remove_view(id)
	_player_sieges.clear()
	if _fx != null:
		_fx.clear_battle()


func _remember_defender(e: Engagement) -> void:
	if e.siege:
		var site: Town = Game.site(e.site_id)
		if site != null and site.owner == Game.PLAYER_TOWN:
			_player_sieges[e.id] = true


func _player_side(e: Engagement) -> int:
	if _player_sieges.has(e.id):
		return BattleSim.DEFENDER
	for side: int in 2:
		for a: Army in e.sides[side]:
			if a.owner == Game.PLAYER_TOWN:
				return side
	return -1


func _on_engagement_ended(e: Engagement) -> void:
	var player_side: int = _player_side(e)
	_player_sieges.erase(e.id)
	var winner: int = e.winner_side()
	if winner >= 0:
		if winner == player_side:
			Sfx.battle_win()
		elif player_side >= 0:
			Sfx.battle_lose()
	if _fx != null:
		var in_sight: bool = player_side >= 0 or Game.engagement_visible(e, Game.PLAYER_TOWN)
		if winner >= 0 and in_sight and _near_battle(e):
			if not e.sim.far:
				var view: Dictionary = _views.get(e.id, {})
				_sample_combat(e, view)
			_fx.resolve(_side_position(e, winner), _side_position(e, 1 - winner), side_color(e, winner))
		else:
			_fx.clear_battle(e.id)
	_remove_view(e.id)


static func _side_position(e: Engagement, side: int) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	var count: int = 0
	for s: BattleSim.Soldier in e.sim.soldiers:
		if s.team == side and not s.left_field and (s.alive or s.since_death < e.sim.tick):
			sum += e.soldier_world(s)
			count += 1
	if count > 0:
		return sum / float(count)
	return e.center + e.fwd * (-4.0 if side == BattleSim.ATTACKER else 4.0)


func _near_battle(e: Engagement) -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d()
	return cam == null or cam.global_position.distance_squared_to(e.center) < LOD_DISTANCE * LOD_DISTANCE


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
	var v: Dictionary = {"root": root, "marker": marker, "bar": bar, "bar_a": bar_a,
		"bar_b": bar_b, "units": {}, "sample_time": maxf(0.0, e.sim.time - e.sim.tick), "sample_hp": {}}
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
		multi.mesh = _mesh_for(unit_id)
		if multi.mesh is ArrayMesh:
			mm.lod_bias = COMBAT_MODEL_LOD_BIAS
		mm.multimesh = multi
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		mm.material_override = sm
		(v["root"] as Node3D).add_child(mm)
		units[key] = mm
	return (units[key] as MultiMeshInstance3D).multimesh


func _mesh_for(unit_id: String) -> Mesh:
	if not _unit_meshes.has(unit_id):
		_unit_meshes[unit_id] = unit_mesh(unit_id)
	return _unit_meshes[unit_id]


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
	if _fx != null:
		var distance: float = cam.global_position.distance_to(e.center) if cam != null else 0.0
		var near: bool = distance < LOD_DISTANCE
		# The time between simulation ticks keeps windups and projectile arcs smooth.
		var tick_offset: float = minf(e.sim._accum, e.sim.tick)
		_update_soldiers(e, v, near, distance < COMBAT_MODEL_SHADOW_DISTANCE, tick_offset)
		if near and not e.sim.far:
			_sample_combat(e, v)
			_fx.add_projectiles(e, tick_offset)
		v["sample_time"] = e.sim.time
	e.sim.impacts.clear()
	_update_capture(e, v)


func _update_soldiers(e: Engagement, v: Dictionary, near: bool, model_shadows: bool, tick_offset: float) -> void:
	var units: Dictionary = v["units"]
	if not near:
		for mmi: MultiMeshInstance3D in units.values():
			mmi.hide()
		return
	var colors: Array[Color] = [side_color(e, 0), side_color(e, 1)]
	var buckets: Dictionary = {}
	for s: BattleSim.Soldier in e.sim.soldiers:
		if not s.alive or s.left_field:
			continue
		var key: String = "%d|%s" % [s.team, s.unit]
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(s)
	for key: String in units:
		if not buckets.has(key):
			(units[key] as MultiMeshInstance3D).hide()
	for key: String in buckets:
		var list: Array = buckets[key]
		var first: BattleSim.Soldier = list[0]
		var multi: MultiMesh = _unit_multimesh(v, first.team, first.unit)
		var mmi: MultiMeshInstance3D = units[key]
		mmi.show()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if model_shadows \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if multi.instance_count < list.size():
			multi.instance_count = list.size() + 8
		multi.visible_instance_count = list.size()
		var from_feet: bool = not (multi.mesh is BoxMesh)
		var height: float = 0.0 if from_feet else multi.mesh.get_aabb().size.y * 0.5
		for i: int in list.size():
			var s: BattleSim.Soldier = list[i]
			var heading: Basis = _heading(e, s)
			var p: Vector3 = e.soldier_world(s)
			var pose: Transform3D = UnitAnimator.combat(s, e.sim.time + tick_offset, tick_offset)
			var basis: Basis = heading * pose.basis
			if from_feet:
				basis *= MODEL_TURN
			var pos: Vector3 = p + heading * pose.origin + Vector3.UP * height
			multi.set_instance_transform(i, Transform3D(basis, pos))
			var col: Color = colors[s.team]
			if s.retreating:
				col = col.lerp(Color(0.9, 0.9, 0.6), 0.4)
			if s.siege:
				col = col.lerp(Palette.WOOD_DARK, 0.55)
			var flash: float = 1.0 - smoothstep(0.06, FLASH_TIME, s.since_hit + tick_offset)
			multi.set_instance_color(i, col.lerp(Color(1.0, 0.94, 0.76), flash))


static func _heading(e: Engagement, s: BattleSim.Soldier) -> Basis:
	var dir: Vector3 = e.right * s.facing.x + e.fwd * s.facing.y
	return Basis(Vector3.UP, atan2(dir.x, dir.z))


func _sample_combat(e: Engagement, view: Dictionary) -> void:
	var wall_puffs: int = 0
	for impact: Dictionary in e.sim.impacts:
		var kind: String = impact["kind"]
		var at: Vector3 = e.to_world(impact["pos"])
		match kind:
			"gate_broken", "wall_breach":
				_fx.dust(e.id, at + Vector3.UP * 1.4, 24, 3.8)
			"wall_hit", "stone", "arrow", "bolt":
				if wall_puffs < 3:
					wall_puffs += 1
					var size: float = 1.4 if kind == "stone" or kind == "wall_hit" else 0.7
					_fx.dust(e.id, at + Vector3.UP * 0.4, 4, size)
	e.sim.impacts.clear()
	var time_span: float = e.sim.time - float(view.get("sample_time", maxf(0.0, e.sim.time - e.sim.tick)))
	if time_span <= 0.0:
		return
	var melee_at: Vector3 = Vector3.ZERO
	var strikes: int = 0
	var hits: int = 0
	var colors: Array[Color] = [side_color(e, 0), side_color(e, 1)]
	var sampled_hp: Dictionary = view.get("sample_hp", {})
	for s: BattleSim.Soldier in e.sim.soldiers:
		if s.left_field:
			continue
		# A victim processed after its attacker can already have aged one tick.
		# Comparing HP avoids both dropping that impact and replaying it next tick.
		var recent: bool = s.since_hit <= time_span + 0.00001
		var before: float = sampled_hp.get(s.id, s.max_hp if recent else s.hp)
		sampled_hp[s.id] = s.hp
		var hurt: bool = recent and s.hp < before
		var hit: bool = hurt and hits < MAX_HIT_BURSTS
		var fell: bool = hurt and not s.alive
		var attacked: bool = s.alive and s.since_attack < time_span - 0.00001
		if not (hit or fell or attacked):
			continue
		var at: Vector3 = e.soldier_world(s)
		if hit:
			hits += 1
			_fx.hit(e.id, at + Vector3.UP * 1.0)
		if fell:
			var mesh: Mesh = _mesh_for(s.unit)
			var heading: Basis = _heading(e, s)
			if not mesh is BoxMesh:
				heading *= MODEL_TURN
			_fx.fall(e.id, mesh, at, heading, colors[s.team])
		if not attacked:
			continue
		if s.unit == "slinger":
			_fx.cue(CombatFx.Cue.SLING)
		elif s.ranged:
			if not s.siege:
				_fx.cue(CombatFx.Cue.ARROW)
		else:
			strikes += 1
			melee_at += at
	if strikes > 0:
		_fx.cue(CombatFx.Cue.CLASH)
		_fx.dust(e.id, melee_at / float(strikes) + Vector3.UP * 0.32, mini(3 + strikes, 10), 2.0)


## Capture ring progress at the Town Hall.
func _update_capture(e: Engagement, v: Dictionary) -> void:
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


## Construction dust used by the match scene. Frees itself.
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

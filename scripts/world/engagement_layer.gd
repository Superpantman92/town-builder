extends Node3D
## Draws battles, siege and raid progress, and the outskirts borders.
## Close-up combat reads the existing soldier clocks and projectile/impact hooks.

const SOLDIER_SIZE := Vector3(0.6, 1.7, 0.6)
const MODEL_TURN := Basis(Vector3.UP, PI)
## Crowds can use their imported lower-detail meshes closer to the camera.
const COMBAT_MODEL_LOD_BIAS := 0.25
const COMBAT_MODEL_SHADOW_DISTANCE := 60.0
const FLASH_TIME := 0.20
const LOD_DISTANCE := 165.0
const FX_DISTANCE := WorldDetail.BATTLE_FX_DISTANCE
const BATTLE_VIEW_RADIUS := WorldDetail.BATTLE_VIEW_RADIUS
const SIEGE_SHAKE := 0.14
const BREACH_SHAKE := 0.30
const RESOLVE_SHAKE := 0.25
const ROUT_DUST_INTERVAL := 0.20
const CLOSE_REFRESH: Array[float] = [1.0 / 16.0, 1.0 / 24.0, 0.0]
const DISTANT_REFRESH: Array[float] = [1.0 / 8.0, 1.0 / 10.0, WorldDetail.AMBIENT_INTERVAL]
const EQUIPMENT_SHADER := preload("res://scripts/world/battle_equipment.gdshader")

static var _construction_dust_mesh: SphereMesh

## Set before adding the layer to the tree. Headless still draws markers and bars.
var combat_fx_enabled: bool = DisplayServer.get_name() != "headless"
class SoldierBatch:
	var node: MultiMeshInstance3D
	var soldiers: Array[BattleSim.Soldier] = []
	var from_feet: bool
	var height: float
	var model_id: String
	var articulated: bool
	var mounted_marker: bool


var _fx: CombatFx
var _views: Dictionary = {}
var _unit_meshes: Dictionary[String, Mesh] = {}
var _soldier_material: StandardMaterial3D
var _equipment_material: ShaderMaterial
var _live_views: Dictionary[int, bool] = {}
var _player_sieges: Dictionary[int, bool] = {}
## army id -> Label3D raid progress
var _raid_labels: Dictionary = {}
var _borders: Node3D


func _ready() -> void:
	if combat_fx_enabled:
		_soldier_material = StandardMaterial3D.new()
		_soldier_material.vertex_color_use_as_albedo = true
		_equipment_material = ShaderMaterial.new()
		_equipment_material.shader = EQUIPMENT_SHADER
		_fx = CombatFx.new()
		_fx.name = "CombatFx"
		_fx.casualty_visible.connect(_on_visible_casualty)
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
	_live_views.clear()
	var camera: Camera3D = get_viewport().get_camera_3d()
	for e: Engagement in Game.engagements:
		if not Game.engagement_visible(e, Game.PLAYER_TOWN):
			continue
		_live_views[e.id] = true
		if _views.has(e.id) and _views[e.id]["engagement"] != e:
			# A restored match can reuse the same ids with entirely new soldiers.
			if _fx != null:
				_fx.clear_battle(e.id)
			_remove_view(e.id)
			_player_sieges.erase(e.id)
			_remember_defender(e)
		if not _views.has(e.id):
			_views[e.id] = _make_view(e)
		_update_view(e, _views[e.id], camera, delta)
	for id: int in _views.keys():
		if not _live_views.has(id):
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
	var camera: Camera3D = get_viewport().get_camera_3d()
	var in_sight: bool = player_side >= 0 or Game.engagement_visible(e, Game.PLAYER_TOWN)
	if winner >= 0 and in_sight and _near_battle(camera, e, FX_DISTANCE):
		var rig: CameraRig = _camera_rig(camera)
		if rig != null:
			rig.shake_at(e.center, RESOLVE_SHAKE)
		if _fx != null:
			if not Game.view_far(e) and _views.has(e.id):
				_sample_combat(e, _views[e.id])
			_fx.resolve(_side_position(e, winner), _side_position(e, 1 - winner), side_color(e, winner))
	elif _fx != null:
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


static func _near_battle(camera: Camera3D, e: Engagement, distance: float) -> bool:
	return WorldDetail.near_camera(camera, e.center, distance, BATTLE_VIEW_RADIUS)


static func _camera_rig(camera: Camera3D) -> CameraRig:
	return camera.get_parent() as CameraRig if camera != null else null


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.device == InputEvent.DEVICE_ID_EMULATION or click.button_index != MOUSE_BUTTON_LEFT or not click.pressed or not click.double_click:
		return
	if Game.paused or Game.match_over:
		return
	var ui: Node = get_parent().get_node_or_null("UI/MatchUI")
	if ui != null and (ui.overlay_open() or ui.build_mode or ui.pending != ""):
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	var rig: CameraRig = _camera_rig(camera)
	if rig == null:
		return
	var battle: Engagement = _battle_at_marker(camera, click.position)
	if battle != null:
		rig.frame_battle(battle.center)
		get_viewport().set_input_as_handled()


func _battle_at_marker(camera: Camera3D, point: Vector2) -> Engagement:
	var picked: Engagement
	var best_distance: float = INF
	for e: Engagement in Game.engagements:
		if not _views.has(e.id) or not Game.engagement_visible(e, Game.PLAYER_TOWN):
			continue
		var marker: Label3D = _views[e.id]["marker"]
		var at: Vector3 = marker.global_position
		if not camera.is_position_in_frustum(at):
			continue
		var center: Vector2 = camera.unproject_position(at)
		var unit: Vector2 = camera.unproject_position(at + camera.global_basis.x) - center
		var text_size: Vector2 = marker.font.get_string_size(marker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, marker.font_size)
		var half_size: Vector2 = (text_size * marker.pixel_size * marker.scale.x * unit.length() * 0.5).max(Vector2(16, 10))
		var distance: float = center.distance_squared_to(point)
		if distance < best_distance and Rect2(center - half_size, half_size * 2.0).grow(4.0).has_point(point):
			best_distance = distance
			picked = e
	return picked


static func side_color(e: Engagement, side: int) -> Color:
	for army: Army in e.sides[side]:
		if CrisisLayer.is_foreign(army):
			return CrisisLayer.FOREIGN_COLOR
	if e.siege and side == BattleSim.DEFENDER:
		# The garrison fights in the town's colours.
		var site: Town = Game.site(e.site_id)
		if site != null:
			var usual: Color = Color(0.2, 0.4, 0.85) if site.owner == Game.PLAYER_TOWN else (Color(0.62, 0.32, 0.18) if site.owner == "neutral" else site.color)
			return Palette.lord(site.owner, usual)
	for a: Army in e.sides[side]:
		if a.owner == Game.PLAYER_TOWN:
			return Palette.lord(a.owner, Color(0.2, 0.4, 0.85))
		var home: Town = Game.town(a.origin)
		if home != null:
			return Palette.lord(a.owner, home.color)
	return Color(0.6, 0.6, 0.6)


func _make_view(e: Engagement) -> Dictionary:
	var root := Node3D.new()
	root.name = "Engagement%d" % e.id
	add_child(root)
	var r: float = float(Defs.mil("engagement_radius"))
	var ring := MeshInstance3D.new()
	ring.layers = WorldDetail.HUD_LAYER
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
	marker.layers = WorldDetail.HUD_LAYER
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
	for part: MeshInstance3D in bar.get_children():
		part.layers = WorldDetail.HUD_LAYER
	var v: Dictionary = {"engagement": e, "root": root, "marker": marker, "bar": bar, "bar_a": bar_a,
		"bar_b": bar_b, "batches": {}, "indexed_soldiers": 0,
		"balance_time": -1.0, "balance_count": -1, "detail_wait": 0.0, "fx_visible": false,
		"sample_time": maxf(0.0, e.sim.time - e.sim.tick), "rout_step": -1}
	if e.siege and e.sim.capture_mode:
		var cring := MeshInstance3D.new()
		cring.layers = WorldDetail.HUD_LAYER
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
		cl.layers = WorldDetail.HUD_LAYER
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
		"commander":
			b.size = Vector3(0.9, 2.4, 2.05)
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


func _index_soldiers(e: Engagement, v: Dictionary) -> void:
	# BattleSim retains its soldiers and only appends reinforcements.
	var batches: Dictionary = v["batches"]
	for index: int in range(int(v["indexed_soldiers"]), e.sim.soldiers.size()):
		var soldier: BattleSim.Soldier = e.sim.soldiers[index]
		_add_to_batch(batches, v["root"], soldier, soldier.unit)
		if soldier.bodyguard:
			_add_to_batch(batches, v["root"], soldier, "commander")
	v["indexed_soldiers"] = e.sim.soldiers.size()


func _add_to_batch(batches: Dictionary, root: Node3D, soldier: BattleSim.Soldier, model_id: String) -> void:
	var key: String = "%d|%s" % [soldier.team, model_id]
	if not batches.has(key):
		var batch := SoldierBatch.new()
		var mesh: Mesh = _mesh_for(model_id)
		batch.model_id = model_id
		batch.mounted_marker = model_id == "commander"
		batch.articulated = mesh is ArrayMesh and (mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2) != 0
		batch.from_feet = not mesh is BoxMesh
		batch.height = 0.0 if batch.from_feet else mesh.get_aabb().size.y * 0.5
		batch.node = MultiMeshInstance3D.new()
		batch.node.name = "Units_%d_%s" % [soldier.team, model_id]
		batch.node.multimesh = MultiMesh.new()
		batch.node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		batch.node.multimesh.use_colors = true
		batch.node.multimesh.use_custom_data = batch.articulated
		batch.node.multimesh.mesh = mesh
		if batch.articulated:
			batch.node.extra_cull_margin = 1.5
		if mesh is ArrayMesh:
			batch.node.lod_bias = COMBAT_MODEL_LOD_BIAS
		batch.node.material_override = _soldier_material
		root.add_child(batch.node)
		batches[key] = batch
	batches[key].soldiers.append(soldier)


func _mesh_for(unit_id: String) -> Mesh:
	if not _unit_meshes.has(unit_id):
		_unit_meshes[unit_id] = unit_mesh(unit_id)
	return _unit_meshes[unit_id]


func _update_view(e: Engagement, v: Dictionary, camera: Camera3D, delta: float) -> void:
	var t: float = Time.get_ticks_msec() / 1000.0
	var pulse: float = 1.0 if Settings.reduce_motion else 1.0 + 0.2 * sin(t * 6.0)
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
	if camera != null:
		(v["bar"] as Node3D).look_at(camera.global_position, Vector3.UP, true)
	if v.get("accessible_palette") != Settings.accessible_palette:
		v["accessible_palette"] = Settings.accessible_palette
		(v["bar_a"] as MeshInstance3D).material_override = MeshKit.material(side_color(e, 0))
		(v["bar_b"] as MeshInstance3D).material_override = MeshKit.material(side_color(e, 1))
		v["detail_wait"] = 0.0
	if v["balance_time"] != e.sim.time or v["balance_count"] != e.sim.soldiers.size():
		v["balance_time"] = e.sim.time
		v["balance_count"] = e.sim.soldiers.size()
		var bal: float = e.balance()
		var ba: MeshInstance3D = v["bar_a"]
		var bb: MeshInstance3D = v["bar_b"]
		ba.scale = Vector3(maxf(bal, 0.01), 1, 1)
		ba.position.x = -5.0 + 5.0 * bal
		bb.scale = Vector3(maxf(1.0 - bal, 0.01), 1, 1)
		bb.position.x = 5.0 * bal
	var near: bool = _near_battle(camera, e, LOD_DISTANCE)
	var distance: float = camera.global_position.distance_to(e.center) if camera != null else 0.0
	var close: bool = near and distance <= FX_DISTANCE
	var tick_offset: float = minf(e.sim._accum, e.sim.tick)
	if close and e.siege:
		var rig: CameraRig = _camera_rig(camera)
		if rig != null:
			_shake_siege(e, rig)
	if _fx != null:
		_update_detail(e, v, near, close, distance, tick_offset, delta)
	e.sim.impacts.clear()
	_update_capture(e, v)


static func _shake_siege(e: Engagement, rig: CameraRig) -> void:
	for impact: Dictionary in e.sim.impacts:
		var kind: String = impact["kind"]
		if kind == "gate_broken" or kind == "wall_breach":
			rig.shake_at(e.to_world(impact["pos"]), BREACH_SHAKE)
			return
		if kind == "wall_hit":
			rig.shake_at(e.to_world(impact["pos"]), SIEGE_SHAKE)


func _update_detail(e: Engagement, v: Dictionary, near: bool, close: bool, distance: float,
		tick_offset: float, delta: float) -> void:
	var batches: Dictionary = v["batches"]
	if not near:
		for key: String in batches:
			var batch: SoldierBatch = batches[key]
			batch.node.hide()
		v["detail_wait"] = 0.0
	else:
		v["detail_wait"] = float(v["detail_wait"]) - delta
		if v["detail_wait"] <= 0.0 or close != bool(v.get("animated_detail", false)):
			_update_soldiers(e, v, distance < COMBAT_MODEL_SHADOW_DISTANCE, tick_offset, close and not Settings.reduce_motion)
			v["animated_detail"] = close
			v["detail_wait"] = (CLOSE_REFRESH if close else DISTANT_REFRESH)[Settings.graphics_quality]
	var fx_visible: bool = close and not Game.view_far(e)
	if fx_visible:
		_sample_combat(e, v)
		_fx.add_projectiles(e, tick_offset)
	elif v["fx_visible"]:
		_fx.clear_battle(e.id)
	v["fx_visible"] = fx_visible
	v["sample_time"] = e.sim.time


func _update_soldiers(e: Engagement, v: Dictionary, model_shadows: bool, tick_offset: float, animated: bool) -> void:
	if int(v["indexed_soldiers"]) != e.sim.soldiers.size():
		_index_soldiers(e, v)
	var attacker: Color = side_color(e, BattleSim.ATTACKER)
	var defender: Color = side_color(e, BattleSim.DEFENDER)
	var batches: Dictionary = v["batches"]
	var rout_step: int = int(e.sim.time / ROUT_DUST_INTERVAL)
	var dust_step: bool = animated and not Game.view_far(e) and rout_step != int(v["rout_step"])
	v["rout_step"] = rout_step
	for key: String in batches:
		var batch: SoldierBatch = batches[key]
		var multi: MultiMesh = batch.node.multimesh
		batch.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if model_shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if multi.instance_count < batch.soldiers.size():
			multi.instance_count = batch.soldiers.size() + 8
		var articulate: bool = animated and batch.articulated
		var material: Material = _equipment_material if articulate else _soldier_material
		if batch.node.material_override != material:
			batch.node.material_override = material
		var used: int = 0
		for s: BattleSim.Soldier in batch.soldiers:
			if not s.alive or s.left_field:
				continue
			var heading: Basis = _heading(e, UnitAnimator.facing(s, tick_offset, animated))
			var p: Vector3 = e.soldier_world(s)
			var pose := Transform3D.IDENTITY
			if batch.mounted_marker:
				p += heading * Vector3(0.95, 0.0, -1.20)
				if animated:
					pose = UnitAnimator.gait(e.sim.time + tick_offset, s.id * 0.68, s.moving)
			elif animated:
				var state: UnitAnimator.State = UnitAnimator.state_for(s)
				var phase: Vector2 = UnitAnimator.attack_phase(s, state, tick_offset)
				pose = UnitAnimator.pose_for(s, e.sim.time + tick_offset, state, phase)
				if articulate:
					multi.set_instance_custom_data(used, UnitAnimator.equipment_motion(batch.model_id, state, phase))
			if dust_step and not batch.mounted_marker and s.rout_left > 0.0 and s.retreat_wait <= 0.0 \
					and s.moving and (s.id + rout_step) % 4 == 0:
				_fx.dust(e.id, p - heading.z * 0.45, 3, 0.6)
			var basis: Basis = heading * pose.basis * MODEL_TURN if batch.from_feet else heading * pose.basis
			var pos: Vector3 = p + heading * pose.origin + Vector3.UP * batch.height
			multi.set_instance_transform(used, Transform3D(basis, pos))
			var col: Color = attacker if s.team == BattleSim.ATTACKER else defender
			if s.retreating:
				col = col.lerp(Color(0.9, 0.9, 0.6), 0.4)
			if s.siege:
				col = col.lerp(Palette.WOOD_DARK, 0.55)
			var flash: float = 1.0 - smoothstep(0.06, FLASH_TIME, s.since_hit + tick_offset) if animated else 0.0
			multi.set_instance_color(used, col.lerp(Color(1.0, 0.94, 0.76), flash))
			used += 1
		multi.visible_instance_count = used
		batch.node.visible = used > 0


static func _heading(e: Engagement, facing: Vector2) -> Basis:
	var dir: Vector3 = e.right * facing.x + e.fwd * facing.y
	return Basis(Vector3.UP, atan2(dir.x, dir.z))


func _on_visible_casualty(e: Engagement, s: BattleSim.Soldier) -> void:
	var mesh: Mesh = _mesh_for(s.unit)
	var heading: Basis = _heading(e, s.facing)
	if not mesh is BoxMesh:
		heading *= MODEL_TURN
	_fx.fall(e.id, mesh, e.soldier_world(s), heading, side_color(e, s.team))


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
	for s: BattleSim.Soldier in e.sim.soldiers:
		if s.left_field or not s.alive or s.since_attack >= time_span - 0.00001:
			continue
		if s.unit == "slinger":
			_fx.cue(CombatFx.Cue.SLING)
		elif s.ranged:
			if not s.siege:
				_fx.cue(CombatFx.Cue.ARROW)
		else:
			strikes += 1
			melee_at += e.soldier_world(s)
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
	if not Settings.particles_enabled():
		return null
	var viewport: Viewport = parent.get_viewport()
	var camera: Camera3D = viewport.get_camera_3d() if viewport != null else null
	if not WorldDetail.near_camera(camera, at, WorldDetail.AMBIENT_DISTANCE, size * 4.0):
		return null
	var p := CPUParticles3D.new()
	p.name = "Dust"
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = Settings.particle_count(amount)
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
	if _construction_dust_mesh == null:
		_construction_dust_mesh = SphereMesh.new()
		_construction_dust_mesh.radius = 0.3
		_construction_dust_mesh.height = 0.6
		_construction_dust_mesh.radial_segments = 6
		_construction_dust_mesh.rings = 3
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.62, 0.55, 0.45, 0.6)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_construction_dust_mesh.material = mat
	p.mesh = _construction_dust_mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.emitting = true
	if p.is_inside_tree():
		p.get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)
	return p


## "Looting 63%" ring label over each field being raided.
func _sync_raids() -> void:
	var live: Dictionary = {}
	for a: Army in Game.armies:
		if a.state != Army.State.RAIDING or a.raid.is_empty() or not Game.army_visible(a, Game.PLAYER_TOWN):
			continue
		live[a.id] = true
		if not _raid_labels.has(a.id):
			var l := Label3D.new()
			l.layers = WorldDetail.HUD_LAYER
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
	const DASHES := 36
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.35, 0.06, TAU * r / float(DASHES) * 0.5)
	for id: String in Game.town_order:
		var t: Town = Game.town(id)
		var tint: Color = Palette.lord(t.owner, Color(0.2, 0.4, 0.85) if t.owner == Game.PLAYER_TOWN else t.color)
		tint.a = 0.45
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var instance := MultiMeshInstance3D.new()
		instance.layers = WorldDetail.HUD_LAYER
		instance.name = id
		instance.position = Game.roads.position_of(id)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.material_override = mat
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = DASHES
		for i: int in DASHES:
			var a: float = TAU * float(i) / float(DASHES)
			var p := Vector3(sin(a) * r, 0.05, cos(a) * r)
			batch.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a + PI * 0.5), p))
		instance.multimesh = batch
		_borders.add_child(instance)

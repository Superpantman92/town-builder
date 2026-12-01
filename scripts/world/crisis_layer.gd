class_name CrisisLayer
extends Node3D
## Late game effects reflect the current crisis, including one restored from a save.
## Pooled props use native frustum culling and emitters sleep out of range.

const FOREIGN_COLOR := Color("#18bfa8")
const FOREIGN_INK := Color("#17364b")
const FIRE_RANGE := 132.0
const FIRE_PARTICLES := 24
const SMOKE_PARTICLES := 22
const SMOKE_RANGE := 360.0
const DUST := preload("res://scripts/world/famine_ground.gdshader")
const TOWN_VISUAL := preload("res://scripts/world/town_visual.gd")

var world: Node3D
var active_kind: String
var affected_town: String
var _army_id: int = -1
var _smoke: CPUParticles3D
var _revolt: Node3D
var _flames: CPUParticles3D
var _crowd: MultiMeshInstance3D
var _crowd_slots: Array[Vector3] = []
var _crowd_time: float = 0.0
var _pretenders: Node3D
var _left_flag: MeshInstance3D
var _right_flag: MeshInstance3D
var _dust_mesh: PlaneMesh
var _dry_ground: Dictionary[String, MeshInstance3D] = {}
var _detail_left: float = 0.0


func _ready() -> void:
	name = "CrisisLayer"
	Game.late_game_event.connect(_on_event)
	Game.late_game_changed.connect(refresh)
	Game.match_started.connect(_reset)
	Game.site_captured.connect(func(_id: String, _owner: String) -> void: refresh())
	Game.build_finished.connect(_on_build_finished)
	Settings.changed.connect(_on_settings_changed)
	refresh()


func _reset() -> void:
	for dust: MeshInstance3D in _dry_ground.values():
		dust.queue_free()
	_dry_ground.clear()
	refresh()


func _on_build_finished(id: String, target: String, _level: int) -> void:
	if active_kind == "succession" and id == affected_town and target == "town_hall":
		refresh()


func _on_event(event: Dictionary) -> void:
	if event.get("kind") == "crisis":
		refresh()
		if active_kind == "revolt":
			_play_revolt_sound()
			# The visual may be revealed later if it started just offscreen.
			_detail_left = 0.0
	elif event.get("kind") == "crisis_end":
		refresh()


func refresh() -> void:
	var crisis: Dictionary = Game.late_game.crisis
	active_kind = String(crisis.get("kind", ""))
	affected_town = String(crisis.get("town", ""))
	_army_id = int(crisis.get("army", -1))
	var at: Vector3 = Game.roads.position_of(affected_town) if Game.roads.nodes.has(affected_town) else Vector3.ZERO
	match active_kind:
		"invasion":
			var host: Army = Game.army(_army_id)
			if host != null and Game.roads.nodes.has(host.origin):
				_place_smoke(Game.roads.position_of(host.origin), at)
		"revolt":
			_place_revolt(at)
		"succession":
			_place_pretenders(at, String(crisis.get("target", "")))
		"famine":
			_show_famine()
	for dust: MeshInstance3D in _dry_ground.values():
		dust.visible = active_kind == "famine"
	if _pretenders != null:
		_pretenders.visible = active_kind == "succession"
	_update_detail()
	set_process(active_kind in ["invasion", "revolt"])


func _process(delta: float) -> void:
	_detail_left -= delta
	if _detail_left <= 0.0:
		_detail_left = WorldDetail.AMBIENT_INTERVAL
		_update_detail()
		if active_kind == "revolt" and _revolt.visible and not Settings.reduce_motion:
			_animate_crowd(delta)


func _update_detail() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if _smoke != null:
		var nearby: bool = active_kind == "invasion" and Game.army(_army_id) != null \
			and WorldDetail.near_camera(camera, _smoke.global_position + Vector3.UP * 12.0, SMOKE_RANGE, 28.0)
		_set_emitter(_smoke, nearby)
	if _revolt != null:
		var nearby: bool = active_kind == "revolt" \
			and WorldDetail.near_camera(camera, _revolt.global_position, FIRE_RANGE, 19.0)
		_revolt.visible = nearby
		_set_emitter(_flames, nearby)


static func _set_emitter(emitter: CPUParticles3D, active: bool) -> void:
	var enabled: bool = active and Settings.particles_enabled() and DisplayServer.get_name() != "headless"
	if emitter.emitting != enabled:
		emitter.emitting = enabled
	emitter.visible = enabled


func _on_settings_changed() -> void:
	if _smoke != null:
		var amount: int = Settings.particle_count(SMOKE_PARTICLES)
		if _smoke.amount != amount:
			_smoke.amount = amount
	if _flames != null:
		var amount: int = Settings.particle_count(FIRE_PARTICLES)
		if _flames.amount != amount:
			_flames.amount = amount
	if active_kind in ["invasion", "revolt"]:
		_update_detail()


func _place_smoke(origin: Vector3, target: Vector3) -> void:
	if _smoke == null:
		_smoke = TownParticles.puffs(self, SMOKE_PARTICLES, 5.8, Color("#42494ab2"), 6.0)
		_smoke.name = "HorizonSmoke"
		_smoke.fixed_fps = 12
		_smoke.initial_velocity_min = 2.8
		_smoke.initial_velocity_max = 4.4
		_smoke.gravity = Vector3(1.2, 0.2, 0.4)
		_smoke.spread = 17.0
		var spread := Curve.new()
		spread.add_point(Vector2(0, 0.44))
		spread.add_point(Vector2(1, 1.75))
		_smoke.scale_amount_curve = spread
	_smoke.position = origin + (origin - target).normalized() * 22.0


func _place_revolt(at: Vector3) -> void:
	if _revolt == null:
		_revolt = Node3D.new()
		_revolt.name = "RevoltFires"
		add_child(_revolt)
		var props := Node3D.new()
		var sources := PackedVector3Array()
		for i: int in 6:
			var angle: float = 0.45 + TAU * i / 6.0
			var p := Vector3(sin(angle), 0, cos(angle)) * 9.0
			MeshKit.cylinder(props, 0.10, 1.8, p + Vector3.UP * 0.9, Palette.WOOD_DARK, 5)
			MeshKit.cone(props, 0.38, 0.88, p + Vector3.UP * 1.9, Color("#ff6e24"), 5)
			sources.append(p + Vector3.UP * 1.9)
		for p: Vector3 in [Vector3(-3.3, 0, 4.6), Vector3(4.2, 0, 7.1)]:
			MeshKit.cone(props, 0.85, 1.7, p + Vector3.UP * 0.78, Color("#e85c24"), 5)
			MeshKit.cone(props, 0.52, 1.4, p + Vector3.UP * 0.81, Color("#ffd26c"), 5)
			sources.append(p + Vector3.UP * 0.8)
		MeshKit.bake_primitives(_revolt, props, "TorchesAndFires")
		_flames = TownParticles.puffs(_revolt, FIRE_PARTICLES, 1.2, Color("#ff7635d9"), 0.85)
		_flames.fixed_fps = 12
		_flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		_flames.emission_points = sources
		_make_crowd()
	_revolt.position = at
	var town: Node3D = world.sites.get(affected_town) if world != null else null
	_revolt.rotation.y = town.rotation.y if town != null else 0.0


func _make_crowd() -> void:
	var figure := Node3D.new()
	MeshKit.box(figure, Vector3(0.49, 0.75, 0.36), Vector3.UP * 1.02, Color("#823f32"))
	MeshKit.sphere(figure, 0.24, Vector3.UP * 1.57, Color("#be9579"))
	for x: float in [-0.14, 0.14]:
		MeshKit.box(figure, Vector3(0.16, 0.57, 0.22), Vector3(x, 0.42, 0.0), Palette.WOOD_DARK)
	MeshKit.box(figure, Vector3(0.19, 0.68, 0.20), Vector3(-0.35, 1.13, 0), Color("#7a4c3b")).rotation.z = 0.27
	MeshKit.box(figure, Vector3(0.18, 0.57, 0.21), Vector3(0.34, 1.49, 0.03), Color("#be9579")).rotation.z = -0.44
	var mesh: Mesh = MeshKit.primitive_mesh(figure)
	figure.free()
	var transforms: Array[Transform3D] = []
	for i: int in 9:
		var angle: float = float(i) * 0.32 - 1.18
		var radius: float = 6.4 + float(i % 2) * 1.4
		var slot := Vector3(sin(angle) * radius, 0.0, cos(angle) * radius)
		_crowd_slots.append(slot)
		transforms.append(Transform3D(Basis(Vector3.UP, angle), slot))
	_crowd = WorldDetail.batch(mesh, transforms)
	_crowd.name = "AngryCrowd"
	_revolt.add_child(_crowd)


func _animate_crowd(delta: float) -> void:
	_crowd_time += maxf(delta, WorldDetail.AMBIENT_INTERVAL)
	for i: int in _crowd_slots.size():
		var slot: Vector3 = _crowd_slots[i]
		var sway: float = sin(_crowd_time * 7.0 + float(i) * 0.8)
		var heading: float = atan2(slot.x, slot.z) + sway * 0.22
		var basis := Basis.from_euler(Vector3(sway * 0.12, heading, 0.0))
		_crowd.multimesh.set_instance_transform(i, Transform3D(basis, slot + Vector3.UP * maxf(0.0, sway) * 0.12))


func _play_revolt_sound() -> void:
	if Game.town(affected_town) == null:
		return
	var at: Vector3 = Game.roads.position_of(affected_town)
	if Game.town(affected_town).owner == Game.PLAYER_TOWN \
			or WorldDetail.near_camera(get_viewport().get_camera_3d(), at, FIRE_RANGE, 19.0):
		Sfx.crowd(false)


func _place_pretenders(at: Vector3, owner: String) -> void:
	if _pretenders == null:
		_pretenders = Node3D.new()
		_pretenders.name = "RivalKeepBanners"
		add_child(_pretenders)
		_left_flag = _keep_banner(-2.2)
		_right_flag = _keep_banner(2.2)
	var town: Node3D = world.sites.get(affected_town) if world != null else null
	var hall: Node3D = town.find_child("TownHall", true, false) as Node3D if town != null else null
	var flag_top: Node3D = hall.find_child("FlagTop", true, false) as Node3D if hall != null else null
	_pretenders.position = flag_top.global_position if flag_top != null else at + TOWN_VISUAL.HALL_POSITION + Vector3.UP * 5.0
	_pretenders.rotation.y = town.rotation.y if town != null else 0.0
	var contest: Dictionary = Game.late_game.contest_of(Game.title_of(owner))
	var rival: String = String(contest.get("challenger", ""))
	_left_flag.material_override = MeshKit.material(MapOverlay.owner_color(owner))
	_right_flag.material_override = MeshKit.material(MapOverlay.owner_color(rival) if rival != "" else Color("#a43d75"))


func _keep_banner(x: float) -> MeshInstance3D:
	var at := Vector3(x, 0.9, 0.35)
	MeshKit.cylinder(_pretenders, 0.085, 2.4, at - Vector3.UP * 0.35, Palette.WOOD_DARK, 5)
	MeshKit.cylinder(_pretenders, 0.08, 1.6, at + Vector3.UP * 0.55, Palette.WOOD_DARK, 5).rotation.z = PI / 2.0
	return MeshKit.box(_pretenders, Vector3(1.45, 1.95, 0.11), at - Vector3.UP * 0.43, Color.WHITE)


func _show_famine() -> void:
	if _dust_mesh == null:
		_dust_mesh = PlaneMesh.new()
		_dust_mesh.size = Vector2(78, 78)
		var material := ShaderMaterial.new()
		material.shader = DUST
		_dust_mesh.material = material
	for id: String in Game.town_order:
		if _dry_ground.has(id):
			continue
		var dust := MeshInstance3D.new()
		dust.name = "Famine_" + id
		dust.mesh = _dust_mesh
		dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dust.visibility_range_end = 330.0
		dust.position = Game.roads.position_of(id) + Vector3.UP * 0.045
		add_child(dust)
		_dry_ground[id] = dust


static func is_foreign(army: Army) -> bool:
	if army == null or not Game.is_npc_faction(army.owner) or army.owner == "neutral":
		return false
	var crisis: Dictionary = Game.late_game.crisis
	return (crisis.get("kind") == "invasion" and int(crisis.get("army", -1)) == army.id) \
		or army.name == "Foreign host"


## Forked cloth and a pale chevron distinguish the host at either map zoom.
static func foreign_banner(height: float) -> Node3D:
	var banner := Node3D.new()
	var cloth := Node3D.new()
	MeshKit.cylinder(cloth, 0.065, height, Vector3.UP * height * 0.5, Palette.WOOD_DARK, 6)
	var top: float = height - 0.12
	MeshKit.box(cloth, Vector3(2.05, 0.56, 0.12), Vector3(0.96, top - 0.33, 0), FOREIGN_COLOR)
	for x: float in [0.39, 1.55]:
		MeshKit.box(cloth, Vector3(0.86, 0.75, 0.10), Vector3(x, top - 0.84, 0), FOREIGN_INK)
	for x: float in [0.66, 1.26]:
		var stripe: MeshInstance3D = MeshKit.box(cloth, Vector3(0.69, 0.16, 0.16),
			Vector3(x, top - 0.37, 0), Color("#e1eee2"))
		stripe.rotation.z = 0.5 if x < 1.0 else -0.5
	MeshKit.bake_primitives(banner, cloth, "ForeignStandard")
	return banner

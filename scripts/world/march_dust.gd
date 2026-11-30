class_name MarchDust
extends RefCounted
## A small emitter pool shared across the armies in sight. Particles stay in
## world space while the emitter follows the rear of its assigned formation.

const CAPS: Array[int] = [0, 3, 6]
const PUFFS := 8
const RANGE := 105.0

var _pool: Array[CPUParticles3D] = []
var _assigned: Array[int] = []
var _interval: float = 0.0
var _last_cap: int = 0


func update(parent: Node3D, visuals: Dictionary, delta: float) -> void:
	var cap: int = active_cap()
	if cap <= 0 and _pool.is_empty():
		return
	_interval -= delta
	if _interval <= 0.0 or cap != _last_cap:
		_interval = WorldDetail.AMBIENT_INTERVAL
		_last_cap = cap
		_assign(parent, visuals, cap)
	for i: int in _assigned.size():
		var id: int = _assigned[i]
		var visual: Node3D = visuals.get(id)
		var army: Army = Game.army(id) if id >= 0 else null
		var moving: bool = can_emit(army) and visual != null and visual.visible
		var puff: CPUParticles3D = _pool[i]
		if moving:
			puff.global_position = visual.to_global(Vector3(0.0, 0.14, -clampf(army.size() * 0.62, 1.6, 12.0)))
		if puff.emitting != moving:
			puff.emitting = moving


static func active_cap() -> int:
	return CAPS[Settings.graphics_quality] if Settings.particles_enabled() and not Settings.reduce_motion else 0


static func can_emit(army: Army) -> bool:
	return army != null and army.state == Army.State.MARCHING and army.engagement_id < 0 		and not Game.paused and not Game.match_over


func _assign(parent: Node3D, visuals: Dictionary, cap: int) -> void:
	var camera: Camera3D = parent.get_viewport().get_camera_3d()
	var candidates: Array[int] = []
	if cap > 0 and camera != null:
		for id: int in visuals:
			var visual: Node3D = visuals[id]
			if not can_emit(Game.army(id)) or not WorldDetail.near_camera(camera, visual.global_position, RANGE, 10.0):
				continue
			candidates.append(id)
			if candidates.size() == cap:
				break
	for i: int in _assigned.size():
		var id: int = _assigned[i]
		if id >= 0 and candidates.has(id):
			candidates.erase(id)
		else:
			_assigned[i] = -1
			_pool[i].hide()
	for id: int in candidates:
		var slot: int = _assigned.find(-1)
		if slot < 0:
			slot = _pool.size()
			_pool.append(_emitter(parent))
			_assigned.append(-1)
		var emitter: CPUParticles3D = _pool[slot]
		var desired: int = Settings.particle_count(PUFFS)
		if emitter.amount != desired:
			emitter.amount = desired
		_assigned[slot] = id
		emitter.show()
		emitter.restart()


static func _emitter(parent: Node3D) -> CPUParticles3D:
	var emitter: CPUParticles3D = TownParticles.puffs(parent, PUFFS, 1.35, Color(0.76, 0.64, 0.44, 0.46), 1.34)
	emitter.name = "MarchDust"
	emitter.fixed_fps = 12
	emitter.gravity = Vector3(0.25, 0.45, 0.14)
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emitter.emission_box_extents = Vector3(0.75, 0.08, 0.35)
	return emitter

class_name ConstructionSite
extends Node3D
## A temporary frame whose height tracks the sim queue. Existing work can
## keep producing under a frame while an upgrade is in progress.

var footprint: Vector2 = Vector2(4.0, 3.6)
var height: float = 3.6
var foundation_needed: bool = true
var repair: bool = false
var _frame: Node3D
var _foundation: Node3D
var _worker: TownWorker
var _dust: CPUParticles3D
const DUST_COUNT := 4

var _hammer_time: float = 0.0
var _detail_wait: float = 0.0


func _ready() -> void:
	var half: Vector2 = footprint / 2.0
	_frame = Node3D.new()
	_frame.name = "Frame"
	add_child(_frame)
	var framing := Node3D.new()
	for side: int in [-1, 1]:
		var x: float = side * half.x
		for z: float in [-half.y, half.y]:
			MeshKit.box(framing, Vector3(0.17, height, 0.17), Vector3(x, height / 2.0, z), Palette.TIMBER)
		for y: float in [height * 0.38, height * 0.85]:
			MeshKit.box(framing, Vector3(0.14, 0.14, footprint.y + 0.18), Vector3(x, y, 0), Palette.WOOD_DARK)
		var diagonal := Vector3(0, height * 0.76, side * footprint.y)
		var brace: MeshInstance3D = MeshKit.box(framing, Vector3(0.12, diagonal.length(), 0.12),
			Vector3(x, diagonal.y / 2.0 + 0.15, 0), Palette.TIMBER)
		brace.rotation.x = atan2(diagonal.z, diagonal.y)
	for z: float in [-half.y, half.y]:
		MeshKit.box(framing, Vector3(footprint.x + 0.12, 0.16, 0.17), Vector3(0, height * 0.85, z), Palette.WOOD_DARK)
	MeshKit.box(framing, Vector3(0.72, 0.13, footprint.y), Vector3(-half.x, height * 0.80, 0), Palette.TIMBER)
	MeshKit.bake_primitives(_frame, framing, "Timber")
	(_frame.get_node("Timber") as MeshInstance3D).visibility_range_end = WorldDetail.AMBIENT_DISTANCE
	if foundation_needed:
		_foundation = Node3D.new()
		_foundation.name = "Foundation"
		add_child(_foundation)
		var masonry := Node3D.new()
		MeshKit.box(masonry, Vector3(footprint.x * 0.88, 0.42, footprint.y * 0.84),
			Vector3(0, 0.28, 0), Palette.STONE_DARK)
		for i: int in 4:
			MeshKit.box(masonry, Vector3(footprint.x * 0.207, 0.27, footprint.y * 0.85),
				Vector3(footprint.x * (i - 1.5) * 0.218, 0.52, 0), Palette.STONE)
		MeshKit.bake_primitives(_foundation, masonry, "Masonry")
	set_progress(0.0)
	set_process(false)
	if DisplayServer.get_name() == "headless":
		return
	_worker = TownWorker.new()
	_worker.name = "Worker"
	_worker.position = Vector3(half.x + 0.4, 0.08, half.y * 0.6)
	_worker.rotation.y = -PI / 2.0
	add_child(_worker)
	_worker.build(Color(0.42, 0.36, 0.27), true)
	_dust = TownParticles.puffs(self, DUST_COUNT, 0.6, Color(0.79, 0.66, 0.48, 0.65), 0.66)
	_dust.one_shot = true
	_dust.position = _worker.position + Vector3(-0.40, 0.62, 0)
	Settings.changed.connect(_apply_quality)
	set_process(true)


func set_active(active: bool) -> void:
	visible = active
	_detail_wait = 0.0
	_hammer_time = 0.0
	set_process(active and _worker != null)
	if _dust != null:
		_dust.emitting = false


func set_progress(progress: float) -> void:
	_frame.scale.y = lerpf(0.30, 1.0, progress)
	if _foundation != null:
		_foundation.scale.y = lerpf(0.34, 1.0, progress)


func _process(delta: float) -> void:
	_detail_wait -= delta
	if _detail_wait <= 0.0:
		_detail_wait = WorldDetail.AMBIENT_INTERVAL
		var camera: Camera3D = get_viewport().get_camera_3d()
		_worker.visible = WorldDetail.near_camera(camera, global_position, WorldDetail.AMBIENT_DISTANCE, 5.0)
		_dust.visible = _worker.visible and Settings.particles_enabled()
	if not _worker.visible or Game.paused or Game.match_over:
		return
	var previous: float = _hammer_time
	_hammer_time = fposmod(_hammer_time + delta * 1.6, 1.0)
	if _hammer_time < previous and _dust.visible:
		_dust.restart()
	_worker.hammer_swing(_hammer_time)


func _apply_quality() -> void:
	var count: int = Settings.particle_count(DUST_COUNT)
	if _dust.amount != count:
		_dust.amount = count


static func add_rubble(parent: Node3D, width: float) -> void:
	var rubble := Node3D.new()
	rubble.name = "Rubble"
	parent.add_child(rubble)
	for i: int in 7:
		var a: float = i * 2.4
		var radius: float = width * (0.37 + 0.04 * (i % 3))
		var size: float = 0.28 + 0.11 * (i % 4)
		var stone: MeshInstance3D = MeshKit.box(rubble, Vector3(size * 1.5, size, size),
			Vector3(sin(a) * radius, 0.12 + size * 0.3, cos(a) * radius), Palette.STONE_DARK, a)
		stone.rotation.z = 0.24 * sin(a)
	for side: int in [-1, 1]:
		MeshKit.box(rubble, Vector3(0.23, 0.19, width * 0.34),
			Vector3(width * side * 0.3, 0.22, width * 0.32), Palette.WOOD_DARK, side * 0.55)

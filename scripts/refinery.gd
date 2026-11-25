class_name Refinery
extends StaticBody3D
## Presents the furnace and its bench. Town binds the production controls
## after construction and the economy advances both manual and worker batches.

const INGOT_SCENE: PackedScene = preload("res://scenes/props/iron_ingot.tscn")
const BENCH_COLUMNS: int = 3
const BENCH_ROWS: int = 2

@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var smelt_seconds: float = 5.0

@onready var hopper: OreHopper = $OreHopper
@onready var lever: SmeltLever = $SmeltLever
@onready var assign_lever: SawyerLever = $AssignSmelter
## Stand point for the roster worker. Future hauling can pick up from BenchOutput.
@onready var worker_spot: Marker3D = $SmelterWorkPoint
@onready var bench_output: Node3D = $BenchOutput
@onready var _fire: MeshInstance3D = $Furnace/Fire
@onready var _fire_material: StandardMaterial3D = _fire.material_override as StandardMaterial3D
@onready var _light: OmniLight3D = $Furnace/FireLight
@onready var _smoke: CPUParticles3D = $Chimney/Smoke
@onready var _rumble: AudioStreamPlayer3D = $Furnace/Rumble

var _smelter: RefinerySmelter
var _footprint: WorkerFootprint
var _heat: float = 0.0


func _ready() -> void:
	_footprint = WorkerFootprint.new(self, $Footprint)
	set_process(false)


func bind(economy: HubEconomy) -> void:
	_smelter = economy.open_refinery(worker_spot.global_position, smelt_seconds)
	_smelter.ingot_finished.connect(_pop_ingot)
	hopper.bind(_smelter)
	lever.bind(_smelter)
	assign_lever.bind(economy)
	if DisplayServer.get_name() != "headless":
		_rumble.stream = _furnace_loop()
	_smoke.emitting = true
	set_process(true)


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)


func _process(delta: float) -> void:
	var target: float = 1.0 if _smelter.is_smelting() else 0.0
	_heat = move_toward(_heat, target, delta * 1.8)
	_fire_material.emission_energy_multiplier = lerpf(0.65, 3.5, _heat)
	_light.light_energy = lerpf(0.35, 2.3, _heat)
	_smoke.scale_amount_max = lerpf(0.30, 0.72, _heat)
	_smoke.speed_scale = lerpf(0.65, 1.5, _heat)
	if _rumble.stream == null:
		return
	if _heat > 0.0:
		_rumble.volume_db = linear_to_db(_heat * 0.45)
		if not _rumble.playing:
			_rumble.play()
	elif _rumble.playing:
		_rumble.stop()


func _pop_ingot() -> void:
	var ingot: IronPickup = INGOT_SCENE.instantiate() as IronPickup
	bench_output.add_child(ingot)
	ingot.picked_up.connect(_arrange_ingots)
	_arrange_ingots()
	var rest: float = ingot.view.position.y
	ingot.view.position.y += 0.38
	var landing: Tween = ingot.create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	landing.tween_property(ingot.view, "position:y", rest, 0.32)


func _arrange_ingots() -> void:
	var index: int = 0
	for child: Node in bench_output.get_children():
		if child.is_queued_for_deletion():
			continue
		var column: int = index % BENCH_COLUMNS
		var row: int = floori(float(index) / BENCH_COLUMNS) % BENCH_ROWS
		var layer: int = floori(float(index) / (BENCH_COLUMNS * BENCH_ROWS))
		(child as Node3D).position = Vector3((column - 1) * 0.49, layer * 0.16, -row * 0.31)
		index += 1


## One second of low harmonics with a pulsing undertone, looped in memory.
static func _furnace_loop() -> AudioStreamWAV:
	const MIX_RATE: int = 8000
	var samples: PackedByteArray = PackedByteArray()
	samples.resize(MIX_RATE * 2)
	for index: int in MIX_RATE:
		var phase: float = float(index) * TAU / MIX_RATE
		var pulse: float = 0.7 + 0.3 * cos(phase * 5.0)
		var tone: float = sin(phase * 36.0) * 0.49 + sin(phase * 57.0) * 0.29 + sin(phase * 107.0) * 0.18
		samples.encode_s16(index * 2, roundi(tone * pulse * 13000.0))
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = MIX_RATE
	stream.data = samples
	return stream

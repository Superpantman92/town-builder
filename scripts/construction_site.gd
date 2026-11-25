class_name ConstructionSite
extends StaticBody3D
## The visible, workable site for one `ConstructionSiteRecord`.
##
## Shared by every building: stakes and a log hopper while it waits for logs,
## then a foundation, a timber scaffold, and finally the finished model rising
## out of the ground. Dust and a hammer sound play as work lands. The player
## delivers logs and hammers here; workers hammer through `HubWorkerJob`.
## Emits `finished` once the model is fully up; `Town` then adopts the model.

signal finished(site: ConstructionSite)
## Fired whenever a hammer blow (player or worker) lands visibly. Sound hook.
signal hammered()

const CUT_LOG: PackedScene = preload("res://scenes/props/cut_log.tscn")
const FOUNDATION_HEIGHT: float = 0.16
const FRAME_HEIGHT: float = 2.3
## Worker work between two visible hammer blows.
const WORK_PER_BLOW: float = 0.6

## Work seconds one player hammer strike adds (a worker adds 1 per second).
@export_range(0.05, 5.0, 0.05, "or_greater") var player_hammer_work: float = 0.4
@export_range(0.05, 3.0, 0.05, "or_greater", "suffix:s") var hammer_cooldown: float = 0.35

@onready var _collision: CollisionShape3D = $Collision
@onready var _dust: CPUParticles3D = $Dust
@onready var _hammer_sound: AudioStreamPlayer3D = $HammerSound
@onready var _reject_sound: AudioStreamPlayer3D = $RejectSound
@onready var _label: Label3D = $Label

var record: ConstructionSiteRecord
## The finished building, rising during the last stage. Town adopts it.
var model: Node3D
var hammer_blows: int = 0

var _foundation: Node3D
var _frame: Node3D
var _hopper_logs: Node3D
var _footprint: WorkerFootprint
var _cooldown_remaining: float = 0.0
var _blow_work: float = 0.0
var _model_layer: int = 0


## Call before adding the site to the tree.
func setup(site_record: ConstructionSiteRecord) -> void:
	record = site_record


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	var size: Vector2 = record.recipe.footprint
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(size.x, 0.3, size.y)
	_collision.shape = shape
	_collision.position = Vector3(0.0, 0.15, 0.0)
	_footprint = WorkerFootprint.new(self, _collision)
	_build_stakes(size)
	_foundation = _build_foundation(size)
	_frame = _build_frame(size)
	if record.recipe.pays_with_logs():
		_hopper_logs = _build_hopper(size)
	_build_model()
	record.logs_changed.connect(_on_logs_changed)
	record.stage_changed.connect(_on_stage_changed)
	record.worked.connect(_on_worked)
	record.completed.connect(_on_completed)
	_label.position = Vector3(0.0, FRAME_HEIGHT + 0.7, 0.0)
	_refresh()


func _physics_process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_cooldown_remaining = maxf(0.0, _cooldown_remaining - delta)


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)


func can_interact(actor: Node) -> bool:
	if record == null or not actor is Player:
		return false
	var player: Player = actor as Player
	if record.needs_logs():
		# Stay targeted with any carried item so a stone is refused here, not dropped.
		return player.is_carrying()
	return record.accepts_work() and not player.is_carrying()


func prompt_text(actor: Node) -> String:
	var name_text: String = record.recipe.display_name
	if record.needs_logs():
		var count: String = "%d/%d" % [record.logs_delivered, record.logs_required()]
		var player: Player = actor as Player
		if player != null and player.carried_wood > 0:
			return "[Click / E] Deliver log to %s (%s)" % [name_text, count]
		return "%s site wants logs (%s)" % [name_text, count]
	return "[Click / E] Hammer %s (%s %d%%)" % [
		name_text, record.stage_name(), roundi(record.stage_progress() * 100.0)
	]


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var player: Player = actor as Player
	if record.needs_logs():
		if player.carried_wood > 0:
			record.deliver_log()
			player.drop_log()
		else:
			_reject_sound.play()
		return
	_strike(player)


## Holding E keeps hammering on the cooldown, like mining a rock.
func interact_held(actor: Node, _delta: float) -> void:
	if _cooldown_remaining <= 0.0 and record.accepts_work() and can_interact(actor):
		_strike(actor as Player)


func interact_position() -> Vector3:
	return to_global(Vector3(0.0, 0.6, record.recipe.footprint.y * 0.5 + 0.2))


func _strike(player: Player) -> void:
	_cooldown_remaining = hammer_cooldown
	player.play_mining_strike()
	_blow_work = 0.0
	_play_blow()
	record.add_work(player_hammer_work)


func _on_worked(amount: float) -> void:
	_refresh()
	_blow_work += amount
	if _blow_work >= WORK_PER_BLOW:
		_blow_work = 0.0
		_play_blow()


func _play_blow() -> void:
	hammer_blows += 1
	_hammer_sound.play()
	_dust.restart()
	_dust.emitting = true
	hammered.emit()


func _on_logs_changed(_delivered: int, _required: int) -> void:
	_refresh()
	_show_hopper()


func _on_stage_changed(_stage: ConstructionSiteRecord.Stage) -> void:
	_refresh()
	_dust.restart()
	_dust.emitting = true


func _on_completed() -> void:
	_refresh()
	if model != null and model is CollisionObject3D:
		(model as CollisionObject3D).collision_layer = _model_layer
	finished.emit(self)


## Hands the finished model to `new_parent`, keeping its global pose.
func release_model(new_parent: Node) -> Node3D:
	var finished_model: Node3D = model
	model = null
	if finished_model != null:
		finished_model.reparent(new_parent)
	return finished_model


func _refresh() -> void:
	var foundation: float = record.progress_of(ConstructionSiteRecord.Stage.FOUNDATION)
	var frame: float = record.progress_of(ConstructionSiteRecord.Stage.FRAME)
	var rise: float = record.progress_of(ConstructionSiteRecord.Stage.RISING)
	_foundation.visible = foundation > 0.0
	_foundation.scale = Vector3(1.0, maxf(foundation, 0.05), 1.0)
	_frame.visible = frame > 0.0 and rise < 1.0
	_frame.scale = Vector3(1.0, maxf(frame, 0.05), 1.0)
	if _hopper_logs != null:
		_hopper_logs.get_parent().visible = record.needs_logs()
	if model != null:
		model.visible = rise > 0.0
		model.position.y = lerpf(-_model_height(), 0.0, rise)
	_label.text = "%s\n%s" % [record.recipe.display_name, _status_text()]


func _status_text() -> String:
	if record.needs_logs():
		return "LOGS %d/%d" % [record.logs_delivered, record.logs_required()]
	if record.is_complete():
		return "Done"
	return "%s %d%%" % [record.stage_name(), roundi(record.stage_progress() * 100.0)]


func _model_height() -> float:
	return FRAME_HEIGHT + 0.2


func _build_stakes(size: Vector2) -> void:
	var stakes: Node3D = Node3D.new()
	stakes.name = "Stakes"
	add_child(stakes)
	var half: Vector2 = size * 0.5
	for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y),
			Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
		BuildPalette.block(stakes, Vector3(corner.x, 0.3, corner.y), Vector3(0.08, 0.6, 0.08), BuildPalette.TIMBER)
	# Survey rope around the plot.
	BuildPalette.block(stakes, Vector3(0.0, 0.5, -half.y), Vector3(size.x, 0.025, 0.025), BuildPalette.ROPE)
	BuildPalette.block(stakes, Vector3(0.0, 0.5, half.y), Vector3(size.x, 0.025, 0.025), BuildPalette.ROPE)
	BuildPalette.block(stakes, Vector3(-half.x, 0.5, 0.0), Vector3(0.025, 0.025, size.y), BuildPalette.ROPE)
	BuildPalette.block(stakes, Vector3(half.x, 0.5, 0.0), Vector3(0.025, 0.025, size.y), BuildPalette.ROPE)


func _build_foundation(size: Vector2) -> Node3D:
	var foundation: Node3D = Node3D.new()
	foundation.name = "Foundation"
	add_child(foundation)
	BuildPalette.block(foundation, Vector3(0.0, FOUNDATION_HEIGHT * 0.5, 0.0),
		Vector3(size.x, FOUNDATION_HEIGHT, size.y), BuildPalette.STONE)
	BuildPalette.block(foundation, Vector3(0.0, FOUNDATION_HEIGHT + 0.02, 0.0),
		Vector3(size.x - 0.3, 0.04, size.y - 0.3), BuildPalette.FRESH_WOOD)
	return foundation


func _build_frame(size: Vector2) -> Node3D:
	var frame: Node3D = Node3D.new()
	frame.name = "Frame"
	add_child(frame)
	var half: Vector2 = size * 0.5 + Vector2(0.15, 0.15)
	var post_size: Vector3 = Vector3(0.12, FRAME_HEIGHT, 0.12)
	for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y),
			Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
		BuildPalette.block(frame, Vector3(corner.x, FRAME_HEIGHT * 0.5, corner.y), post_size, BuildPalette.FRESH_WOOD)
	for z: float in [-half.y, half.y]:
		BuildPalette.block(frame, Vector3(0.0, FRAME_HEIGHT, z), Vector3(size.x + 0.4, 0.1, 0.1), BuildPalette.FRESH_WOOD)
		# Scaffold walk boards half way up.
		BuildPalette.block(frame, Vector3(0.0, FRAME_HEIGHT * 0.5, z + signf(z) * 0.2),
			Vector3(size.x + 0.3, 0.05, 0.3), BuildPalette.TIMBER)
		var brace: MeshInstance3D = BuildPalette.block(frame, Vector3(0.0, FRAME_HEIGHT * 0.5, z),
			Vector3(0.07, sqrt(size.x * size.x + FRAME_HEIGHT * FRAME_HEIGHT), 0.07), BuildPalette.TIMBER)
		brace.rotation.z = atan2(size.x, FRAME_HEIGHT)
	for x: float in [-half.x, half.x]:
		BuildPalette.block(frame, Vector3(x, FRAME_HEIGHT, 0.0), Vector3(0.1, 0.1, size.y + 0.4), BuildPalette.FRESH_WOOD)
	return frame


## A labelled crate at the front-left corner that fills with delivered logs.
func _build_hopper(size: Vector2) -> Node3D:
	var hopper: Node3D = Node3D.new()
	hopper.name = "Hopper"
	hopper.position = Vector3(-size.x * 0.5 + 0.55, 0.0, size.y * 0.5 + 0.45)
	add_child(hopper)
	BuildPalette.block(hopper, Vector3(0.0, 0.06, 0.0), Vector3(1.0, 0.12, 0.6), BuildPalette.TIMBER)
	BuildPalette.block(hopper, Vector3(-0.5, 0.3, 0.0), Vector3(0.06, 0.6, 0.6), BuildPalette.TIMBER)
	BuildPalette.block(hopper, Vector3(0.5, 0.3, 0.0), Vector3(0.06, 0.6, 0.6), BuildPalette.TIMBER)
	var sign_label: Label3D = BuildPalette.label(hopper, "LOGS", Vector3(0.0, 0.75, 0.0), 40)
	sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var logs: Node3D = Node3D.new()
	logs.name = "Logs"
	hopper.add_child(logs)
	return logs


func _show_hopper() -> void:
	if _hopper_logs == null:
		return
	var shown: int = mini(record.logs_delivered, 12)
	while _hopper_logs.get_child_count() > shown:
		_hopper_logs.get_child(-1).free()
	for index: int in range(_hopper_logs.get_child_count(), shown):
		var log_view: Node3D = CUT_LOG.instantiate() as Node3D
		log_view.position = Vector3(0.0, 0.18 + floori(index / 4.0) * 0.2, (index % 4 - 1.5) * 0.13)
		log_view.scale = Vector3(0.5, 1.0, 1.0)
		_hopper_logs.add_child(log_view)


## The finished scene, parked under ground and non-solid until it has risen.
func _build_model() -> void:
	if record.recipe.scene == null:
		return
	model = record.recipe.scene.instantiate() as Node3D
	if record.recipe.node_name != "":
		model.name = record.recipe.node_name
	if model is CollisionObject3D:
		_model_layer = (model as CollisionObject3D).collision_layer
		(model as CollisionObject3D).collision_layer = 0
	model.visible = false
	add_child(model)

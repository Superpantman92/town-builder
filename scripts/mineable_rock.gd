class_name MineableRock
extends StaticBody3D
## A rock the leader can strike for stone. Left-click (when the camera-centre
## ray is on the rock) or press/hold `E` to strike it with the chopping pose;
## after `strikes_to_crack` strikes it pops a stone chunk. Both input paths
## land through `Player.play_mining_strike()`, which also starts the shared
## click-swing cooldown, so a click and a held `E` cannot out-pace each other.
## After `chunk_yield` chunks the rock depletes and respawns following
## `respawn_seconds`, the same idea as `HarvestableTree` regrowth. Workers
## never mine; only the player interacts with this scene.

const STONE_CHUNK: PackedScene = preload("res://scenes/props/stone_chunk.tscn")
const DEPLETED_SCALE: float = 0.4

@export_range(1, 20) var strikes_to_crack: int = 5
@export_range(1, 12) var chunk_yield: int = 3
@export_range(0.05, 3.0, 0.05, "or_greater", "suffix:s") var strike_cooldown: float = 0.35
@export_range(0.5, 120.0, 0.5, "or_greater", "suffix:s") var respawn_seconds: float = 24.0

@onready var rock_mesh: MeshInstance3D = $Rock
@onready var clink: AudioStreamPlayer3D = $Clink
@onready var dust: CPUParticles3D = $Dust

var strikes_done: int = 0
var chunks_remaining: int
var is_depleted: bool = false

var _cooldown_remaining: float = 0.0
var _respawn_elapsed: float = 0.0


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	chunks_remaining = chunk_yield


func _physics_process(delta: float) -> void:
	advance(delta)


## Ticks the strike cooldown and, once depleted, the respawn timer. A plain
## method (rather than relying on `_physics_process`) so tests can jump the
## clock without waiting on real frames.
func advance(delta: float) -> void:
	_cooldown_remaining = maxf(0.0, _cooldown_remaining - delta)
	if is_depleted:
		_respawn_elapsed += delta
		if _respawn_elapsed >= respawn_seconds:
			_respawn()


func can_interact(_actor: Node) -> bool:
	return not is_depleted


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Mine rock"


## A tap always lands a strike immediately.
func interact(actor: Node) -> void:
	_strike(actor)


## A held `E` repeats strikes at `strike_cooldown` while this rock is targeted.
func interact_held(actor: Node, _delta: float) -> void:
	if _cooldown_remaining <= 0.0:
		_strike(actor)


func _strike(actor: Node) -> void:
	if is_depleted:
		return
	_cooldown_remaining = strike_cooldown
	if actor.has_method("play_mining_strike"):
		actor.call("play_mining_strike")
	clink.play()
	dust.restart()
	dust.emitting = true
	strikes_done += 1
	if strikes_done >= strikes_to_crack:
		strikes_done = 0
		_pop_chunk()


func _pop_chunk() -> void:
	chunks_remaining -= 1
	var chunk: Node3D = STONE_CHUNK.instantiate() as Node3D
	get_parent().add_child(chunk)
	var offset: Vector3 = Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35))
	chunk.global_position = global_position + Vector3.UP * 0.5 + offset
	if chunks_remaining <= 0:
		_deplete()


func _deplete() -> void:
	is_depleted = true
	_respawn_elapsed = 0.0
	rock_mesh.scale = Vector3.ONE * DEPLETED_SCALE


func _respawn() -> void:
	is_depleted = false
	chunks_remaining = chunk_yield
	strikes_done = 0
	rock_mesh.scale = Vector3.ONE

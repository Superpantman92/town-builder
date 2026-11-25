class_name MineableRock
extends StaticBody3D
## A deposit the leader can strike for stone or ore. Left-click (when the
## camera-centre ray is on it) or press/hold `E` to strike it with the chopping pose;
## after `strikes_to_crack` strikes it pops a chunk. Both input paths
## land through `Player.play_mining_strike()`, which also starts the shared
## click-swing cooldown, so a click and a held `E` cannot out-pace each other.
## After `chunk_yield` chunks the rock depletes and respawns following
## `respawn_seconds`, the same idea as `HarvestableTree` regrowth.
##
## Chunk count, depletion, and respawn live in a `RockRecord` (#49) so
## stonemasons can mine the same rock in the sim. Once `Town.bind_rock()` hands
## the record to the hub economy, the sim ticks the respawn timer instead.

const STONE_CHUNK: PackedScene = preload("res://scenes/props/stone_chunk.tscn")
const DEPLETED_SCALE: float = 0.4

@export_range(1, 20) var strikes_to_crack: int = 5
@export_range(1, 12) var chunk_yield: int = 3
@export_range(0.05, 3.0, 0.05, "or_greater", "suffix:s") var strike_cooldown: float = 0.35
@export_range(0.5, 120.0, 0.5, "or_greater", "suffix:s") var respawn_seconds: float = 24.0
@export var chunk_scene: PackedScene = STONE_CHUNK
@export var mining_prompt: String = "[Click / E] Mine rock"
## With a vein node, only the ore disappears on depletion. Stone scales the mesh.
@export var ore_veins: Node3D
## When positive, drop the chunk on the ground on the player's side of the rock.
@export var chunk_drop_distance: float = 0.0

@onready var rock_mesh: MeshInstance3D = $Rock
@onready var clink: AudioStreamPlayer3D = $Clink
@onready var dust: CPUParticles3D = $Dust

var strikes_done: int = 0
var record: RockRecord
var chunks_remaining: int:
	get:
		return record.chunks_remaining
var is_depleted: bool:
	get:
		return record.is_depleted
## True once a hub economy advances `record`; this node then only shows it.
var sim_driven: bool = false
var mining_enabled: bool = true

var _cooldown_remaining: float = 0.0


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	record = RockRecord.new(global_position, chunk_yield, respawn_seconds)
	record.chunk_taken.connect(_on_chunk_taken)
	record.depleted_changed.connect(_on_depleted_changed)


func _physics_process(delta: float) -> void:
	advance(delta)


## Ticks the strike cooldown and, once depleted, the respawn timer. A plain
## method (rather than relying on `_physics_process`) so tests can jump the
## clock without waiting on real frames.
func advance(delta: float) -> void:
	_cooldown_remaining = maxf(0.0, _cooldown_remaining - delta)
	if not sim_driven:
		record.advance(delta)


func can_interact(_actor: Node) -> bool:
	return mining_enabled and not is_depleted


func yields_stone() -> bool:
	return chunk_scene == STONE_CHUNK


func prompt_text(actor: Node) -> String:
	return mining_prompt if can_interact(actor) else ""


## A tap always lands a strike immediately.
func interact(actor: Node) -> void:
	_strike(actor)


## A held `E` repeats strikes at `strike_cooldown` while this rock is targeted.
func interact_held(actor: Node, _delta: float) -> void:
	if _cooldown_remaining <= 0.0:
		_strike(actor)


func _strike(actor: Node) -> void:
	if not can_interact(actor):
		return
	_cooldown_remaining = strike_cooldown
	if actor.has_method("play_mining_strike"):
		actor.call("play_mining_strike")
	_play_strike_effects()
	strikes_done += 1
	if strikes_done >= strikes_to_crack:
		strikes_done = 0
		_pop_chunk(actor)


func _pop_chunk(actor: Node) -> void:
	if record.take_chunk() <= 0:
		return
	var chunk: Node3D = chunk_scene.instantiate() as Node3D
	get_parent().add_child(chunk)
	var offset: Vector3 = Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35))
	var origin: Vector3 = global_position + Vector3.UP * 0.5
	if chunk_drop_distance > 0.0:
		var outward: Vector3 = Vector3.BACK
		if actor is Node3D:
			var toward_actor: Vector3 = (actor as Node3D).global_position - global_position
			toward_actor.y = 0.0
			if toward_actor.length_squared() > 0.01:
				outward = toward_actor.normalized()
		origin = global_position + outward * chunk_drop_distance
	chunk.global_position = origin + offset


func _play_strike_effects() -> void:
	clink.play()
	dust.restart()
	dust.emitting = true


## A chunk from either the player or a mason cracks a plain stone rock a little.
func _on_chunk_taken(remaining: int) -> void:
	if not is_inside_tree():
		return
	_play_strike_effects()
	if ore_veins == null and remaining > 0:
		var cracked: float = lerpf(DEPLETED_SCALE, 1.0, 0.55 + 0.45 * float(remaining) / chunk_yield)
		rock_mesh.scale = Vector3.ONE * cracked


func _on_depleted_changed(depleted: bool) -> void:
	strikes_done = 0
	if ore_veins != null:
		ore_veins.visible = not depleted
		if not depleted:
			_cooldown_remaining = 0.0
	else:
		rock_mesh.scale = Vector3.ONE * (DEPLETED_SCALE if depleted else 1.0)

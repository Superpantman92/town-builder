class_name RockRecord
extends RefCounted
## One mineable rock without meshes, the stone counterpart of `TreeRecord`.
##
## The player (through `MineableRock`) and stonemasons (through
## `MasonWorkerJob`) share the same chunk count, depletion, and respawn timer.

signal chunk_taken(remaining: int)
signal depleted_changed(depleted: bool)

const UNCLAIMED: int = -1
const DEFAULT_CHUNK_YIELD: int = 3
const DEFAULT_RESPAWN_SECONDS: float = 24.0
## How far from the rock's centre a mason stands to strike it.
const DEFAULT_REACH: float = 1.35

var position: Vector3
var chunk_yield: int = DEFAULT_CHUNK_YIELD
var chunks_remaining: int = DEFAULT_CHUNK_YIELD
var respawn_seconds: float = DEFAULT_RESPAWN_SECONDS
var reach: float = DEFAULT_REACH
var is_depleted: bool = false
## Id of the mason mining this rock, or `UNCLAIMED`.
var claimed_by: int = UNCLAIMED

var _respawn_elapsed: float = 0.0


func _init(
	rock_position: Vector3 = Vector3.ZERO, chunks: int = DEFAULT_CHUNK_YIELD,
	respawn: float = DEFAULT_RESPAWN_SECONDS
) -> void:
	position = rock_position
	chunk_yield = maxi(chunks, 1)
	chunks_remaining = chunk_yield
	respawn_seconds = maxf(respawn, 0.01)


func is_available() -> bool:
	return not is_depleted and chunks_remaining > 0 and claimed_by == UNCLAIMED


## Breaks one chunk off. Returns 1, or 0 when the rock is already depleted.
func take_chunk() -> int:
	if is_depleted or chunks_remaining <= 0:
		return 0
	chunks_remaining -= 1
	chunk_taken.emit(chunks_remaining)
	if chunks_remaining <= 0:
		is_depleted = true
		_respawn_elapsed = 0.0
		claimed_by = UNCLAIMED
		depleted_changed.emit(true)
	return 1


## Ticks the respawn timer of a depleted rock.
func advance(delta: float) -> void:
	if not is_depleted:
		return
	_respawn_elapsed += maxf(delta, 0.0)
	if _respawn_elapsed >= respawn_seconds:
		is_depleted = false
		chunks_remaining = chunk_yield
		_respawn_elapsed = 0.0
		depleted_changed.emit(false)


## Where a mason coming from `from` stands to strike the rock.
func work_position(from: Vector3) -> Vector3:
	var away: Vector3 = from - position
	away.y = 0.0
	if away.length() < 0.01:
		away = Vector3.BACK
	return position + away.normalized() * reach

class_name Replay
extends RefCounted
## Issue #217: a recorded match. The match settings (seed, map, difficulty,
## rivals, mission) plus every player command (a public `Game` API call made
## outside the simulation step) stamped with the fixed tick it ran before and
## the clock. Played back by `Game.start_replay()`; since the sim is
## deterministic on its fixed tick, the same commands on the same ticks give
## the same end state (`end_hash`). Saved as JSON to user://replays/<seed>.json.
## Arguments are stored with var_to_str so ints, floats and dictionaries keep
## their types through JSON.

const DIR := "user://replays"
const FORMAT := 1

var seed_value: int = 0
var difficulty: String = "normal"
var ai_count: int = 3
var map_style: String = "classic"
var map_size: String = "normal"
var mission_id: String = ""
var skip_story: bool = false
## Session flags captured on the first tick (main.gd turns these on).
var flags: Dictionary = {}
## [{"tick": int, "t": float, "cmd": String, "args": Array[String]}], oldest first.
var commands: Array[Dictionary] = []
## Hash every Game.HASH_EVERY_TICKS ticks (10 s of sim time).
var hashes: Array[String] = []
var end_tick: int = -1
var end_hash: String = ""
## Next command index during playback.
var cursor: int = 0


func add(tick: int, clock: float, cmd: String, args: Array) -> void:
	var enc: Array[String] = []
	for a: Variant in args:
		enc.append(var_to_str(a))
	commands.append({"tick": tick, "t": clock, "cmd": cmd, "args": enc})


static func decode_args(c: Dictionary) -> Array:
	var out: Array = []
	for s: Variant in (c.get("args", []) as Array):
		out.append(str_to_var(String(s)))
	return out


func to_dict() -> Dictionary:
	return {"format": FORMAT, "seed": seed_value, "difficulty": difficulty, "ai_count": ai_count,
		"map_style": map_style, "map_size": map_size, "mission_id": mission_id, "skip_story": skip_story,
		"flags": flags, "commands": commands, "hashes": hashes, "end_tick": end_tick, "end_hash": end_hash}


static func from_dict(d: Dictionary) -> Replay:
	var r := Replay.new()
	r.seed_value = int(d.get("seed", 0))
	r.difficulty = String(d.get("difficulty", "normal"))
	r.ai_count = int(d.get("ai_count", 3))
	r.map_style = String(d.get("map_style", "classic"))
	r.map_size = String(d.get("map_size", "normal"))
	r.mission_id = String(d.get("mission_id", ""))
	r.skip_story = bool(d.get("skip_story", false))
	r.flags = d.get("flags", {})
	for c: Variant in (d.get("commands", []) as Array):
		var cd: Dictionary = c
		var args: Array[String] = []
		for s: Variant in (cd.get("args", []) as Array):
			args.append(String(s))
		r.commands.append({"tick": int(cd.get("tick", 0)), "t": float(cd.get("t", 0.0)),
			"cmd": String(cd.get("cmd", "")), "args": args})
	for h: Variant in (d.get("hashes", []) as Array):
		r.hashes.append(String(h))
	r.end_tick = int(d.get("end_tick", -1))
	r.end_hash = String(d.get("end_hash", ""))
	return r


static func path_for(p_seed: int) -> String:
	return "%s/%d.json" % [DIR, p_seed]


func save() -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path: String = path_for(seed_value)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	return path


static func load_file(path: String) -> Replay:
	if not FileAccess.file_exists(path):
		return null
	var txt: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return null
	return Replay.from_dict(parsed)


static func exists(p_seed: int) -> bool:
	return FileAccess.file_exists(path_for(p_seed))

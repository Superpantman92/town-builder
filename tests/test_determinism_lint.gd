extends GutTest
## Issue #217: greps the simulation and AI scripts for calls that break
## determinism. Everything random goes through Game.rng or a named, seeded
## sub-RNG (RandomNumberGenerator owned by a sim object), never the global
## generator; nothing reads wall-clock or frame time. docs/DETERMINISM.md.

const DIRS: Array[String] = ["res://scripts/sim", "res://scripts/ai"]

## Regex -> why it is banned. Matches skip comments.
const BANNED: Dictionary = {
	"(?<![\\w.])randf\\(": "global randf(): use Game.rng or a seeded sub-RNG",
	"(?<![\\w.])randi\\(": "global randi(): use Game.rng or a seeded sub-RNG",
	"(?<![\\w.])randf_range\\(": "global randf_range(): use a seeded RNG",
	"(?<![\\w.])randi_range\\(": "global randi_range(): use a seeded RNG",
	"(?<![\\w.])randfn\\(": "global randfn(): use a seeded RNG",
	"(?<![\\w.])randomize\\(": "global randomize(): reseeds from the clock",
	"(?<![\\w.])seed\\(": "global seed(): use a sub-RNG",
	"\\.shuffle\\(": "Array.shuffle() uses the global RNG",
	"\\.pick_random\\(": "Array.pick_random() uses the global RNG",
	"Time\\.get_ticks": "frame / wall time must not drive the sim",
	"Time\\.get_unix_time": "wall time must not drive the sim",
	"OS\\.get_ticks": "frame / wall time must not drive the sim",
	"get_process_delta_time|get_physics_process_delta_time": "frame time must not drive the sim",
	"Engine\\.get_frames": "frame counts must not drive the sim",
	"get_instance_id\\(": "instance ids differ between runs",
}

## path:line-substring pairs that are allowed (not sim state).
const ALLOW: Array[String] = [
	# The save header's "saved at" stamp is metadata, not match state.
	"save_game.gd:\"saved_unix\"",
	# New Game without a seed picks one; after that everything is seeded.
	"game_state.gd:rng.randomize()",
]


func _files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append("%s/%s" % [dir, f])
	return out


func _allowed(path: String, line: String) -> bool:
	for a: String in ALLOW:
		var parts: PackedStringArray = a.split(":", true, 1)
		if path.ends_with(parts[0]) and line.contains(parts[1]):
			return true
	return false


func test_no_banned_calls_in_sim_and_ai() -> void:
	var hits: PackedStringArray = []
	var checked: int = 0
	for dir: String in DIRS:
		for path: String in _files(dir):
			checked += 1
			var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
			for i: int in lines.size():
				var code: String = lines[i]
				var hash_at: int = code.find("#")
				if hash_at >= 0:
					code = code.substr(0, hash_at)
				for pattern: String in BANNED:
					var re := RegEx.create_from_string(pattern)
					if re.search(code) != null and not _allowed(path, code):
						hits.append("%s:%d %s (%s)" % [path, i + 1, code.strip_edges(), BANNED[pattern]])
	assert_gt(checked, 20, "scanned the sim and AI scripts")
	assert_eq(hits, PackedStringArray(), "nondeterministic calls:\n" + "\n".join(hits))


func test_every_rng_in_sim_state_is_seeded() -> void:
	# A RandomNumberGenerator.new() in the sim must have a matching `.seed =`
	# in the same file (reset / constructor) so it never starts from a random seed.
	var missing: PackedStringArray = []
	for dir: String in DIRS:
		for path: String in _files(dir):
			var src: String = FileAccess.get_file_as_string(path)
			if src.contains("RandomNumberGenerator.new()") and not src.contains(".seed =") \
					and not path.ends_with("save_game.gd"):
				missing.append(path)
	assert_eq(missing, PackedStringArray(), "unseeded RNGs")


func test_sim_does_not_step_on_frame_delta() -> void:
	# Game._process must feed fixed ticks, not step(delta).
	var src: String = FileAccess.get_file_as_string("res://scripts/sim/game_state.gd")
	assert_false(src.contains("step(delta"), "Game steps in fixed ticks")
	assert_true(src.contains("advance_tick()"))

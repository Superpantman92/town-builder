extends RefCounted
## Issue #221: save/load fuzzing. Runs a headless match straight through and
## again with saves to a real slot file at random ticks (each followed by a
## load into a different match and a continue), and compares the 10 s state
## hash streams. On a divergence it diffs the canonical state trees so the
## first differing variable path is reported.
##
## Used by tools/save_fuzz.gd (CLI) and tests/test_save_fuzz.gd (GUT). Game /
## Defs are reached through the scene tree so the file also compiles in
## --script mode.

const SLOT := "fuzz"

## "player" seat: "ai" adds an AiController for the player like the harness.
var player_mode: String = "ai"
var verbose: bool = false


func _g() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node("Game")


## Starts a match. `spec` keys: seed, style, difficulty, mission ("" = skirmish).
func _start(spec: Dictionary) -> void:
	var g: Node = _g()
	g.stop_replay()
	var mission: String = String(spec.get("mission", ""))
	if mission != "":
		g.start_campaign(mission, true)
	else:
		g.arc_enabled = true
		g.new_game(int(spec["seed"]), String(spec["difficulty"]), 3, String(spec["style"]))
	g.paused = true
	g.ai_enabled = true
	g.arc_enabled = true
	if mission == "" and player_mode == "ai" and not g.ai.has("player"):
		g.ai["player"] = AiController.new("player", "player")


## Runs `ticks` ticks (stops early at match end). Returns the new hashes.
func _run(ticks: int) -> Array[String]:
	var g: Node = _g()
	var from: int = g.hash_trace.size()
	for i: int in ticks:
		if g.match_over:
			break
		g.advance_tick()
	var out: Array[String] = []
	for i: int in range(from, g.hash_trace.size()):
		out.append(g.hash_trace[i])
	return out


## Uninterrupted reference run: hash stream + canonical trees at each check tick.
func _reference(spec: Dictionary, total: int, keep_at: Array) -> Dictionary:
	_start(spec)
	var hashes: Array[String] = []
	var trees: Dictionary = {}
	var done: int = 0
	for t: int in keep_at:
		hashes.append_array(_run(t - done))
		done = t
		trees[t] = _tree()
	hashes.append_array(_run(total - done))
	return {"hashes": hashes, "trees": trees, "end_tick": int(_g().tick_count), "end_hash": String(_g().state_hash())}


func _tree() -> Array:
	return StateHash.new()._canon_root(_g())


## One fuzz case: `saves` sorted save ticks inside `total` ticks. Returns
## {ok, cases, diverged_at, diff} (diff = first differing paths).
func fuzz(spec: Dictionary, total: int, save_ticks: Array) -> Dictionary:
	var g: Node = _g()
	var ref: Dictionary = _reference(spec, total, save_ticks)
	_start(spec)
	var hashes: Array[String] = []
	var done: int = 0
	var diff: Array[String] = []
	var load_errors: Array[String] = []
	for t: int in save_ticks:
		hashes.append_array(_run(t - done))
		done = t
		if g.match_over:
			break
		var before: String = g.state_hash()
		var err: String = SaveGame.save_to(g, SLOT)
		if err != "":
			load_errors.append("save: " + err)
			break
		# Load into a different match so nothing of the original lingers.
		g.new_game(int(spec.get("seed", 1)) + 7, "easy", 1, MapGen.CLASSIC)
		err = SaveGame.load_from(g, SLOT)
		if err != "":
			load_errors.append("load: " + err)
			break
		g.paused = true
		var after: String = g.state_hash()
		if after != before and diff.is_empty():
			diff = diff_trees(ref["trees"][t], _tree(), 12)
			diff.push_front("hash changed by save -> load at tick %d" % t)
		elif diff.is_empty() and ref["trees"].has(t):
			var d: Array[String] = diff_trees(ref["trees"][t], _tree(), 12)
			if not d.is_empty():
				diff = d
				diff.push_front("state at tick %d differs from the straight run (before this save)" % t)
	hashes.append_array(_run(total - done))
	SaveGame.delete_slot(SLOT)
	var ref_hashes: Array[String] = ref["hashes"]
	var at: int = -1
	for i: int in mini(hashes.size(), ref_hashes.size()):
		if hashes[i] != ref_hashes[i]:
			at = i
			break
	if at < 0 and hashes.size() != ref_hashes.size():
		at = mini(hashes.size(), ref_hashes.size())
	var end_same: bool = String(g.state_hash()) == String(ref["end_hash"])
	return {
		"ok": at < 0 and end_same and load_errors.is_empty(),
		"diverged_at_s": at * 10 if at >= 0 else -1,
		"end_same": end_same,
		"hashes": hashes.size(),
		"errors": load_errors,
		"diff": diff,
	}


## Paths where two canonical trees differ (at most `limit`).
static func diff_trees(a: Variant, b: Variant, limit: int = 10, path: String = "") -> Array[String]:
	var out: Array[String] = []
	_diff(a, b, path, out, limit)
	return out


static func _diff(a: Variant, b: Variant, path: String, out: Array[String], limit: int) -> void:
	if out.size() >= limit:
		return
	if typeof(a) != typeof(b):
		out.append("%s: type %s vs %s (%s vs %s)" % [path, type_string(typeof(a)), type_string(typeof(b)), _short(a), _short(b)])
		return
	if typeof(a) == TYPE_ARRAY:
		var x: Array = a
		var y: Array = b
		var named: bool = not x.is_empty() and typeof(x[0]) == TYPE_STRING and String(x[0]).begins_with("\u0001")
		var start: int = 0
		if named:
			if x[0] != y[0] if not y.is_empty() else true:
				out.append("%s: %s vs %s" % [path, _short(a), _short(b)])
				return
			start = 2 if String(x[0]) == "\u0001obj" else 1
		elif path == "":
			start = 0
		if x.size() != y.size() and not named:
			out.append("%s: size %d vs %d" % [path, x.size(), y.size()])
		if named or path == "":
			# [tag, (class,) name, value, name, value ...]
			var names_a: Dictionary = {}
			var i: int = start
			while i + 1 < x.size():
				names_a[x[i]] = x[i + 1]
				i += 2
			var names_b: Dictionary = {}
			i = start
			while i + 1 < y.size():
				names_b[y[i]] = y[i + 1]
				i += 2
			for k: Variant in names_a:
				if not names_b.has(k):
					out.append("%s.%s: missing after" % [path, str(k)])
				elif var_to_bytes(names_a[k]) != var_to_bytes(names_b[k]):
					_diff(names_a[k], names_b[k], "%s.%s" % [path, str(k)], out, limit)
			for k: Variant in names_b:
				if not names_a.has(k):
					out.append("%s.%s: only after" % [path, str(k)])
			return
		for i: int in mini(x.size(), y.size()):
			if var_to_bytes(x[i]) != var_to_bytes(y[i]):
				_diff(x[i], y[i], "%s[%d]" % [path, i], out, limit)
		return
	if var_to_bytes(a) != var_to_bytes(b):
		out.append("%s: %s vs %s" % [path, var_to_str(a).left(120), var_to_str(b).left(120)])


static func _short(v: Variant) -> String:
	var s: String = str(v)
	return s if s.length() < 120 else s.substr(0, 117) + "..."

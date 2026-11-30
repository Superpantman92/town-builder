extends SceneTree
## Issue #221 CLI: save/load fuzz over every map style x difficulty and
## campaign mission 1.
##
##   godot --headless --script res://tools/save_fuzz.gd -- --minutes 10 --saves 3 --seed 1
##
## Exits 1 when any case diverges.

var _pending: bool = true


func _process(_delta: float) -> bool:
	if not _pending:
		return false
	_pending = false
	var minutes: float = 10.0
	var saves: int = 3
	var seed_value: int = 1
	var only: String = ""
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i: int in args.size():
		if i + 1 >= args.size():
			break
		match args[i]:
			"--minutes": minutes = float(args[i + 1])
			"--saves": saves = int(args[i + 1])
			"--seed": seed_value = int(args[i + 1])
			"--only": only = args[i + 1]
	var runner: RefCounted = load("res://tools/save_fuzz_runner.gd").new()
	var styles: Array = ["classic", "riverlands", "highlands", "crossroads"]
	var specs: Array[Dictionary] = []
	for style: String in styles:
		for diff: String in ["easy", "normal", "hard"]:
			specs.append({"style": style, "difficulty": diff, "seed": seed_value})
	specs.append({"mission": "ashford_rises", "seed": seed_value})
	var pick := RandomNumberGenerator.new()
	pick.seed = seed_value * 977 + 13
	var total: int = int(minutes * 600.0)
	var failed: int = 0
	for spec: Dictionary in specs:
		var label: String = String(spec.get("mission", "")) if spec.has("mission") else "%s/%s" % [spec["style"], spec["difficulty"]]
		if only != "" and not label.contains(only):
			continue
		var ticks: Array = []
		for i: int in saves:
			ticks.append(pick.randi_range(1, total - 1))
		ticks.sort()
		var started: int = Time.get_ticks_msec()
		var r: Dictionary = runner.fuzz(spec, total, ticks)
		print("%-22s saves %s -> %s (%d hashes, %.1fs)" % [label, str(ticks), "OK" if r["ok"] else "DIVERGED at %ds" % r["diverged_at_s"],
			r["hashes"], float(Time.get_ticks_msec() - started) / 1000.0])
		if not r["ok"]:
			failed += 1
			for line: String in r["errors"]:
				print("    error: " + line)
			for line: String in r["diff"]:
				print("    " + line)
	print("save fuzz: %d failing case(s)" % failed)
	quit(1 if failed > 0 else 0)
	return false

extends SceneTree
## CLI for the headless AI-vs-AI playtest harness.
##
##   godot --headless --script res://tools/playtest.gd -- --seeds 6 --minutes 30
##   ./tools/playtest.sh --seeds 6 --minutes 30
##
## Writes user://playtest/playtest_<time>.json (and latest.json) and prints a
## markdown table. The simulation logic lives in tools/playtest_runner.gd.


var _pending: bool = true
var _seeds: int = 6
var _minutes: float = 30.0
var _seed_base: int = 1000
var _map_style: String = "classic"
var _player_ai: bool = true
## Issue #164: match arc on by default; --time-limit <min> (0 = none), --no-arc.
var _arc: bool = true
var _time_limit: int = 45
var _difficulty: String = "normal"
## Issue #182: --player ai | idle | human_like.
var _player_mode: String = "ai"
## Issue #217: --hash-trace prints the state hash every 10 s of sim time.
var _hash_trace: bool = false
## Challenge 1: --planner legacy|utility and --ai-trace.
var _planner_mode: String = ""
var _ai_trace: bool = false


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = 0
	while i < args.size():
		var arg: String = args[i]
		var value: String = ""
		if arg.contains("="):
			value = arg.substr(arg.find("=") + 1)
			arg = arg.substr(0, arg.find("="))
		if arg in ["--seeds", "-s"]:
			if value == "" and i + 1 < args.size():
				i += 1
				value = args[i]
			_seeds = maxi(1, int(value))
		elif arg in ["--minutes", "-m"]:
			if value == "" and i + 1 < args.size():
				i += 1
				value = args[i]
			_minutes = maxf(1.0, float(value))
		elif arg in ["--seed-base", "--seed"]:
			if value == "" and i + 1 < args.size():
				i += 1
				value = args[i]
			_seed_base = int(value)
		elif arg == "--map":
			if value == "" and i + 1 < args.size():
				i += 1
				value = args[i]
			_map_style = value.to_lower()
		elif arg == "--player-idle":
			_player_ai = false
		elif arg == "--player":
			if value == "" and i + 1 < args.size():
				i += 1
				value = args[i]
			_player_mode = value.replace("-", "_")
			_player_ai = _player_mode != "idle"
		elif arg == "--hash-trace":
			_hash_trace = true
		elif arg == "--ai-trace":
			_ai_trace = true
		elif arg == "--planner":
			if value == "" and i + 1 < args.size():
				i += 1
				value = args[i]
			_planner_mode = value.to_lower()
		elif arg == "--no-arc":
			_arc = false
		elif arg == "--time-limit":
			if value == "" and i + 1 < args.size():
				i += 1
				value = args[i]
			_time_limit = maxi(0, int(value))
		elif arg == "--difficulty":
			if value == "" and i + 1 < args.size():
				i += 1
				value = args[i]
			_difficulty = value
		i += 1


func _process(_delta: float) -> bool:
	if not _pending:
		return false
	_pending = false
	_run()
	return false


func _run() -> void:
	var seeds: int = _seeds
	var minutes: float = _minutes
	var seed_base: int = _seed_base
	var player_ai: bool = _player_ai
	var difficulty: String = _difficulty
	# Load at run time: dependencies compiled before the autoloads are
	# registered in --script mode cannot resolve the Game / Defs names.
	var runner_script: GDScript = load("res://tools/playtest_runner.gd")
	if not runner_script.valid_map_style(_map_style):
		printerr("Unknown map style '%s'. Use Classic, Riverlands, Highlands or Crossroads." % _map_style)
		quit(2)
		return
	var runner: RefCounted = runner_script.new()
	runner.map_style = _map_style
	runner.seed_base = seed_base
	runner.player_ai = player_ai
	runner.player_mode = _player_mode
	runner.difficulty = difficulty
	runner.match_arc = _arc
	runner.time_limit_min = _time_limit
	runner.hash_trace = _hash_trace
	runner.planner_mode = _planner_mode
	runner.ai_trace = _ai_trace
	print("Playtest: %d seed(s) x %.0f min, map: %s, player: %s, difficulty: %s, planner: %s" % [
		seeds, minutes, _map_style.capitalize(), _player_mode if player_ai else "idle", difficulty,
		_planner_mode if _planner_mode != "" else "config"])
	var started: int = Time.get_ticks_msec()
	var report: Dictionary = runner.run(seeds, minutes)
	runner.shutdown()
	var elapsed: float = float(Time.get_ticks_msec() - started) / 1000.0

	var dir_path: String = "user://playtest"
	DirAccess.make_dir_recursive_absolute(dir_path)
	var stamp: String = "%s_%d" % [Time.get_datetime_string_from_system().replace(":", "-"), OS.get_process_id()]
	var path: String = "%s/playtest_%s.json" % [dir_path, stamp]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write %s (error %d)" % [path, FileAccess.get_open_error()])
	else:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
		var latest: FileAccess = FileAccess.open("%s/latest.json" % dir_path, FileAccess.WRITE)
		if latest != null:
			latest.store_string(JSON.stringify(report, "\t"))
			latest.close()

	print("")
	print(runner_script.markdown(report))
	print("")
	print("JSON: %s" % ProjectSettings.globalize_path(path))
	print("Wall time: %.1fs" % elapsed)
	quit(0)

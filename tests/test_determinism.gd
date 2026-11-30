extends GutTest
## Issue #217: the simulation is a pure function of (seed, settings, player
## commands on their ticks). Same seed twice, save -> load -> continue, and a
## recorded replay all give identical state-hash streams (one hash per 10 s).

const MINUTES := 15.0


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	Game.paused = true


func after_each() -> void:
	MapGen.set_forts_enabled(false)
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.stop_replay()
	Game.paused = false


func _live(seed_value: int, style: String) -> void:
	Game.new_game(seed_value, "normal", 3, style)
	Game.ai_enabled = true
	Game.arc_enabled = true
	Game.paused = true


func _ticks(seconds: float) -> int:
	return int(round(seconds / Game.TICK))


## Runs `seconds` of fixed ticks; returns the new hashes.
func _stream(seconds: float) -> Array[String]:
	var from: int = Game.hash_trace.size()
	Game.advance_ticks(_ticks(seconds))
	var out: Array[String] = []
	for i: int in range(from, Game.hash_trace.size()):
		out.append(Game.hash_trace[i])
	return out


func _same_seed_twice(style: String, seed_value: int) -> void:
	_live(seed_value, style)
	var a: Array[String] = _stream(MINUTES * 60.0)
	_live(seed_value, style)
	var b: Array[String] = _stream(MINUTES * 60.0)
	assert_eq(a.size(), int(MINUTES * 6.0), "%s: a hash every 10 s" % style)
	assert_eq(a, b, "%s seed %d: identical hash streams" % [style, seed_value])


func _save_load_continue(style: String, seed_value: int) -> void:
	_live(seed_value, style)
	var straight: Array[String] = _stream(MINUTES * 60.0)
	_live(seed_value, style)
	var split: Array[String] = _stream(MINUTES * 20.0)
	var snap: Dictionary = SaveGame.snapshot(Game)
	# Load into a different match so nothing of the original lingers.
	Game.new_game(seed_value + 1, "easy", 1)
	assert_eq(SaveGame.restore(Game, snap), "", "%s: restore ok" % style)
	Game.paused = true
	split.append_array(_stream(MINUTES * 40.0))
	assert_eq(split, straight, "%s seed %d: save -> load -> continue matches straight through" % [style, seed_value])


func test_same_seed_twice_classic() -> void:
	_same_seed_twice(MapGen.CLASSIC, 4242)


func test_same_seed_twice_riverlands() -> void:
	_same_seed_twice(MapGen.RIVERLANDS, 4243)


func test_save_load_continue_classic() -> void:
	_save_load_continue(MapGen.CLASSIC, 5151)


func test_save_load_continue_riverlands() -> void:
	_save_load_continue(MapGen.RIVERLANDS, 5152)


func test_hash_ignores_dictionary_insertion_order() -> void:
	_live(11, MapGen.CLASSIC)
	var h: String = Game.state_hash()
	var t: Town = Game.player_town()
	var flipped: Dictionary = {}
	var keys: Array = t.stock.keys()
	keys.reverse()
	for k: Variant in keys:
		flipped[k] = t.stock[k]
	t.stock = flipped
	assert_eq(Game.state_hash(), h, "same content, other key order -> same hash")
	t.stock[keys[0]] = float(t.stock[keys[0]]) + 1.0
	assert_ne(Game.state_hash(), h, "a changed value changes the hash")


func test_hash_ignores_camera_and_speed() -> void:
	_live(12, MapGen.CLASSIC)
	var h: String = Game.state_hash()
	Game.speed = 4.0
	Game.view_point = Vector3(100, 0, 100)
	Game.has_view = true
	assert_eq(Game.state_hash(), h)
	Game.has_view = false
	Game.speed = 1.0


func test_live_frames_step_in_fixed_ticks() -> void:
	_live(13, MapGen.CLASSIC)
	Game.paused = false
	# Uneven frame times add up to 1 s of sim time = 10 whole ticks.
	for d: float in [0.016, 0.034, 0.25, 0.2, 0.1, 0.4]:
		Game._process(d)
	Game.paused = true
	assert_eq(Game.tick_count, 10)
	assert_almost_eq(Game.clock, 1.0, 0.0001)


func _scripted_player() -> void:
	# A few player commands on different ticks (build, train, march).
	Game.advance_ticks(_ticks(20.0))
	Game.request_upgrade(Game.PLAYER_TOWN, "town_hall")
	Game.advance_ticks(_ticks(30.0))
	var armies: Array = Game.armies_of(Game.PLAYER_TOWN)
	if not armies.is_empty():
		var a: Army = armies[0]
		Game.set_army_stance(a.id, "aggressive")
		Game.issue_order(a.id, Army.Order.ATTACK, Game.forts.keys()[0])
	Game.advance_ticks(_ticks(90.0))
	Game.request_research(Game.PLAYER_TOWN, "smithing")
	Game.advance_ticks(_ticks(60.0))


func test_replay_reproduces_the_end_state() -> void:
	_live(777, MapGen.CLASSIC)
	_scripted_player()
	assert_gt(Game.recorder.commands.size(), 0, "player commands were recorded")
	var path: String = Game.save_replay()
	assert_eq(path, Replay.path_for(777))
	var recorded_end: String = Game.recorder.end_hash
	var recorded_hashes: Array[String] = Game.recorder.hashes.duplicate()
	var r: Replay = Replay.load_file(path)
	assert_not_null(r, "replay file loads")
	assert_eq(r.commands.size(), Game.recorder.commands.size())
	var matched: Array = []
	Game.replay_finished.connect(func(ok: bool) -> void: matched.append(ok), CONNECT_ONE_SHOT)
	var end_hash: String = Game.run_replay(r)
	assert_eq(end_hash, recorded_end, "replay reproduces the end-state hash")
	assert_eq(Game.hash_trace, recorded_hashes, "replay reproduces every 10 s hash")
	assert_eq(matched, [true], "replay_finished reports a match")
	assert_true(Game.is_spectating())


func test_commands_inside_the_sim_step_are_not_recorded() -> void:
	_live(31, MapGen.CLASSIC)
	Game.advance_ticks(_ticks(120.0))
	assert_true(Game.armies.size() > 0 or Game.clock > 0.0)
	assert_eq(Game.recorder.commands.size(), 0, "AI orders inside the step are not player commands")


func test_nested_api_calls_record_once() -> void:
	_live(32, MapGen.CLASSIC)
	Town.add_units(Game.player_town().units, {"footman": 8})
	var a: Army = Game.create_army(Game.PLAYER_TOWN, {"footman": 8})
	assert_not_null(a)
	var before: int = Game.recorder.commands.size()
	Game.split_half(a.id)
	assert_eq(Game.recorder.commands.size(), before + 1, "split_half is one command")
	assert_eq(String(Game.recorder.commands.back()["cmd"]), "split_half")
	assert_eq(Game._cmd_depth, 0, "guards released")

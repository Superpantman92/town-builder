extends GutTest
## Issue #221: save/load fuzz. For every map style x difficulty and campaign
## mission 1, save to a real slot file at random ticks, load into a different
## match, continue, and compare the 10 s state hashes with a straight run.

const MINUTES := 4.0
const SAVES := 2

var _runner: RefCounted


func before_all() -> void:
	_runner = load("res://tools/save_fuzz_runner.gd").new()


func after_each() -> void:
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.stop_replay()
	Game.ai.erase("player")
	Game.paused = false


func _case(spec: Dictionary, salt: int) -> void:
	var pick := RandomNumberGenerator.new()
	pick.seed = 9100 + salt
	var total: int = int(MINUTES * 600.0)
	var ticks: Array = []
	for i: int in SAVES:
		ticks.append(pick.randi_range(1, total - 1))
	ticks.sort()
	var r: Dictionary = _runner.fuzz(spec, total, ticks)
	assert_true(r["ok"], "%s saves at %s: diverged at %ds %s %s" % [str(spec), str(ticks), r["diverged_at_s"],
		str(r["errors"]), "\n".join(r["diff"])])


func test_fuzz_every_style_and_difficulty() -> void:
	var salt: int = 0
	for style: String in MapGen.STYLES:
		for diff: String in ["easy", "normal", "hard"]:
			salt += 1
			_case({"style": style, "difficulty": diff, "seed": 300 + salt}, salt)


func test_fuzz_campaign_mission_one() -> void:
	var first: String = String((Campaign.missions()[0] as Dictionary)["id"])
	_case({"mission": first, "seed": 1}, 99)


## A new match must not inherit anything from the previous one (stale
## variables made a second run of the same seed differ from the first).
func test_new_game_resets_everything() -> void:
	for style: String in MapGen.STYLES:
		_runner._start({"style": style, "difficulty": "normal", "seed": 77})
		var fresh: Array = _runner._tree()
		_runner._run(int(4.0 * 600.0))
		_runner._start({"style": style, "difficulty": "normal", "seed": 77})
		var again: Array = _runner._tree()
		var diff: Array[String] = _runner.diff_trees(fresh, again, 20)
		assert_eq(diff, [] as Array[String], "%s: new_game after a match == new_game in a fresh session:\n%s" % [style, "\n".join(diff)])

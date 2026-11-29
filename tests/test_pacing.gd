extends GutTest
## docs/REDESIGN_ECONOMY_SLOTS.md section 9: the first five minutes at 1x
## (Normal) play out with the E1 numbers in data/economy.json.

var town: Town
var rng := RandomNumberGenerator.new()
var clock: float = 0.0


func before_each() -> void:
	town = Town.create_start("p", "Ashford", "player", Color.BLUE)
	rng.seed = 1
	clock = 0.0


func _run_to(t: float) -> void:
	while clock < t - 0.0001:
		var dt: float = minf(0.5, t - clock)
		Economy.tick(town, dt, rng)
		town.advance_queue(dt)
		clock += dt


func _build(building: String) -> int:
	var p: int = town.free_plot(false)
	assert_eq(town.build_block_reason(p, building), "", "%s at %s" % [building, Game.format_clock(clock)])
	assert_true(town.start_build(p, building))
	return p


func test_first_five_minutes() -> void:
	# 0:00: 50 of each, 20 gold, 4 footmen, TH1 with 0/5 plots.
	assert_eq(town.plots_used(), 0)
	assert_eq(town.plot_cap(), 5)
	assert_eq(town.units, {"footman": 4})
	assert_eq(float(town.stock["gold"]), 20.0)
	_build("woodcutter")
	_build("quarry")
	assert_eq(float(town.stock["wood"]), 15.0, "leaves 15 wood")
	assert_eq(float(town.stock["stone"]), 35.0, "leaves 35 stone")
	# 0:20: wood and stone flow at 7.5 per minute each (outside +25%).
	_run_to(20.0)
	var p: Dictionary = Economy.production(town)
	assert_almost_eq(float(p["wood"]), 7.5, 0.001)
	assert_almost_eq(float(p["stone"]), 7.5, 0.001)
	assert_eq(float(p["grain"]), 0.0)
	assert_eq(float(Economy.net_rates(town)["gold"]), 0.0, "no taxes at TH1")
	# ~1:30: Farm.
	_run_to(90.0)
	_build("farm")
	_run_to(110.0)
	assert_gt(float(Economy.production(town)["grain"]), 0.0, "grain flows")
	# ~3:00: Iron Mine -> all four resources flow.
	_run_to(180.0)
	_build("iron_mine")
	_run_to(200.0)
	for r: String in Economy.PRODUCED:
		assert_gt(float(Economy.production(town)[r]), 0.0, r)
	# ~4:30: Barracks. Plots are now 5/5.
	_run_to(270.0)
	_build("barracks")
	assert_eq(town.plots_used(), 5)
	assert_eq(town.build_block_reason(town.free_plot(), "storehouse"), "Plots 5/5", "the next choice needs TH2 or a demolish")
	# By 5:00: the Barracks stands and the first cheap units can train.
	_run_to(300.0)
	assert_eq(town.level("barracks"), 1)
	assert_eq(Military.requirement_reason(town, "footman"), "")
	assert_true(Military.queue_training(town, "footman", 1))
	assert_eq(town.units.get("footman", 0), 4, "nobody deserted: grain stayed positive")

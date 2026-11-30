extends GutTest
## docs/REDESIGN_ECONOMY_SLOTS.md section 9: the first five minutes at 1x
## (Normal), then a sensible build order to Town Hall 2 and Town Hall 3 with
## the E2 unit costs now in silver (10 silver = 1 gold).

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
		Military.advance_training(town, dt)
		clock += dt


func _build(building: String) -> int:
	# Raw production goes outside; everything else inside (section 12 H).
	var p: int = town.free_plot(not Town.is_raw_production(building))
	assert_eq(town.build_block_reason(p, building), "", "%s at %s" % [building, Game.format_clock(clock)])
	assert_true(town.start_build(p, building))
	return p


func _finish_queue() -> void:
	while not town.queue.is_empty():
		_run_to(clock + float(town.queue[0]["time_left"]) + 0.01)


func _build_when_ready(building: String) -> int:
	var inside: bool = not Town.is_raw_production(building)
	var plot: int = town.free_plot(inside)
	while clock < 60.0 * 60.0 and not town.can_build(plot, building):
		_run_to(clock + 0.5)
		plot = town.free_plot(inside)
	return _build(building)


func _upgrade_when_ready(target: String) -> void:
	while clock < 60.0 * 60.0 and not town.can_upgrade(target):
		_run_to(clock + 0.5)
	assert_true(town.start_upgrade(target), "upgrade %s at %s" % [target, Game.format_clock(clock)])


func _wait_affordable(building: String) -> float:
	var started: float = clock
	while clock < 60.0 * 60.0 and not town.can_upgrade(building):
		_run_to(clock + 0.5)
		if clock == started:
			break
	return clock


func test_first_five_minutes() -> void:
	# 0:00: 50 of each, 300 silver (30g), 4 footmen, TH1 with 0/5 plots.
	assert_eq(town.plots_used(), 0)
	assert_eq(town.plot_cap(), 7)
	assert_eq(town.units, {"footman": 4})
	assert_eq(Treasury.total_silver(town), 300)
	assert_eq(town.gold(), 20)
	assert_eq(town.silver(), 100)
	_build("woodcutter")
	_build("quarry")
	assert_eq(float(town.stock["wood"]), 15.0, "leaves 15 wood")
	assert_eq(float(town.stock["stone"]), 35.0, "leaves 35 stone")
	# 0:20: wood and stone flow at 12.5 per minute each (outside +25%).
	_run_to(20.0)
	var p: Dictionary = Economy.production(town)
	assert_almost_eq(float(p["wood"]), 12.5, 0.001)
	assert_almost_eq(float(p["stone"]), 12.5, 0.001)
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
	# ~4:30: Barracks. Plots are 5/7, so there is room for one more building.
	_run_to(270.0)
	_build("barracks")
	assert_eq(town.plots_used(), 5)
	assert_eq(town.plot_cap(), 7)
	assert_true(town.plots_used() < town.plot_cap(), "TH1 now leaves two plots free")
	assert_eq(town.plot_cap(), 7)
	# By 5:00: the Barracks stands and 3-4 cheap units are affordable.
	_run_to(300.0)
	assert_eq(town.level("barracks"), 1)
	assert_eq(Military.requirement_reason(town, "footman"), "")
	assert_eq(Military.train_block_reason(town, "footman", 4), "", "four 70s (7g) footmen cost 280s and fit the opening")
	assert_true(Military.queue_training(town, "footman", 4))
	# Four 4 s Footmen train in parallel, so they are all in by ~5:05.
	_run_to(305.0)
	assert_eq(town.units.get("footman", 0), 8, "all four trained together")
	_run_to(332.0)
	assert_eq(town.units.get("footman", 0), 8, "nobody deserted: grain stayed positive")


## A sensible order: finish the opening, buy four cheap units, add a second
## Woodcutter, upgrade TH2, fill the 11 plots with L1 producers and a Sawmill,
## then save for TH3. Checks section 9's windows.
func test_town_hall_2_and_3_windows() -> void:
	_build("woodcutter")
	_build("quarry")
	_run_to(90.0)
	_build("farm")
	_run_to(180.0)
	_build("iron_mine")
	_run_to(270.0)
	_build("barracks")
	_run_to(300.0)
	assert_true(Military.queue_training(town, "footman", 4))
	# One more L1 Woodcutter around 11:00 uses the extra TH1 plot and pulls
	# TH2 into the 15-19 minute window.
	_run_to(660.0)
	_build("woodcutter")
	_finish_queue()

	var th2_start: float = _wait_affordable("town_hall")
	assert_true(town.start_upgrade("town_hall"))
	_run_to(clock + 180.0)
	assert_eq(town.level("town_hall"), 2, "TH2 finished")
	var th2_done: float = clock
	gut.p("TH2 start %.2f min, done %.2f min" % [th2_start / 60.0, th2_done / 60.0])
	assert_between(th2_start, 15.0 * 60.0, 19.0 * 60.0, "TH2 starts inside the 15-19 minute window")
	assert_between(th2_done, 15.0 * 60.0, 19.0 * 60.0, "TH2 lands inside the 15-19 minute window")

	# Five new plots: two Woodcutters, two Quarries and a Sawmill. Wood and
	# stone stay balanced and the Sawmill adds the first sustained silver.
	for i: int in 2:
		_build_when_ready("woodcutter")
		_finish_queue()
	for i: int in 2:
		_build_when_ready("quarry")
		_finish_queue()
	_build_when_ready("sawmill")
	_finish_queue()
	assert_eq(town.plots_used(), 11, "the TH2 build order fills all 11 plots")
	assert_gt(float(Economy.production(town)["gold"]), 0.0, "the Sawmill brings gold income")

	# The L1 producers pay back much faster than a L2 upgrade under the new
	# multipliers, so save straight for TH3 instead of upgrading first.
	var th3_start: float = _wait_affordable("town_hall")
	assert_true(town.start_upgrade("town_hall"))
	_run_to(clock + 360.0)
	var th3_done: float = clock
	gut.p("TH3 start %.2f min, done %.2f min" % [th3_start / 60.0, th3_done / 60.0])
	assert_between(th3_done, 33.0 * 60.0, 40.0 * 60.0, "TH3 lands inside the 33-40 minute window")
	assert_eq(town.plot_cap(), 15)

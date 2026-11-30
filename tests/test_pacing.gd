extends GutTest
## docs/REDESIGN_ECONOMY_SLOTS.md section 9: the first five minutes at 1x
## (Normal), then a sensible build order to Town Hall 2 and Town Hall 3 with
## the gold-only balance pass 2 costs.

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


## Runs while selling surplus grain to the Bank, then starts `target` as soon
## as it is affordable. Used to fund gold-cost upgrades without idling.
func _upgrade_with_grain_sales(target: String) -> void:
	while clock < 60.0 * 60.0 and not town.can_upgrade(target):
		_run_to(clock + 0.5)
		if float(town.stock["grain"]) > 120.0 and town.exchange_volume_left(clock) >= 40.0:
			Bank.sell(town, "grain", 40.0, clock)
	assert_true(town.start_upgrade(target), "upgrade %s at %s" % [target, Game.format_clock(clock)])
	_finish_queue()


func test_first_five_minutes() -> void:
	# 0:00: 50 of each, 30 whole gold, 4 footmen, TH1 with 0/7 plots.
	assert_eq(town.plots_used(), 0)
	assert_eq(town.plot_cap(), 7)
	assert_eq(town.units, {"footman": 4})
	assert_eq(Treasury.gold(town), 30)
	assert_eq(town.gold(), 30)
	assert_false(town.stock.has("silver"))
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
	assert_eq(Military.train_block_reason(town, "footman", 4), "", "four 7g footmen cost 28g and fit the opening")
	assert_true(Military.queue_training(town, "footman", 4))
	# Four 4 s Footmen train in parallel, so they are all in by ~5:05.
	_run_to(305.0)
	assert_eq(town.units.get("footman", 0), 8, "all four trained together")
	_run_to(332.0)
	assert_eq(town.units.get("footman", 0), 8, "nobody deserted: grain stayed positive")


## A production-heavy order: TH1 fills seven plots with 3 Woodcutters, 2
## Quarries, a Farm and an Iron Mine (no Market yet). TH2 adds the Market,
## 1 Woodcutter and 2 Quarries; the Iron Mine goes L2 and grain sales fund TH3.
func test_town_hall_2_and_3_windows() -> void:
	_build("woodcutter")
	_build("quarry")
	_run_to(90.0)
	_build("farm")
	_build_when_ready("woodcutter")
	_build_when_ready("quarry")
	_finish_queue()
	_build_when_ready("woodcutter")
	_finish_queue()
	_build_when_ready("iron_mine")
	_finish_queue()
	assert_eq(town.plots_used(), 7, "TH1's seven production plots are full")
	assert_eq(town.count_of("market"), 0, "the Market is the first TH2 building")
	var th2_start: float = _wait_affordable("town_hall")
	assert_true(town.start_upgrade("town_hall"))
	_run_to(clock + 180.0)
	assert_eq(town.level("town_hall"), 2, "TH2 finished")
	var th2_done: float = clock
	gut.p("TH2 start %.2f min, done %.2f min" % [th2_start / 60.0, th2_done / 60.0])
	assert_between(th2_start, 13.0 * 60.0, 18.0 * 60.0, "TH2 starts in the 13-18 minute window")
	assert_between(th2_done, 16.0 * 60.0, 22.0 * 60.0, "TH2 lands in the 16-22 minute window")

	# TH2's four new plots: the Market (for the Bank) and 1 Woodcutter + 2 Quarries.
	_build_when_ready("market")
	_finish_queue()
	_build_when_ready("woodcutter")
	_finish_queue()
	for i: int in 2:
		_build_when_ready("quarry")
		_finish_queue()
	assert_eq(town.plots_used(), 11, "the TH2 build order fills all 11 plots")
	_upgrade_with_grain_sales(Town.plot_target(town.plots_of("iron_mine")[0]))
	assert_eq(town.level("iron_mine"), 2, "the Iron Mine is upgraded to feed TH3")

	# TH3 needs 1024W 832S 288I + 80g. Bank sales of surplus grain at the poor
	# 45% rate fund the gold without eating the TH3 resource stock.
	while clock < 60.0 * 60.0 and not town.can_upgrade("town_hall"):
		_run_to(clock + 0.5)
		# A gold surplus above TH3's 80g buys the last few wood/stone units
		# from the Bank, shaving the final resource wait.
		if Treasury.gold(town) >= 130 and float(town.stock["wood"]) < 1024.0:
			var need: float = minf(40.0, 1024.0 - float(town.stock["wood"]))
			if need >= 1.0 and town.exchange_volume_left(clock) >= need:
				Bank.buy(town, "wood", need, clock)
		elif Treasury.gold(town) >= 130 and float(town.stock["stone"]) < 832.0:
			var need_stone: float = minf(40.0, 832.0 - float(town.stock["stone"]))
			if need_stone >= 1.0 and town.exchange_volume_left(clock) >= need_stone:
				Bank.buy(town, "stone", need_stone, clock)
		if Treasury.gold(town) >= 80:
			continue
		if float(town.stock["grain"]) > 40.0 and town.exchange_volume_left(clock) >= 40.0:
			Bank.sell(town, "grain", 40.0, clock)
		elif float(town.stock["wood"]) > 1024.0 and town.exchange_volume_left(clock) >= 40.0:
			Bank.sell(town, "wood", 40.0, clock)
		elif float(town.stock["stone"]) > 832.0 and town.exchange_volume_left(clock) >= 40.0:
			Bank.sell(town, "stone", 40.0, clock)
	var th3_start: float = _wait_affordable("town_hall")
	assert_true(town.start_upgrade("town_hall"))
	_run_to(clock + 360.0)
	var th3_done: float = clock
	gut.p("TH3 start %.2f min, done %.2f min" % [th3_start / 60.0, th3_done / 60.0])
	assert_between(th3_done, 38.0 * 60.0, 46.0 * 60.0, "TH3 lands inside the 38-46 minute window")
	assert_eq(town.plot_cap(), 15)

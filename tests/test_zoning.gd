extends GutTest
## Data-driven zoning (docs/REDESIGN_ECONOMY_SLOTS.md section 12 H): only the
## four raw producers may go on an outside plot, everything else must be
## inside. The player, Town helpers and the AI all read the "zone" field.

const OUTSIDE: Array[String] = ["woodcutter", "quarry", "iron_mine", "farm"]


func before_each() -> void:
	Game.new_game(515)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.ai_enabled = false
	Game.paused = false
	Game.match_over = false


func _rich_cleared() -> Town:
	var t: Town = Game.player_town()
	t.set_level("town_hall", 3)
	for i: int in t.plots.size():
		t.clear_plot(i)
	for r: String in ["wood", "stone", "iron", "grain"]:
		t.stock[r] = 5000.0
	t.stock["gold"] = 500
	t.stock["silver"] = 0
	t.queue.clear()
	return t


func _non_production() -> Array[String]:
	var out: Array[String] = []
	for b: String in Defs.plot_building_ids():
		if not OUTSIDE.has(b):
			out.append(b)
	return out


func test_every_building_declares_a_zone() -> void:
	for b: String in Defs.building_order:
		var zone: String = String(Defs.building(b).get("zone", ""))
		assert_true(zone == "inside" or zone == "outside", "%s has a data zone" % b)
		assert_eq(zone == "outside", OUTSIDE.has(b), "%s zone matches section 12 H" % b)
	for b: String in OUTSIDE:
		assert_eq(Town.zone_of(b), "outside", b)
		assert_true(Town.is_raw_production(b))
	for b: String in _non_production():
		assert_eq(Town.zone_of(b), "inside", b)
		assert_false(Town.is_raw_production(b))


func test_player_cannot_place_any_non_production_building_outside() -> void:
	var t: Town = _rich_cleared()
	for i: int in t.outside_plots():
		for b: String in _non_production():
			assert_false(t.can_place(b, i), "%s outside plot %d" % [b, i])
			assert_false(t.plot_allows_building(i, b), "%s outside plot %d" % [b, i])
			assert_ne(t.build_block_reason(i, b), "", "%s outside plot %d has a reason" % [b, i])
			assert_false(Game.request_build("player", i, b), "%s outside plot %d is rejected" % [b, i])
			assert_eq(String(t.plots[i]["building"]), "", "the plot stayed empty")
			assert_true(t.queue.is_empty(), "nothing was queued")


func test_player_cannot_place_raw_production_inside() -> void:
	var t: Town = _rich_cleared()
	for i: int in range(t.plots.size()):
		if not bool(t.plots[i]["inside"]):
			continue
		for b: String in OUTSIDE:
			assert_false(t.can_place(b, i), "%s inside plot %d" % [b, i])
			assert_eq(t.build_block_reason(i, b), "Production goes outside the walls")
			assert_false(Game.request_build("player", i, b))
			assert_eq(String(t.plots[i]["building"]), "")


func test_allowed_buildings_for_plot_comes_from_the_zone_field() -> void:
	var t: Town = _rich_cleared()
	var inside_list: Array[String] = []
	for b: String in t.allowed_buildings_for_plot(0):
		inside_list.append(b)
	assert_eq(inside_list, _non_production(), "inside plots list every non-production building")
	var outside_list: Array[String] = []
	for b: String in t.allowed_buildings_for_plot(t.outside_plots()[0]):
		outside_list.append(b)
	assert_eq(outside_list, OUTSIDE, "outside plots list only raw production")


func test_ai_planner_uses_the_zone_field() -> void:
	var t: Town = _rich_cleared()
	for b: String in _non_production():
		var target: String = AiController.build_target(t, b)
		assert_true(target.begins_with("new:"), "%s gets a free plot" % b)
		var plot: int = int(target.substr(4))
		assert_true(bool(t.plots[plot]["inside"]), "the AI plans %s inside" % b)
	for b: String in OUTSIDE:
		var target: String = AiController.build_target(t, b)
		assert_true(target.begins_with("new:"), "%s gets a free plot" % b)
		var plot: int = int(target.substr(4))
		assert_false(bool(t.plots[plot]["inside"]), "the AI plans %s outside" % b)


func test_set_level_never_places_a_building_in_the_wrong_zone() -> void:
	for b: String in _non_production():
		var t: Town = Town.create_start("x", "X", "baron", Color.RED)
		t.set_level("town_hall", 3)
		t.set_level(b, 1)
		var at: Array[int] = t.plots_of(b)
		assert_eq(at.size(), 1, b)
		assert_true(bool(t.plots[at[0]]["inside"]), "%s is placed inside" % b)
	for b: String in OUTSIDE:
		var t: Town = Town.create_start("x", "X", "baron", Color.RED)
		t.set_level("town_hall", 3)
		t.set_level(b, 1)
		var at: Array[int] = t.plots_of(b)
		assert_eq(at.size(), 1, b)
		assert_false(bool(t.plots[at[0]]["inside"]), "%s is placed outside" % b)


func test_long_ai_vs_ai_sim_never_places_a_building_in_the_wrong_zone() -> void:
	Game.new_game(516)
	Game.paused = true
	Game.ai_enabled = true
	# Keep the player strong so the match runs long enough for many AI builds.
	var p: Town = Game.player_town()
	p.set_level("town_hall", 3)
	p.set_level("wall", 3)
	p.set_level("farm", 3)
	p.units = {"footman": 120, "bowman": 60}
	for r: String in ["wood", "stone", "iron", "grain"]:
		p.stock[r] = 800.0
	var built: int = 0
	for i: int in 900:
		Game.step(1.0)
		if i % 30 != 0 and i != 899:
			continue
		for id: String in Game.town_order:
			var t: Town = Game.towns[id]
			for plot: Dictionary in t.plots:
				var b: String = String(plot["building"])
				if b == "":
					continue
				built += 1
				var inside: bool = bool(plot["inside"])
				assert_eq(Town.zone_of(b) == "inside", inside,
					"%s in %s at plot %s" % [b, t.id, plot])
	Game.ai_enabled = false
	assert_gt(built, 20, "the sim actually built buildings")

extends GutTest
## Balance pass (docs/REDESIGN_ECONOMY_SLOTS.md section 14): meaningful army
## grain upkeep, dearer upgrades, 20 plots, the Slinger, the new unit cost
## table, the income nerf and the Town-Hall-derived raid downtime.

const TownVisual := preload("res://scripts/world/town_visual.gd")

var town: Town
var rng := RandomNumberGenerator.new()


func before_each() -> void:
	town = Town.create_start("t", "Test", "player", Color.BLUE)
	rng.seed = 42
	for r: String in Defs.RESOURCE_IDS:
		town.stock[r] = 10000.0
	town.stock["gold"] = 1000


func after_each() -> void:
	Game.ai_enabled = false
	Game.paused = false
	Game.match_over = false
	Game.armies.clear()
	Game.trade_offers.clear()


func _put(building: String, lv: int, inside: bool) -> int:
	for i: int in town.plots.size():
		if town.plots[i]["building"] == "" and bool(town.plots[i]["inside"]) == inside:
			town.plots[i]["building"] = building
			town.plots[i]["level"] = lv
			return i
	return -1


# --- 1) Slinger ------------------------------------------------------------

func test_slinger_cost_train_time_and_combat_stats() -> void:
	var d: Dictionary = Defs.unit("slinger")
	assert_false(d.is_empty(), "slinger is in data/units.json")
	assert_eq(Treasury.cost_gold(d["cost"]), 3, "3g")
	assert_eq(int(d["cost"]["stone"]), 3, "3 stone")
	assert_eq(float(d["train_time"]), 4.0, "4 s")
	assert_almost_eq(float(d["upkeep"]), 0.6, 0.001, "0.6 grain/min")
	assert_eq(int(d["requires"]["barracks"]), 1, "Barracks L1")
	assert_eq(String(d["class"]), "ranged", "an archer type")
	assert_eq(String(Military.training_building("slinger")), "barracks")
	var b: Dictionary = Defs.unit("bowman")
	assert_eq(int(d["hp"]), int(b["hp"]) - 10, "10 HP lighter than the Bowman")
	var d_avg: float = (float(d["damage_min"]) + float(d["damage_max"])) / 2.0
	var b_avg: float = (float(b["damage_min"]) + float(b["damage_max"])) / 2.0
	assert_almost_eq(d_avg, b_avg * 0.6, 0.5, "about 60% of the Bowman's attack")
	assert_almost_eq(float(d["range"]), float(b["range"]) * 0.8, 0.01, "80% of its range")
	assert_eq(Defs.unit_order.size(), 11)
	assert_has(Defs.unit_order, "slinger")
	assert_has(Military.units_for("barracks"), "slinger")
	assert_ne(ModelLibrary.path_for("unit_slinger"), "", "the model id is mapped")


func test_slinger_counts_for_wall_and_outskirts_archer_fire() -> void:
	town.units = {"slinger": 10}
	var dps: float = Outskirts.wall_archer_dps(town, "footman")
	assert_gt(dps, 0.0, "Slingers shoot raiders in the outskirts")
	assert_eq(String(Military.combatant_stats("slinger", town)["class"]), "ranged")
	# A pure melee garrison has no ranged dps; adding only Slingers creates it.
	town.units = {"footman": 10}
	assert_almost_eq(Outskirts.wall_archer_dps(town, "footman"), 0.0, 0.001)
	town.units = {"slinger": 1}
	assert_gt(Outskirts.wall_archer_dps(town, "footman"), 0.0)


# --- 2) Army grain upkeep --------------------------------------------------

func test_grain_upkeep_charges_the_garrison_and_field_armies() -> void:
	town.units = {"footman": 10}
	town.stock["grain"] = 100.0
	assert_almost_eq(Economy.upkeep(town), 6.0, 0.001, "10 x 0.6 in the garrison")
	Economy.tick(town, 60.0, rng)
	assert_almost_eq(float(town.stock["grain"]), 94.0, 0.001, "one minute of garrison upkeep")
	town.units = {}
	town.away = {"footman": 10}
	assert_almost_eq(Economy.upkeep(town), 6.0, 0.001, "away units still eat from home")
	Economy.tick(town, 60.0, rng)
	assert_almost_eq(float(town.stock["grain"]), 88.0, 0.001, "one minute of field-army upkeep")


func test_a_formed_army_away_eats_its_home_towns_grain() -> void:
	Game.new_game(991)
	Game.paused = true
	Game.ai_enabled = false
	var t: Town = Game.player_town()
	t.units = {"footman": 20}
	t.away.clear()
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = 100.0
	t.stock["gold"] = 0
	var a: Army = Game.create_army("player", {"footman": 10})
	assert_not_null(a)
	assert_eq(int(t.away.get("footman", 0)), 10, "the field army is on the home town's away books")
	assert_eq(int(t.units.get("footman", 0)), 10)
	assert_almost_eq(Economy.upkeep(t), 12.0, 0.001, "20 units total at 0.6 each")
	var before: float = float(t.stock["grain"])
	Game.step(60.0)
	assert_almost_eq(before - float(t.stock["grain"]), 12.0, 0.1, "the home town paid for the whole army")


func test_twenty_unit_army_eats_at_least_twelve_grain_per_minute() -> void:
	town.units = {"footman": 20}
	assert_gte(Economy.upkeep(town), 12.0, "20 cheap units = 12 grain/min")
	town.units = {}
	town.away = {"bowman": 20}
	assert_gte(Economy.upkeep(town), 12.0, "20 archers away = 12 grain/min")
	town.away = {"trained_footman": 20}
	assert_gte(Economy.upkeep(town), 24.0, "20 trained units = 24 grain/min")
	town.away = {"catapult": 20}
	assert_gte(Economy.upkeep(town), 40.0, "20 catapults = 40 grain/min")


# --- 3) Upgrades -----------------------------------------------------------

func test_town_hall_2_and_3_costs_and_times() -> void:
	assert_eq(Town.level_cost("town_hall", 2), {"wood": 384.0, "stone": 288.0, "iron": 128.0, "gold": 30.0})
	assert_eq(Town.level_time("town_hall", 2), 180.0)
	assert_eq(Town.level_cost("town_hall", 3), {"wood": 1024.0, "stone": 832.0, "iron": 288.0, "gold": 80.0})
	assert_eq(Town.level_time("town_hall", 3), 360.0)


func test_l2_and_l3_costs_and_times_follow_the_multipliers() -> void:
	var expected_l2: Dictionary = {
		"wall": [{"stone": 200.0, "gold": 10.0}, 60.0],
		"woodcutter": [{"wood": 135.0, "stone": 90.0, "iron": 23.0, "gold": 5.0}, 67.5],
		"quarry": [{"wood": 135.0, "stone": 90.0, "iron": 23.0, "gold": 5.0}, 67.5],
		"iron_mine": [{"wood": 135.0, "stone": 90.0, "iron": 23.0, "gold": 5.0}, 67.5],
		"farm": [{"wood": 135.0, "stone": 90.0, "iron": 23.0, "gold": 5.0}, 67.5],
		"sawmill": [{"wood": 180.0, "stone": 135.0, "iron": 45.0, "gold": 5.0}, 90.0],
		"stonemason": [{"wood": 180.0, "stone": 135.0, "iron": 45.0, "gold": 5.0}, 90.0],
		"foundry": [{"wood": 180.0, "stone": 135.0, "iron": 45.0, "gold": 5.0}, 90.0],
		"mill": [{"wood": 180.0, "stone": 135.0, "iron": 45.0, "gold": 5.0}, 90.0],
		"barracks": [{"wood": 180.0, "stone": 180.0, "iron": 45.0, "gold": 5.0}, 90.0],
		"archery_range": [{"wood": 203.0, "stone": 135.0, "iron": 57.0, "gold": 5.0}, 90.0],
		"siege_workshop": [{"wood": 563.0, "stone": 450.0, "iron": 225.0, "gold": 5.0}, 90.0],
		"blacksmith": [{"wood": 225.0, "stone": 225.0, "iron": 90.0, "gold": 5.0}, 90.0],
		"market": [{"wood": 180.0, "stone": 113.0, "iron": 23.0, "gold": 5.0}, 67.5],
		"embassy": [{"wood": 360.0, "stone": 360.0, "iron": 90.0, "gold": 5.0}, 90.0],
		"watchtower": [{"wood": 270.0, "stone": 360.0, "iron": 135.0, "gold": 5.0}, 90.0],
		"storehouse": [{"wood": 158.0, "stone": 113.0, "iron": 23.0, "gold": 5.0}, 90.0],
	}
	for b: String in expected_l2:
		assert_eq(Town.level_cost(b, 2), expected_l2[b][0], b + " L2 cost")
		assert_almost_eq(Town.level_time(b, 2), float(expected_l2[b][1]), 0.001, b + " L2 time")
	var expected_l3: Dictionary = {
		"wall": [{"stone": 500.0, "gold": 25.0}, 120.0],
		"woodcutter": [{"wood": 384.0, "stone": 307.0, "iron": 128.0, "gold": 15.0}, 153.0],
		"quarry": [{"wood": 384.0, "stone": 307.0, "iron": 128.0, "gold": 15.0}, 153.0],
		"iron_mine": [{"wood": 384.0, "stone": 307.0, "iron": 128.0, "gold": 15.0}, 153.0],
		"farm": [{"wood": 384.0, "stone": 307.0, "iron": 128.0, "gold": 15.0}, 153.0],
		"sawmill": [{"wood": 461.0, "stone": 384.0, "iron": 154.0, "gold": 15.0}, 204.0],
		"stonemason": [{"wood": 461.0, "stone": 384.0, "iron": 154.0, "gold": 15.0}, 204.0],
		"foundry": [{"wood": 461.0, "stone": 384.0, "iron": 154.0, "gold": 15.0}, 204.0],
		"mill": [{"wood": 461.0, "stone": 384.0, "iron": 154.0, "gold": 15.0}, 204.0],
		"barracks": [{"wood": 512.0, "stone": 512.0, "iron": 205.0, "gold": 15.0}, 204.0],
		"archery_range": [{"wood": 512.0, "stone": 384.0, "iron": 205.0, "gold": 15.0}, 204.0],
		"blacksmith": [{"wood": 563.0, "stone": 563.0, "iron": 307.0, "gold": 15.0}, 204.0],
		"market": [{"wood": 410.0, "stone": 307.0, "iron": 38.0, "gold": 15.0}, 153.0],
		"watchtower": [{"wood": 640.0, "stone": 768.0, "iron": 358.0, "gold": 15.0}, 204.0],
		"storehouse": [{"wood": 384.0, "stone": 307.0, "iron": 102.0, "gold": 15.0}, 204.0],
	}
	for b: String in expected_l3:
		assert_eq(Town.level_cost(b, 3), expected_l3[b][0], b + " L3 cost")
		assert_almost_eq(Town.level_time(b, 3), float(expected_l3[b][1]), 0.001, b + " L3 time")
	# L1 stays playable and unchanged.
	assert_eq(Town.level_cost("woodcutter", 1), {"wood": 15.0, "stone": 10.0})
	assert_eq(Town.level_time("woodcutter", 1), 20.0)
	assert_eq(Town.level_cost("barracks", 1), {"wood": 10.0, "stone": 30.0})
	assert_eq(Town.level_time("barracks", 1), 30.0)


func test_raid_downtime_still_follows_the_town_hall_build_time() -> void:
	for case: Array in [[1, 180.0], [2, 360.0], [3, 360.0]]:
		town.set_level("town_hall", int(case[0]))
		var total: float = float(case[1])
		assert_almost_eq(Economy.raid_downtime_s(town), total, 0.001, "TH%d" % int(case[0]))
		assert_almost_eq(Economy.raid_smoulder_s(town), total * 0.6, 0.001)
		assert_almost_eq(Economy.raid_repair_s(town), total * 0.4, 0.001)
	assert_eq(String((Defs.econ("raid_downtime") as Dictionary)["match"]), "town_hall_next_level")


# --- 4) Plots --------------------------------------------------------------

func test_twenty_plots_and_the_new_caps() -> void:
	assert_eq(town.plots.size(), 20)
	assert_eq(town.inside_plots().size(), 8)
	assert_eq(town.outside_plots().size(), 12)
	for pair: Array in [[1, 7], [2, 11], [3, 15]]:
		town.set_level("town_hall", int(pair[0]))
		assert_eq(town.plot_cap(), int(pair[1]), "TH%d" % int(pair[0]))


func test_the_extra_plots_exist_and_are_zoned() -> void:
	# Inside 6 and 7 are new; outside 16-19 are new. Every plot accepts only
	# its own zone.
	for i: int in town.inside_plots():
		assert_false(town.plot_allows_building(i, "woodcutter"), "inside %d is not a field" % i)
		assert_true(town.plot_allows_building(i, "barracks"), "inside %d takes a building" % i)
	for i: int in town.outside_plots():
		assert_false(town.plot_allows_building(i, "barracks"), "outside %d is not a building plot" % i)
		assert_true(town.plot_allows_building(i, "farm"), "outside %d takes a field" % i)
	for i: int in [6, 7]:
		assert_true(bool(town.plots[i]["inside"]), "extra plot %d is inside" % i)
	for i: int in [16, 17, 18, 19]:
		assert_false(bool(town.plots[i]["inside"]), "extra plot %d is outside" % i)


func test_town_layout_places_all_twenty_plots_on_their_rings() -> void:
	var seen: Dictionary = {}
	for i: int in town.plots.size():
		var pos: Vector3 = TownVisual.plot_pos(town, i)
		var key: String = "%.2f,%.2f" % [pos.x, pos.z]
		assert_false(seen.has(key), "plot %d has its own position" % i)
		seen[key] = true
		if bool(town.plots[i]["inside"]):
			assert_almost_eq(pos.length(), 13.5, 0.01, "inside plot %d on the building ring" % i)
			assert_lt(pos.length(), 19.0, "inside plot %d stays inside the wall" % i)
		else:
			assert_almost_eq(pos.length(), 30.0, 0.01, "outside plot %d on the field ring" % i)
	var field_seen: Dictionary = {}
	for i: int in town.outside_plots():
		var fp: Vector3 = Outskirts.field_position(Vector3.ZERO, town, i)
		var fkey: String = "%.2f,%.2f" % [fp.x, fp.z]
		assert_false(field_seen.has(fkey), "outside plot %d has its own field spot" % i)
		field_seen[fkey] = true


# --- 5) Unit costs and income ---------------------------------------------

func test_cheap_unit_cost_table() -> void:
	var expected: Dictionary = {
		"footman": [7, {"stone": 0.0, "iron": 3.0, "wood": 0.0}],
		"spearman": [7, {"stone": 0.0, "iron": 2.0, "wood": 2.0}],
		"bowman": [5, {"stone": 0.0, "iron": 0.0, "wood": 3.0}],
		"slinger": [3, {"stone": 3.0, "iron": 0.0, "wood": 0.0}],
	}
	for u: String in expected:
		var d: Dictionary = Defs.unit(u)
		assert_eq(Treasury.cost_gold(d["cost"]), int(expected[u][0]), u + " gold")
		for r: String in (expected[u][1] as Dictionary):
			assert_eq(float(d["cost"][r]), float(expected[u][1][r]), "%s %s" % [u, r])


func test_trained_skilled_and_siege_costs_are_125_percent_in_gold() -> void:
	var expected_gold: Dictionary = {
		"trained_footman": 25, "trained_spearman": 25, "crossbowman": 30,
		"skilled_bowman": 28, "skilled_arbalest": 56, "catapult": 63, "siege_engine": 125,
	}
	for u: String in expected_gold:
		var d: Dictionary = Defs.unit(u)
		assert_true((d["cost"] as Dictionary).has("gold"), u + " is priced in gold")
		assert_eq(int(d["cost"]["gold"]), int(expected_gold[u]), u)
		assert_false((d["cost"] as Dictionary).has("silver"), u + " has no leftover silver price")
	# Resource add-ons are unchanged from the old table.
	assert_eq(float(Defs.unit("trained_footman")["cost"]["wood"]), 2.0)
	assert_eq(float(Defs.unit("trained_footman")["cost"]["iron"]), 8.0)
	assert_eq(float(Defs.unit("catapult")["cost"]["stone"]), 15.0)
	assert_eq(float(Defs.unit("siege_engine")["cost"]["iron"]), 30.0)


func test_income_values_are_back_to_10_20_40_and_10_20() -> void:
	for b: String in ["sawmill", "stonemason", "foundry", "mill"]:
		assert_eq(float(Economy.base_output(b, 1)["gold"]), 1.0, b + " L1")
		assert_eq(float(Economy.base_output(b, 2)["gold"]), 2.0, b + " L2")
		assert_eq(float(Economy.base_output(b, 3)["gold"]), 4.0, b + " L3")
	for pair: Array in [[1, 0.0], [2, 1.0], [3, 2.0]]:
		town.set_level("town_hall", int(pair[0]))
		assert_almost_eq(Economy.taxes(town), float(pair[1]), 0.001, "TH%d" % int(pair[0]))
	var market: Dictionary = Defs.econ("market")
	assert_eq(int((market["bank"] as Dictionary)["fallback_buy_ratio"]), 8, "Bank buys 1g per 8 units")
	assert_almost_eq(float((market["bank"] as Dictionary)["fallback_sell_gold_per_unit"]), 1.5, 0.001)
	assert_eq((market["trade_rewards"] as Dictionary)["cap_gold_by_level"], [4.0, 8.0, 15.0] as Array)
	assert_eq((market["trade_rewards"] as Dictionary)["seller_bonus_by_level"], [0.1, 0.12, 0.15] as Array)
	assert_eq((market["trade_rewards"] as Dictionary)["taker_bonus_by_level"], [0.05, 0.06, 0.08] as Array)
	var payout: Dictionary = Defs.econ("raid_tile_payout")
	assert_eq(float(payout["base_gold"]), 4.0, "raid tile base 4g")
	assert_almost_eq(float(payout["defender_share"]), 0.08, 0.001, "8% of the treasury")


# --- 6) AI grain ------------------------------------------------------------

func test_ai_grain_rich_town_posts_a_resource_offer_and_keeps_a_reserve() -> void:
	Game.new_game(881)
	Game.paused = true
	Game.ai_enabled = false
	var t: Town = Game.town("merchant")
	t.set_level("market", 1)
	t.units = {}
	t.stock = {"wood": 100.0, "stone": 100.0, "iron": 0.0, "grain": 600.0, "gold": 200}
	var offer: Dictionary = Game.ai_post_trade("merchant", true)
	assert_false(offer.is_empty(), "a grain-rich town posts for its iron deficit")
	assert_eq(String(offer["give"]), "grain")
	assert_ne(String(offer["want"]), "gold", "resource-for-resource only")
	# A big army raises the reserve; the same town must not offer its feed.
	Game.trade_offers.clear()
	t.units = {"footman": 100}
	t.stock = {"wood": 100.0, "stone": 100.0, "iron": 0.0, "grain": 15.0, "gold": 200}
	var guarded: Dictionary = Game.ai_post_trade("merchant", true)
	if not guarded.is_empty():
		assert_ne(String(guarded["give"]), "grain", "never offer below 2 minutes of upkeep")

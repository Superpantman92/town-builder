extends GutTest
## Issue #202 living trade roads: caravans, routing, escorts, ambushes,
## embargoes, trade pacts, save / load and the UI hooks.

func before_each() -> void:
	Game.new_game(2020)
	Game.paused = true
	Game.ai_enabled = false
	Game.allow_loose_units = true
	for id: String in Game.town_order:
		var t: Town = Game.town(id)
		for r: String in OrderBook.RESOURCES:
			t.stock[r] = 0.0
	# No random land ambushes unless a test asks for them.
	Game.trade_roads.rng.seed = 1


func after_each() -> void:
	Game.paused = false
	Game.match_over = false
	Game.allow_loose_units = false


func _sell(seller: String, resource: String, units: float, ratio: int = 5) -> void:
	Game.town(seller).stock[resource] = units
	Game.set_ask(seller, resource, ratio)


func _run(seconds: float, dt: float = 0.5) -> void:
	var t: float = 0.0
	while t < seconds:
		Game.trade_roads.step(dt)
		Game.clock += dt
		t += dt


func test_fill_ships_a_caravan_and_delivers_on_arrival() -> void:
	_sell("merchant", "wood", 300.0)
	var player: Town = Game.town("player")
	player.stock["gold"] = 100
	Game.trade_roads.ambush_off_for_tests = true
	var result: Dictionary = Game.buy_resource("player", "wood", 50.0, 3)
	assert_eq(int(result["bought"]), 50)
	assert_eq(Treasury.gold(player), 90, "gold moves at once")
	assert_almost_eq(float(player.stock["wood"]), 0.0, 0.001, "goods are on the road")
	assert_almost_eq(float(Game.town("merchant").stock["wood"]), 250.0, 0.001, "the seller loaded the cargo")
	assert_eq(Game.trade_roads.caravans.size(), 2, "50 units need two caravans of up to 40")
	assert_eq(Game.trade_roads.incoming("player", "wood"), 50)
	var c: Dictionary = Game.trade_roads.caravans[0]
	assert_eq(String(c["owner"]), "player")
	assert_eq(String(c["path"][0]), "merchant")
	assert_eq(String(c["path"][(c["path"] as Array).size() - 1]), "player")
	assert_gt(Game.trade_roads.eta(c), 10.0, "a caravan takes time")
	var eta: float = Game.trade_roads.eta(c)
	assert_true(Game.toggle_edict("player", "open_roads"))
	assert_almost_eq(Game.trade_roads.eta(c), eta / 1.25, 0.001, "Open Roads speeds caravans already in transit")
	_run(Game.trade_roads.eta(c) + 10.0)
	assert_eq(Game.trade_roads.caravans.size(), 0)
	assert_almost_eq(float(player.stock["wood"]), 50.0, 0.001, "delivered on arrival")
	assert_eq(int(Game.trade_roads.stats["delivered"]), 2)


func test_bank_stays_instant() -> void:
	var player: Town = Game.town("player")
	player.stock["gold"] = 100
	var result: Dictionary = Game.buy_resource("player", "iron", 10.0, 0)
	assert_eq(int(result["bought"]), 10)
	assert_almost_eq(float(player.stock["iron"]), 10.0, 0.001, "the Bank's fallback is not shipped")
	assert_eq(Game.trade_roads.caravans.size(), 0)


func test_in_transit_goods_count_against_room() -> void:
	_sell("merchant", "wood", 900.0)
	var player: Town = Game.town("player")
	player.stock["gold"] = 500
	player.stock["wood"] = Economy.cap(player, "wood") - 30.0
	Game.buy_resource("player", "wood", 100.0, 1)
	assert_eq(Game.trade_roads.incoming("player", "wood"), 30)
	var again: Dictionary = Game.buy_resource("player", "wood", 100.0, 1)
	assert_eq(int(again["bought"]), 0, "the store is full once the caravan lands")


func test_fast_route_takes_tracks_and_safe_route_avoids_risk() -> void:
	Game.trade_roads.set_pref("player", TradeRoads.FAST)
	var fast: Array[String] = Game.trade_roads.route("merchant", "player", "player", "merchant")
	Game.trade_roads.set_pref("player", TradeRoads.SAFE)
	var safe: Array[String] = Game.trade_roads.route("merchant", "player", "player", "merchant")
	assert_false(fast.is_empty())
	assert_false(safe.is_empty())
	var fast_t: float = 0.0
	var safe_t: float = 0.0
	var safe_risk: float = 0.0
	var fast_risk: float = 0.0
	for i: int in range(1, fast.size()):
		fast_t += Game.trade_roads._edge_time(fast[i - 1], fast[i])
		fast_risk += float(Game.trade_roads.edge_risk("player", "merchant", fast[i - 1], fast[i])["p"])
	for i: int in range(1, safe.size()):
		safe_t += Game.trade_roads._edge_time(safe[i - 1], safe[i])
		safe_risk += float(Game.trade_roads.edge_risk("player", "merchant", safe[i - 1], safe[i])["p"])
	assert_true(fast_t <= safe_t + 0.001, "fast is never slower")
	assert_true(safe_risk <= fast_risk + 0.0001, "safe is never riskier")


func test_route_types_tune_speed_and_risk() -> void:
	assert_gt(float(TradeRoads.route_cfg("track")["speed"]), float(TradeRoads.route_cfg("road")["speed"]), "main roads are slower")
	assert_gt(float(TradeRoads.route_cfg("pass")["risk"]), float(TradeRoads.route_cfg("road")["risk"]), "passes are ambush-prone")
	assert_gt(float(TradeRoads.route_cfg("track")["risk"]), float(TradeRoads.route_cfg("road")["risk"]), "tracks are ambush-prone")


func test_land_ambush_sends_the_cargo_to_the_raider() -> void:
	var c: Dictionary = {"id": 99, "owner": "player", "buyer": "player", "seller": "merchant", "seller_owner": "merchant",
		"resource": "iron", "units": 20, "gold": 6, "path": ["merchant", "wp_s", "player"], "edge": 0, "into": 0.0,
		"escort": {}, "escort_town": "", "pref": "safe", "started": 0.0, "tolled": {}}
	Game.trade_roads.caravans.append(c)
	var warlord: Town = Game.town("warlord")
	warlord.stock["iron"] = 0.0
	watch_signals(Game)
	assert_true(Game.trade_roads._ambush(c, "warlord", 3.0, "land", null))
	assert_almost_eq(float(warlord.stock["iron"]), 20.0, 0.001, "loot goes to the raider")
	assert_eq(Game.trade_roads.caravans.size(), 0)
	assert_eq(int(Game.trade_roads.stats["ambushed"]), 1)
	assert_eq(int(Game.trade_roads.stats["gold_lost"]), 6)
	assert_signal_emitted(Game, "caravan_ambushed")
	assert_string_contains(str(Game.events), "Caravan ambushed")


func test_escort_rides_from_the_garrison_and_comes_home() -> void:
	var player: Town = Game.town("player")
	player.units = {"spearman": 5}
	player.stock["gold"] = 100
	Game.trade_roads.set_escort("player", 2)
	_sell("merchant", "grain", 200.0, 2)
	Game.buy_resource("player", "grain", 30.0, 1)
	var c: Dictionary = Game.trade_roads.caravans[0]
	assert_eq(int((c["escort"] as Dictionary).get("spearman", 0)), 2, "two spearmen ride along")
	assert_eq(int(player.units.get("spearman", 0)), 3)
	assert_eq(int(player.away.get("spearman", 0)), 2, "escorts still draw upkeep while away")
	assert_string_contains(Game.caravan_text(c), "Escort: 2")
	Game.trade_roads.deliver_all()
	assert_eq(int(player.units.get("spearman", 0)), 5, "the escort comes home")
	assert_eq(int(player.away.get("spearman", 0)), 0)


func test_escort_lowers_ambush_risk() -> void:
	Game.trade_roads.set_pref("player", TradeRoads.FAST)
	var bare: float = float(Game.trade_roads.edge_risk("player", "", "east_north", "red_pass", 0)["p"])
	var guarded: float = float(Game.trade_roads.edge_risk("player", "", "east_north", "red_pass", 4)["p"])
	assert_gt(bare, 0.0, "the Warlord watches his pass")
	assert_lt(guarded, bare)


func test_pact_partners_do_not_ambush() -> void:
	assert_gt(float(Game.trade_roads.edge_risk("player", "", "east_north", "red_pass")["p"]), 0.0)
	Game._begin_treaty("trade_pact", "player", "warlord", {})
	assert_true(TradeRoads.pact("player", "warlord"))
	assert_eq(String(Game.trade_roads.edge_risk("player", "", "east_north", "red_pass")["by"]) == "warlord", false,
		"safe passage through the Warlord's land")


func test_embargo_blocks_trade_and_routes() -> void:
	_sell("merchant", "wood", 300.0)
	var player: Town = Game.town("player")
	player.stock["gold"] = 100
	assert_true(Game.declare_embargo("merchant", "player"))
	assert_true(Game.trade_roads.embargoed("player", "merchant"))
	var r: Dictionary = Game.buy_resource("player", "wood", 20.0, 3)
	assert_eq(int(r["bought"]), 0, "no trade across an embargo")
	assert_ne(Game.treaty_block_reason("player", "merchant", "trade_pact"), "", "no pact under embargo")
	# Baron sells to the player: the route avoids the Merchant's land.
	var path: Array[String] = Game.trade_roads.route("baron", "player", "player", "baron")
	assert_false(path.is_empty())
	for n: String in path:
		assert_ne(Game.trade_roads.node_owner(n), "merchant", "no caravan through %s" % n)
	assert_true(Game.lift_embargo("merchant", "player"))
	assert_false(Game.trade_roads.embargoed("player", "merchant"))


func test_embargo_expires() -> void:
	Game.declare_embargo("warlord", "baron")
	Game.clock += TradeRoads.sub("embargo", "duration_s", 300.0) + 1.0
	Game.trade_roads.step(0.1)
	assert_false(Game.trade_roads.embargoed("warlord", "baron"))


func test_trade_pact_is_a_treaty_the_merchant_likes() -> void:
	assert_true(Treaties.KINDS.has("trade_pact"))
	var merchant: Dictionary = DiploJudge.evaluate("trade_pact", {}, {"personality": "merchant", "relation": 0})
	var warlord: Dictionary = DiploJudge.evaluate("trade_pact", {}, {"personality": "warlord", "relation": 0})
	assert_true(bool(merchant["accept"]), "the Merchant loves pacts")
	assert_false(bool(warlord["accept"]), "the Warlord would rather ambush")
	assert_string_contains(Treaties.describe("trade_pact", {}, "player", "merchant", Game._them_name), "trade pact")


func test_pact_toll_share_goes_to_the_land_holder() -> void:
	Game._begin_treaty("trade_pact", "player", "warlord", {})
	var player: Town = Game.town("player")
	var warlord: Town = Game.town("warlord")
	player.stock["gold"] = 50
	warlord.stock["gold"] = 0
	var c: Dictionary = {"id": 5, "owner": "player", "buyer": "player", "seller": "baron", "seller_owner": "baron",
		"resource": "iron", "units": 30, "gold": 40, "path": ["east_north", "red_pass"], "edge": 0, "into": 0.0,
		"escort": {}, "escort_town": "", "pref": "safe", "started": 0.0, "tolled": {}}
	Game.trade_roads._pay_tolls(c, "east_north", "red_pass")
	assert_eq(Treasury.gold(warlord), 2, "5% of 40 gold")
	assert_eq(Treasury.gold(player), 48)
	Game.trade_roads._pay_tolls(c, "east_north", "red_pass")
	assert_eq(Treasury.gold(warlord), 2, "one toll per lord per caravan")


func test_raiding_army_ambushes_a_caravan_it_meets() -> void:
	_sell("merchant", "stone", 300.0)
	Game.town("player").stock["gold"] = 100
	Game.buy_resource("player", "stone", 20.0, 3)
	var c: Dictionary = Game.trade_roads.caravans[0]
	var at: String = String(c["path"][1])
	var a := Army.create(900, "warlord", at, "player", Army.Mode.RAID, {"footman": 4}, Game.roads)
	a.station(at, Army.State.HALTED)
	Game.armies.append(a)
	c["edge"] = 1
	c["into"] = 0.0
	Game.town("warlord").stock["stone"] = 0.0
	Game.trade_roads._army_ambushes()
	Game.armies.erase(a)
	assert_eq(Game.trade_roads.caravans.size(), 0, "the raiders took it")
	assert_almost_eq(float(Game.town("warlord").stock["stone"]), 20.0, 0.001)
	assert_eq(int(Game.trade_roads.stats["army_ambushes"]), 1)


func test_ai_warlord_declares_embargo_on_its_enemy() -> void:
	Game.rivalry.hurt_by("warlord", "baron", 5.0)
	Game.clock = 1000.0
	TradeRoads.cfg()["embargo"]["personality_chance"]["warlord"] = 1.0
	Game.trade_roads.ai_step(Game.lords(), func(o: String) -> bool: return o != "player")
	TradeRoads._cfg = {}
	assert_false(Game.trade_roads.embargo("warlord", "baron").is_empty())
	assert_eq(int(Game.trade_roads.stats["embargoes"]), 1)


func test_save_round_trip_keeps_caravans_and_embargoes() -> void:
	_sell("merchant", "wood", 300.0)
	Game.town("player").stock["gold"] = 100
	Game.buy_resource("player", "wood", 30.0, 3)
	Game.declare_embargo("warlord", "baron")
	var snap: Dictionary = SaveGame.snapshot(Game)
	Game.new_game(5)
	assert_eq(SaveGame.restore(Game, snap), "")
	assert_eq(Game.trade_roads.caravans.size(), 1)
	assert_eq(Game.trade_roads.incoming("player", "wood"), 30)
	assert_true(Game.trade_roads.embargoed("warlord", "baron"))


func test_old_save_gets_fresh_trade_roads() -> void:
	var snap: Dictionary = SaveGame.snapshot(Game)
	(snap["root"] as Dictionary).erase("trade_roads")
	Game.declare_embargo("warlord", "baron")
	assert_eq(SaveGame.restore(Game, snap, 5), "")
	assert_false(Game.trade_roads.embargoed("warlord", "baron"), "a version 5 save has no embargoes")
	assert_eq(SaveGame.VERSION, 10)


func test_caravan_layer_and_minimap_show_caravans() -> void:
	_sell("merchant", "wood", 300.0)
	Game.town("player").stock["gold"] = 100
	Game.buy_resource("player", "wood", 30.0, 3)
	var layer := CaravanLayer.new()
	add_child_autofree(layer)
	layer.sync()
	assert_eq(layer.cart_count(), 1, "one cart for the player's caravan")
	CaravanLayer.show_routes = true
	layer.sync()
	CaravanLayer.show_routes = false
	var mm: Control = preload("res://scripts/ui/minimap.gd").new()
	mm.size = Vector2(200, 200)
	add_child_autofree(mm)
	var c: Dictionary = Game.trade_roads.caravans[0]
	var id: int = mm.call("caravan_at", mm.call("world_to_map", Game.trade_roads.position(c)))
	assert_eq(id, int(c["id"]))
	mm.call("set_trade_routes", true)
	assert_true(CaravanLayer.show_routes)
	mm.call("set_trade_routes", false)
	var tip: String = Game.caravan_text(c)
	for part: String in ["30 wood", "Goldhaven", "Ashford", "ETA", "Escort"]:
		assert_string_contains(tip, part)


func test_ambush_of_player_caravan_speaks_in_the_lord_feed() -> void:
	var c: Dictionary = {"id": 7, "owner": "player", "buyer": "player", "seller": "merchant", "seller_owner": "merchant",
		"resource": "grain", "units": 25, "gold": 8, "path": ["merchant", "wp_s", "player"], "edge": 0, "into": 0.0,
		"escort": {}, "escort_town": "", "pref": "safe", "started": 0.0, "tolled": {}}
	Game.trade_roads.caravans.append(c)
	watch_signals(Game)
	Game.trade_roads._ambush(c, "warlord", 3.0, "land", null)
	assert_signal_emitted(Game, "lord_message")
	assert_eq(String(Game.voice.feed.back()["owner"]), "warlord")


func test_ai_merchant_proposes_trade_pacts_on_its_own_cadence() -> void:
	Game.clock = 1000.0
	Game.diplomacy.change("merchant", "baron", 40)
	TradeRoads.cfg()["pact"]["personality_chance"]["merchant"] = 1.0
	Game.trade_roads.ai_step(Game.lords(), func(o: String) -> bool: return o != "player")
	TradeRoads._cfg = {}
	assert_true(TradeRoads.pact("merchant", "baron"), "the Baron accepts the Merchant's pact")
	assert_false(TradeRoads.pact("warlord", "baron"), "the Warlord never proposes one")
	assert_gt(float(Game.trade_roads.next_pact_check["merchant"]), Game.clock)

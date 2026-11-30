extends GutTest
## Balance pass 2 (docs/REDESIGN_ECONOMY_SLOTS.md sections 11, 13 and 15):
## gold is the only currency, everything instant is whole gold, prices and
## per-minute rates keep their purchasing power, and no silver key survives.

func before_each() -> void:
	Game.new_game(1501)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func test_no_silver_key_or_api_anywhere_in_a_new_game() -> void:
	for id: String in Game.town_order:
		assert_false((Game.towns[id] as Town).stock.has("silver"), id + " has no silver")
	for id: String in Game.forts:
		assert_false((Game.forts[id] as Town).stock.has("silver"), id + " has no silver")
	assert_false(Game.has_method("silver_of"), "Game.silver_of is deleted")
	assert_false(Town.new().has_method("silver"), "Town.silver is deleted")
	assert_false(Town.new().has_method("total_silver_value"), "Town.total_silver_value is deleted")
	assert_false(Treasury.new().has_method("migrate_stock"), "no silver migration remains")
	assert_false(Defs.economy.get("start", {}).get("stock", {}).has("silver"))
	assert_false(Defs.econ("market").has("silver_per_gold"))
	assert_false(Defs.econ("market").has("silver_cap"))
	for u: String in Defs.unit_order:
		assert_false((Defs.unit(u)["cost"] as Dictionary).has("silver"), u + " has no silver cost")


func test_starting_treasury_is_30_whole_gold() -> void:
	var t: Town = Game.player_town()
	assert_eq(Treasury.gold(t), 30)
	assert_eq(t.gold(), 30)
	assert_eq(Currency.format(30), "30g")


func test_currency_format_rounding_and_prices() -> void:
	assert_eq(Currency.format(0), "0g")
	assert_eq(Currency.format(5), "5g")
	assert_eq(Currency.format(-25), "-25g")
	assert_eq(Currency.format_amount(2.5), "3g")
	assert_eq(Currency.format_price(0.45), "0.45g")
	assert_eq(Currency.format_price(1.0), "1g")
	assert_eq(Currency.round_half_up(2.5), 3)
	assert_eq(Currency.round_half_up(-2.5), -3)
	assert_eq(Currency.format_rate(1.0), "+1g")
	assert_eq(Currency.format_rate(-1.5), "-2g")


func test_treasury_add_pay_are_whole_gold_and_uncapped() -> void:
	var t: Town = Game.player_town()
	t.stock["gold"] = 0
	Treasury.add(t, 120)
	assert_eq(Treasury.gold(t), 120, "no cap")
	assert_true(Treasury.pay(t, 20))
	assert_eq(Treasury.gold(t), 100)
	assert_false(Treasury.pay(t, 101), "short payment fails")
	assert_eq(Treasury.gold(t), 100, "failed payment changes nothing")
	assert_eq(Treasury.take(t, 150), 100, "take is clamped to the balance")
	assert_eq(Treasury.gold(t), 0)


func test_cost_rounding_is_half_up_with_a_minimum_of_one_gold() -> void:
	assert_eq(Treasury.cost_gold({}), 0)
	assert_eq(Treasury.cost_gold({"gold": 0.4}), 1, "non-zero rounds to at least 1g")
	assert_eq(Treasury.cost_gold({"gold": 0.5}), 1)
	assert_eq(Treasury.cost_gold({"gold": 2.5}), 3)
	assert_eq(Treasury.cost_gold({"gold": 7}), 7)
	assert_eq(Treasury.cost_gold({"wood": 999}), 0, "resources are not gold")


func test_units_buildings_and_market_use_gold_prices() -> void:
	assert_eq(Treasury.cost_gold(Defs.unit("footman")["cost"]), 7)
	assert_eq(int(Defs.unit("footman")["cost"]["iron"]), 3)
	assert_eq(Treasury.cost_gold(Defs.unit("spearman")["cost"]), 7)
	assert_eq(int(Defs.unit("spearman")["cost"]["wood"]), 2)
	assert_eq(Treasury.cost_gold(Defs.unit("bowman")["cost"]), 5)
	assert_eq(Treasury.cost_gold(Defs.unit("slinger")["cost"]), 3)
	for pair: Array in [["trained_footman", 25], ["trained_spearman", 25], ["crossbowman", 30],
			["skilled_bowman", 28], ["skilled_arbalest", 56], ["catapult", 63], ["siege_engine", 125]]:
		assert_eq(Treasury.cost_gold(Defs.unit(String(pair[0]))["cost"]), int(pair[1]), String(pair[0]))
	assert_eq(Treasury.cost_gold(Town.level_cost("town_hall", 2)), 30)
	assert_eq(Treasury.cost_gold(Town.level_cost("town_hall", 3)), 80)
	assert_eq(Treasury.cost_gold(Town.level_cost("woodcutter", 2)), 5)
	assert_eq(Treasury.cost_gold(Town.level_cost("woodcutter", 3)), 15)
	assert_eq(OrderBook.default_ratio(), 3, "market v3 default ask is 3:1")
	assert_eq(int(Game.market_rate("wood")["ratio"]), 0, "no stock: no rate yet")
	assert_eq(Market.seller_bonus_share(1), 0.1)
	assert_eq(Market.taker_bonus_share(1), 0.05)


func test_send_costs_round_the_whole_total_up() -> void:
	assert_eq(Game.send_cost_gold({"footman": 1}, Army.Mode.RAID), 3, "2g + 0.2g rounds up")
	assert_eq(Game.send_cost_gold({"footman": 5}, Army.Mode.RAID), 3, "exactly 3g")
	assert_eq(Game.send_cost_gold({"footman": 10}, Army.Mode.RAID), 4, "2g + 2g")
	assert_eq(Game.send_cost_gold({"footman": 11}, Army.Mode.RAID), 5, "4.2g rounds up")
	assert_eq(Game.send_cost_gold({"trained_footman": 10}, Army.Mode.CAPTURE), 20, "15g + 5g")
	assert_eq(Game.send_cost_gold({"trained_footman": 11}, Army.Mode.CAPTURE), 21, "20.5g rounds up")


func test_raid_tile_pays_4_gold_plus_8_percent_of_gold() -> void:
	var payout: Dictionary = Game._raid_payout_at(100, 1.0)
	assert_eq(int(payout["payout"]), 12, "4g base + floor(8% of 100g)")
	assert_eq(int(payout["take"]), 8, "the defender share")
	var low: Dictionary = Game._raid_payout_at(100, 0.2)
	assert_eq(int(low["payout"]), 2, "the whole payout is reward scaled")
	assert_eq(int(low["take"]), 1)
	assert_eq(int(Game._raid_payout_at(0, 1.0)["payout"]), 4, "the base is created even when broke")


func test_bank_totals_are_whole_gold() -> void:
	var t: Town = Game.player_town()
	t.set_level("market", 1)
	t.stock["wood"] = 100.0
	t.stock["gold"] = 0
	assert_eq(Bank.sell_gain("wood", 10.0), 1, "1g per 8 units, floored")
	assert_eq(Bank.sell_gain("wood", 1.0), 0, "under 8 units pays 0g")
	assert_eq(Bank.buy_cost("wood", 1.0), 2, "1.5g ceil to 2g")
	assert_eq(Bank.buy_cost("wood", 10.0), 15, "10 x 1.5 = 15g")
	assert_true(Game.bank_sell("player", "wood", 10.0))
	assert_eq(Treasury.gold(t), 1)
	t.stock["gold"] = 20
	var bought: Dictionary = Game.buy_resource("player", "wood", 1.0, 0)
	assert_eq(int(bought["gold_spent"]), 2, "the Bank fallback sells 1 unit for a whole 2g")
	assert_eq(Treasury.gold(t), 18)


func test_fractional_income_keeps_a_remainder() -> void:
	var t: Town = Game.player_town()
	t.set_level("town_hall", 2)
	t.units = {"crossbowman": 1}
	t.stock["grain"] = 300.0
	t.stock["gold"] = 30
	Economy.tick(t, 60.0, Game.rng)
	assert_eq(Treasury.gold(t), 30, "1g tax - 1.5g wages carries -0.5g")
	assert_almost_eq(t.gold_remainder, -0.5, 0.001)
	Economy.tick(t, 60.0, Game.rng)
	assert_eq(Treasury.gold(t), 29, "the negative remainder crosses")

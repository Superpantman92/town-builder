extends GutTest
## Viewer-first trade tiles (docs/REDESIGN_ECONOMY_SLOTS.md section 16 F):
## who offers, "You GIVE" / "You GET", both completion bonuses, lots left and
## no expiry, plus the two-sided completion log.

func before_each() -> void:
	Game.new_game(8402)
	Game.ai_enabled = false
	Game.paused = true
	Game.player_town().set_level("market", 1)
	Game.town("merchant").set_level("market", 1)
	Game.player_town().stock["stone"] = 100.0
	Game.player_town().stock["wood"] = 0.0
	Game.town("merchant").stock["wood"] = 300.0
	# A 1:1 wood rate makes a 10-wood lot worth exactly 10g.
	Game.set_ask("merchant", "wood", 1)


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _main() -> Node3D:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	return main


func _tile(ui: Control, offer: Dictionary) -> Button:
	ui.trade_strip.call("refresh")
	return ui.trade_strip.find_child("Offer%d" % int(offer["id"]), true, false) as Button


func test_rival_tile_is_viewer_first_with_offerer_give_get_bonuses_lots_and_no_expiry() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var ui: Control = main.ui
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(10, 10), 10.0)
	assert_false(offer.is_empty())
	var tile: Button = _tile(ui, offer)
	assert_not_null(tile)
	var offerer: Label = tile.find_child("Offerer", true, false)
	assert_string_contains(offerer.text, "Goldhaven", "the offering town")
	assert_string_contains(offerer.text, "Merchant", "the faction")
	var give: Label = tile.find_child("GiveLabel", true, false)
	var get: Label = tile.find_child("GetLabel", true, false)
	assert_string_contains(give.text, "You GIVE")
	assert_string_contains(give.text, "10 stone")
	assert_string_contains(get.text, "You GET")
	assert_string_contains(get.text, "10 wood")
	var deal: Label = tile.find_child("Deal", true, false)
	assert_string_contains(deal.text, "Bonus on completion")
	assert_string_contains(deal.text, "+1g for you", "taker bonus at Market L1")
	assert_string_contains(deal.text, "+1g for them", "seller bonus at Market L1")
	assert_string_contains((tile.find_child("Lots", true, false) as Label).text, "1 lot left")
	assert_string_contains((tile.find_child("Expiry", true, false) as Label).text, "No expiry")
	assert_not_null(tile.find_child("TakeOne", true, false), "Take 1 button")
	assert_not_null(tile.find_child("TakeAll", true, false), "Take all button")


func test_own_tile_still_reads_from_your_side_and_shows_your_seller_bonus() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var ui: Control = main.ui
	# The player's own 1:1 ask also drives the wood rate.
	Game.player_town().stock["wood"] = 300.0
	Game.set_ask("player", "wood", 1)
	var mine: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(10, 10), 10.0)
	assert_false(mine.is_empty())
	var tile: Button = _tile(ui, mine)
	assert_not_null(tile)
	assert_eq((tile.find_child("Offerer", true, false) as Label).text, "Your offer")
	assert_string_contains((tile.find_child("GiveLabel", true, false) as Label).text, "You GIVE: 10 wood")
	assert_string_contains((tile.find_child("GetLabel", true, false) as Label).text, "You GET: 10 stone")
	var deal: String = (tile.find_child("Deal", true, false) as Label).text
	assert_string_contains(deal, "+1g for you", "your 10% seller bonus")
	assert_string_contains(deal, "+1g for them", "the taker's 5% minimum 1g")


func test_bonus_capped_is_visible_on_a_tile() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var ui: Control = main.ui
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(10, 10), 10.0)
	Game.player_town().trade_bonus_events.append({"at": Game.clock, "gold": 4})
	var capped: Button = _tile(ui, offer)
	assert_string_contains((capped.find_child("Deal", true, false) as Label).text, "bonus capped")


func test_taking_a_rival_lot_credits_both_parties_and_logs_both_bonuses() -> void:
	var player: Town = Game.player_town()
	var merchant: Town = Game.town("merchant")
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(10, 10), 10.0)
	var player_gold: int = Treasury.gold(player)
	var merchant_gold: int = Treasury.gold(merchant)
	var player_stone: float = float(player.stock["stone"])
	assert_true(Game.take_trade_lot(int(offer["id"])))
	assert_eq(Treasury.gold(player), player_gold + 1, "the taker earns 5% of the 10g lot, minimum 1g")
	assert_eq(Treasury.gold(merchant), merchant_gold + 1, "the seller earns 10% of the 10g lot")
	assert_almost_eq(float(player.stock["stone"]), player_stone - 10.0, 0.001, "resource-for-resource")
	assert_almost_eq(float(player.stock["wood"]), 10.0, 0.001)
	var line: String = str(Game.events)
	assert_string_contains(line, "Trade done: +1g for you, +1g for The Merchant")
	assert_string_contains(line, "Bought 10 wood for 10 stone")


func test_your_offer_taken_by_ai_logs_your_seller_bonus_and_their_taker_bonus() -> void:
	var player: Town = Game.player_town()
	var merchant: Town = Game.town("merchant")
	player.stock["wood"] = 300.0
	Game.set_ask("player", "wood", 1)
	var mine: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(10, 10), 10.0)
	var player_gold: int = Treasury.gold(player)
	var merchant_gold: int = Treasury.gold(merchant)
	assert_true(Game.take_trade_lot(int(mine["id"]), "merchant"))
	assert_eq(Treasury.gold(player), player_gold + 1, "your 1g seller bonus")
	assert_eq(Treasury.gold(merchant), merchant_gold + 1, "their 1g taker bonus")
	assert_eq(player.trade_bonus_used(Game.clock), 1)
	var line: String = str(Game.events)
	assert_string_contains(line, "Trade done: +1g for you, +1g for The Merchant")
	assert_string_contains(line, "Sold 10 wood for 10 stone (+1g)")

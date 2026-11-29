extends GutTest
## Viewer-first trade tiles (owner 23:03, docs/REDESIGN_ECONOMY_SLOTS.md
## section 12 J): who offers, "You GIVE" / "You GET", both completion bonuses,
## lots left and expiry, plus the two-sided completion log.

func before_each() -> void:
	Game.new_game(8402)
	Game.ai_enabled = false
	Game.paused = true
	Game.player_town().set_level("market", 1)
	Game.town("merchant").set_level("market", 1)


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


func test_rival_tile_is_viewer_first_with_offerer_give_get_bonuses_lots_and_expiry() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var ui: Control = main.ui
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	var tile: Button = _tile(ui, offer)
	assert_not_null(tile)
	var offerer: Label = tile.find_child("Offerer", true, false)
	assert_string_contains(offerer.text, "Goldhaven", "the offering town")
	assert_string_contains(offerer.text, "Merchant", "the faction")
	var give: Label = tile.find_child("GiveLabel", true, false)
	var get: Label = tile.find_child("GetLabel", true, false)
	assert_string_contains(give.text, "You GIVE")
	assert_string_contains(give.text, "1s", "1 gold of board silver value")
	assert_string_contains(get.text, "You GET")
	assert_string_contains(get.text, "1 wood")
	var deal: Label = tile.find_child("Deal", true, false)
	assert_string_contains(deal.text, "Bonus on completion")
	assert_string_contains(deal.text, "+1s for you", "taker bonus at Market L1")
	assert_string_contains(deal.text, "+2s for them", "seller bonus at Market L1")
	assert_string_contains((tile.find_child("Lots", true, false) as Label).text, "5 lots left")
	assert_string_contains((tile.find_child("Expiry", true, false) as Label).text, "Expires in")


func test_own_tile_still_reads_from_your_side_and_shows_your_seller_bonus() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var ui: Control = main.ui
	var mine: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(mine.is_empty())
	var tile: Button = _tile(ui, mine)
	assert_not_null(tile)
	assert_eq((tile.find_child("Offerer", true, false) as Label).text, "Your offer")
	assert_string_contains((tile.find_child("GiveLabel", true, false) as Label).text, "You GIVE: 1 wood")
	assert_string_contains((tile.find_child("GetLabel", true, false) as Label).text, "You GET: 1s")
	var deal: String = (tile.find_child("Deal", true, false) as Label).text
	assert_string_contains(deal, "+2s for you", "your 20% seller bonus")
	assert_string_contains(deal, "+1s for them", "the taker's 10% bonus")


func test_bank_offer_names_itself_and_bonus_capped_is_visible() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var ui: Control = main.ui
	var bank_offer: Dictionary = Bank.make_offer(9001, Game.clock)
	assert_false(bank_offer.is_empty())
	Game.trade_offers.append(bank_offer)
	var tile: Button = _tile(ui, bank_offer)
	assert_not_null(tile)
	assert_eq((tile.find_child("Offerer", true, false) as Label).text, "Bank (discount)")
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	Game.player_town().trade_bonus_events.append({"at": Game.clock, "silver": 40})
	var capped: Button = _tile(ui, offer)
	assert_string_contains((capped.find_child("Deal", true, false) as Label).text, "bonus capped")


func test_taking_a_rival_lot_credits_both_parties_and_logs_both_bonuses() -> void:
	var player: Town = Game.player_town()
	var merchant: Town = Game.town("merchant")
	player.stock["gold"] = 20
	player.stock["silver"] = 0
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	var player_before: int = Treasury.total_silver(player)
	var merchant_before: int = Treasury.total_silver(merchant)
	assert_true(Game.take_trade_lot(int(offer["id"])))
	assert_eq(Treasury.total_silver(player), player_before, "pays the 1s ask and earns its 1s taker bonus")
	assert_eq(Treasury.total_silver(merchant), merchant_before + 3, "the seller gets the 1s ask plus 2s bonus")
	var line: String = str(Game.events)
	assert_string_contains(line, "Trade done: +1s for you, +2s for The Merchant")
	assert_string_contains(line, "Bought 1 wood for 1s")


func test_your_offer_taken_by_ai_logs_your_seller_bonus_and_their_taker_bonus() -> void:
	var player: Town = Game.player_town()
	var merchant: Town = Game.town("merchant")
	merchant.stock["gold"] = 20
	merchant.stock["silver"] = 0
	var mine: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0)
	var player_before: int = Treasury.total_silver(player)
	var merchant_before: int = Treasury.total_silver(merchant)
	assert_true(Game.take_trade_lot(int(mine["id"]), "merchant"))
	assert_eq(Treasury.total_silver(player), player_before + 3, "the ask plus your 2s seller bonus")
	assert_eq(Treasury.total_silver(merchant), merchant_before, "the taker pays the ask and gets its 1s bonus back")
	assert_eq(merchant.trade_bonus_used(Game.clock), 1, "the taker bonus was credited")
	var line: String = str(Game.events)
	assert_string_contains(line, "Trade done: +2s for you, +1s for The Merchant")
	assert_string_contains(line, "Sold 1 wood for 1s (+2s)")

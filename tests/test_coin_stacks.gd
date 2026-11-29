extends GutTest

const CoinStacks := preload("res://scripts/ui/coin_stacks.gd")
const TopBar := preload("res://scripts/ui/top_bar.gd")


func test_coin_piles_grow_independently_with_a_bounded_height() -> void:
	var piles := CoinStacks.new()
	add_child_autofree(piles)
	piles.set_amounts(0, 0)
	assert_eq(piles.gold_layers, 0)
	assert_eq(piles.silver_layers, 0)
	piles.set_amounts(1, 5)
	assert_eq(piles.gold_layers, 1)
	assert_eq(piles.silver_layers, 2, "the current remainder range has visible growth")
	piles.set_amounts(1, 50)
	assert_eq(piles.gold_layers, 1)
	assert_eq(piles.silver_layers, 5)
	piles.set_amounts(500, 100)
	assert_eq(piles.gold_layers, 7)
	assert_eq(piles.silver_layers, 7)
	piles.set_amounts(100_000, 0)
	assert_eq(piles.gold_layers, 7, "large treasuries fit the same space")
	assert_eq(piles.silver_layers, 0)
	assert_eq(piles.get_child_count(), 0, "coins are drawn without adding nodes")


func test_top_bar_updates_coin_piles_and_currency_label_from_treasury() -> void:
	Game.new_game(3)
	var bar := TopBar.new()
	add_child_autofree(bar)
	var piles: CoinStacks = bar.find_child("CoinStacks", true, false)
	var amount: Label = bar.chips["gold"]
	var town: Town = Game.player_town()
	town.stock["gold"] = 0
	bar.refresh()
	assert_string_starts_with(amount.text, "0s")
	assert_eq(piles.gold_layers, 0)
	assert_eq(piles.silver_layers, 0)
	town.stock["gold"] = 5005
	bar.refresh()
	assert_string_starts_with(amount.text, "500g 5s")
	assert_eq(piles.gold_layers, 7)
	assert_eq(piles.silver_layers, 2)
	town.stock["gold"] = -5
	bar.refresh()
	assert_string_starts_with(amount.text, "-5s")
	assert_eq(piles.gold_layers, 0)
	assert_eq(piles.silver_layers, 0)

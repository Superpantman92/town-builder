extends GutTest
## Gold-only coin pile in the top bar (#146, adapted after silver was removed).

const CoinStacks := preload("res://scripts/ui/coin_stacks.gd")
const TopBar := preload("res://scripts/ui/top_bar.gd")


func test_coin_pile_grows_with_a_bounded_height() -> void:
	var pile := CoinStacks.new()
	add_child_autofree(pile)
	pile.set_amount(0)
	assert_eq(pile.gold_layers, 0)
	pile.set_amount(1)
	assert_eq(pile.gold_layers, 1)
	pile.set_amount(60)
	assert_eq(pile.gold_layers, 4)
	pile.set_amount(100_000)
	assert_eq(pile.gold_layers, CoinStacks.GOLD_STEPS.size(), "large treasuries fit the same space")
	assert_eq(pile.get_child_count(), 0, "coins are drawn without adding nodes")


func test_top_bar_updates_the_coin_pile_from_the_treasury() -> void:
	Game.new_game(3)
	var bar := TopBar.new()
	add_child_autofree(bar)
	var pile: CoinStacks = bar.find_child("CoinStacks", true, false)
	assert_not_null(pile)
	var town: Town = Game.player_town()
	town.stock["gold"] = 0
	bar.refresh()
	assert_eq(pile.gold_layers, 0)
	town.stock["gold"] = 500
	bar.refresh()
	assert_eq(pile.gold_layers, 7)
	town.stock["gold"] = -5
	bar.refresh()
	assert_eq(pile.gold_layers, 0)

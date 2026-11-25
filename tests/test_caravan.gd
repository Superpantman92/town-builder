extends GutTest

var hub: HubEconomy
var market: BankMarket
var run: CaravanRun


func before_each() -> void:
	hub = HubEconomy.new()
	market = BankMarket.new()
	run = CaravanRun.new(hub, market, 10, 20.0)


func test_live_sales_pay_only_on_return_and_leave_taxes_untouched() -> void:
	hub.deposit_planks_at_hub(12)
	hub.add_worker(Vector3.ZERO)
	hub.advance(120.0)
	var taxes: int = hub.tax_pot
	assert_gt(taxes, 0)
	hub.add_gold(7)
	watch_signals(hub)
	for unit: int in range(10):
		assert_eq(run.stage(BankMarket.PLANKS), "")
	assert_eq(hub.hub_planks, 12)
	assert_signal_not_emitted(hub, "board_changed")

	assert_eq(run.dispatch(true), "")
	assert_eq(hub.hub_planks, 2)
	assert_eq(hub.hub_gold, 7)
	assert_signal_emit_count(hub, "board_changed", 1)
	run.advance(19.0, true)
	assert_eq(market.stock_of(BankMarket.PLANKS), 20)
	assert_almost_eq(run.route_progress, 0.95, 0.0001)

	# Counter purchases while the cart is out raise the arrival quote above
	# the one-gold floor. Price each unit against that changing inventory.
	assert_eq(market.buy(BankMarket.PLANKS, 10), 10)
	var arrival_quote: int = market.quote_sell(BankMarket.PLANKS)
	var comparison: BankMarket = BankMarket.new()
	comparison.buy(BankMarket.PLANKS, 10)
	var earned: int = 0
	for unit: int in range(10):
		earned += comparison.sell(BankMarket.PLANKS)
	run.advance(1.0, true)
	assert_eq(run.leg, CaravanRun.Leg.RETURNING)
	assert_eq(run.route_progress, 1.0)
	assert_eq(market.stock_of(BankMarket.PLANKS), 20)
	assert_lt(market.quote_sell(BankMarket.PLANKS), arrival_quote)
	assert_lt(earned, 10 * arrival_quote)
	assert_eq(hub.hub_gold, 7)
	assert_signal_emit_count(hub, "board_changed", 1)

	run.advance(19.0, true)
	assert_eq(hub.hub_gold, 7)
	run.advance(1.0, true)
	assert_eq(hub.hub_gold, 7 + earned)
	assert_eq(hub.tax_pot, taxes)
	assert_eq(run.leg, CaravanRun.Leg.IDLE)
	assert_eq(run.route_progress, 0.0)
	assert_signal_emit_count(hub, "board_changed", 2)
	run.advance(120.0, true)
	assert_eq(hub.hub_gold, 7 + earned)


func test_ten_planks_at_reference_stock_lower_the_market_value() -> void:
	hub.deposit_planks_at_hub(10)
	var starting_mid: float = market.quote_mid(BankMarket.PLANKS)
	var starting_buy: int = market.quote_buy(BankMarket.PLANKS)
	for unit: int in range(10):
		run.stage(BankMarket.PLANKS)
	run.dispatch(true)
	run.advance(40.0, true)
	assert_eq(market.stock_of(BankMarket.PLANKS), 30)
	assert_lt(market.quote_mid(BankMarket.PLANKS), starting_mid)
	assert_lt(market.quote_buy(BankMarket.PLANKS), starting_buy)
	assert_eq(hub.hub_gold, 10)
	assert_eq(run.leg, CaravanRun.Leg.IDLE)


func test_day_one_and_empty_load_rejections_do_not_spend() -> void:
	hub.deposit_slabs_at_hub(2)
	watch_signals(hub)
	assert_string_contains(run.dispatch(true), "empty")
	run.stage(BankMarket.SLABS)
	assert_string_contains(run.dispatch(false), "closed")
	assert_eq(hub.hub_slabs, 2)
	assert_eq(run.pending_units, 1)
	assert_eq(run.leg, CaravanRun.Leg.IDLE)
	assert_signal_not_emitted(hub, "board_changed")


func test_short_stock_at_send_leaves_the_remainder_and_staged_load() -> void:
	hub.deposit_iron_at_hub(2)
	run.stage(BankMarket.INGOTS)
	run.stage(BankMarket.INGOTS)
	hub.try_withdraw_ingot()
	watch_signals(hub)
	assert_string_contains(run.dispatch(true), "Short hub stock")
	assert_eq(hub.hub_iron, 1)
	assert_eq(run.pending_units, 2)
	assert_eq(run.leg, CaravanRun.Leg.IDLE)
	assert_signal_not_emitted(hub, "board_changed")


func test_staging_respects_cap_stock_and_one_good_and_clear_spends_nothing() -> void:
	run = CaravanRun.new(hub, market, 2)
	hub.deposit_iron_at_hub(3)
	hub.deposit_slabs_at_hub(1)
	hub.add_pile_wood(10)
	watch_signals(hub)
	assert_string_contains(run.stage(&"logs"), "Short hub stock")
	assert_eq(run.stage(BankMarket.INGOTS), "")
	assert_string_contains(run.stage(BankMarket.SLABS), "switch goods")
	assert_eq(run.stage(BankMarket.INGOTS), "")
	assert_string_contains(run.stage(BankMarket.INGOTS), "full")
	run.clear_load()
	assert_eq(run.pending_good, &"")
	assert_eq(run.pending_units, 0)
	assert_eq(run.stage(BankMarket.SLABS), "")
	assert_string_contains(run.stage(BankMarket.SLABS), "Short hub stock")
	assert_eq(hub.hub_iron, 3)
	assert_eq(hub.hub_slabs, 1)
	assert_eq(hub.pile_wood, 10)
	assert_signal_not_emitted(hub, "board_changed")


func test_only_one_cart_and_it_can_dispatch_again_after_return() -> void:
	hub.deposit_slabs_at_hub(2)
	run.stage(BankMarket.SLABS)
	run.dispatch(true)
	watch_signals(hub)
	assert_string_contains(run.stage(BankMarket.SLABS), "already out")
	assert_string_contains(run.dispatch(true), "already out")
	run.advance(20.0, true)
	assert_string_contains(run.dispatch(true), "already out")
	assert_eq(hub.hub_slabs, 1)
	assert_signal_not_emitted(hub, "board_changed")
	run.advance(20.0, true)
	assert_eq(run.stage(BankMarket.SLABS), "")
	assert_eq(run.dispatch(true), "")
	assert_eq(hub.hub_slabs, 0)


func test_unexpected_closure_returns_all_cargo_at_the_pad() -> void:
	hub.deposit_iron_at_hub(1)
	run.stage(BankMarket.INGOTS)
	run.dispatch(true)
	watch_signals(run)
	run.advance(20.0, false)
	assert_eq(hub.hub_iron, 0)
	assert_eq(market.stock_of(BankMarket.INGOTS), 20)
	run.advance(20.0, true)
	assert_eq(hub.hub_iron, 1)
	assert_eq(hub.hub_gold, 0)
	assert_signal_emitted_with_parameters(run, "returned", [0, 1])


func test_insufficient_bank_space_returns_the_entire_load() -> void:
	market.sell(BankMarket.SLABS, BankMarket.STOCK_CAP - 21)
	hub.deposit_slabs_at_hub(2)
	run.stage(BankMarket.SLABS)
	run.stage(BankMarket.SLABS)
	run.dispatch(true)
	run.advance(40.0, true)
	assert_eq(market.stock_of(BankMarket.SLABS), BankMarket.STOCK_CAP - 1)
	assert_eq(hub.hub_slabs, 2)
	assert_eq(hub.hub_gold, 0)

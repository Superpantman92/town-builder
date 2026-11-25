extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")

var main: Node3D
var player: Player
var bank: BankOfLumbria
var hub: HubEconomy
var clock: DayClock
var pickup_point: Marker3D
var buy_plank: BankControl
var buy_slab: BankControl
var buy_ingot: BankControl


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	main.set_physics_process(false)
	var town: Town = main.get_node("Town") as Town
	town.progress.unlock_all()
	town.set_physics_process(false)
	hub = town.sim
	player = main.get_node("Player") as Player
	player.set_physics_process(false)
	bank = main.get_node("BankPlaza/BankOfLumbria") as BankOfLumbria
	pickup_point = bank.get_node("PurchasePickup") as Marker3D
	buy_plank = bank.get_node("BuyPlank") as BankControl
	buy_slab = bank.get_node("BuySlab") as BankControl
	buy_ingot = bank.get_node("BuyIngot") as BankControl
	clock = main.get_node("DayClock") as DayClock
	hub.deposit_planks_at_hub(7)
	hub.deposit_slabs_at_hub(4)
	hub.deposit_iron_at_hub(3)
	hub.advance(200.0)
	assert_eq(hub.tax_pot, 50)


func test_day_one_blocks_selling_buying_and_drift() -> void:
	hub.add_gold(100)
	bank.market.buy(BankMarket.PLANKS)
	watch_signals(hub)
	assert_false(bank.is_open())
	assert_eq(bank.price_board_label.text, "Opens on day 2")
	player.pick_up_plank()
	assert_string_contains(bank.counter.prompt_text(player), "opens on day 2")
	bank.counter.interact(player)
	assert_eq(player.carried_planks, 1)
	player.drop_plank()
	for button: BankControl in [buy_plank, buy_slab, buy_ingot]:
		assert_string_contains(button.prompt_text(player), "opens on day 2")
		button.interact(player)
	bank.advance(32.0)
	assert_eq(bank.market.stock_of(BankMarket.PLANKS), 19)
	assert_eq(bank.market.stock_of(BankMarket.SLABS), 20)
	assert_eq(bank.market.stock_of(BankMarket.INGOTS), 20)
	assert_eq(pickup_point.get_child_count(), 0)
	assert_signal_not_emitted(hub, "board_changed")
	_assert_hub(100)


func test_counter_sells_processed_goods_into_the_treasury() -> void:
	bank.market.sell(BankMarket.INGOTS)
	_open_bank()
	watch_signals(hub)
	assert_false(hub.board_snapshot().gold.unlocked)
	await wait_physics_frames(2)
	player.pick_up_ingot()
	_aim_at(bank.counter.global_position)
	assert_same(player.interactor.ray_target, bank.counter)
	assert_eq(player.current_prompt_text(), "[Click / E] Sell iron ingot (25 gold)")
	player.try_use()
	assert_false(player.is_carrying())
	assert_eq(player.current_prompt_text(), "Sold for 25 gold")
	assert_eq(bank.market.stock_of(BankMarket.INGOTS), 22)
	assert_string_contains(bank.price_board_label.text, "Ingots  22  ·  24 / 31")
	assert_true(hub.board_snapshot().gold.unlocked)
	_assert_hub(25)

	player.pick_up_plank()
	player.try_interact()
	assert_false(player.is_carrying())
	assert_eq(bank.market.stock_of(BankMarket.PLANKS), 21)
	player.pick_up_slab()
	player.try_interact()
	assert_false(player.is_carrying())
	assert_eq(bank.market.stock_of(BankMarket.SLABS), 21)
	assert_signal_emit_count(hub, "board_changed", 3)
	_assert_hub(47)


func test_buttons_sell_carryable_goods_at_the_pre_trade_quote() -> void:
	bank.market.buy(BankMarket.INGOTS)
	_open_bank()
	hub.add_gold(63)
	watch_signals(hub)
	await wait_physics_frames(2)

	_aim_at(buy_ingot.global_position)
	assert_same(player.interactor.ray_target, buy_ingot)
	assert_eq(player.current_prompt_text(), "[Click / E] Buy iron ingot (35 gold)")
	player.try_use()
	_assert_hub(28)
	assert_eq(bank.market.stock_of(BankMarket.INGOTS), 18)
	assert_string_contains(bank.price_board_label.text, "Ingots  18  ·  30 / 37")
	assert_eq(player.current_prompt_text(), "Buy iron ingot (37 gold) · Collect the counter pickup")
	buy_plank.interact(player)
	assert_eq(pickup_point.get_child_count(), 1)
	assert_eq(bank.market.stock_of(BankMarket.PLANKS), 20)
	_assert_hub(28)
	await _collect_pickup(Player.Carried.INGOT)
	player.drop_ingot()

	_aim_at(buy_plank.global_position)
	assert_same(player.interactor.ray_target, buy_plank)
	player.try_interact()
	assert_eq(bank.market.stock_of(BankMarket.PLANKS), 19)
	_assert_hub(17)
	await _collect_pickup(Player.Carried.PLANK)
	player.drop_plank()

	_aim_at(buy_slab.global_position)
	assert_same(player.interactor.ray_target, buy_slab)
	player.try_interact()
	assert_eq(bank.market.stock_of(BankMarket.SLABS), 19)
	_assert_hub(0)
	await _collect_pickup(Player.Carried.SLAB)
	assert_signal_emit_count(hub, "board_changed", 3)
	assert_true(hub.board_snapshot().gold.unlocked)


func test_raw_goods_and_empty_hands_cannot_sell() -> void:
	_open_bank()
	watch_signals(hub)
	assert_string_contains(bank.counter.prompt_text(player), "Carry a plank")
	bank.counter.interact(player)
	for methods: Array in [
		[player.pick_up_log, player.drop_log],
		[player.pick_up_stone, player.drop_stone],
		[player.pick_up_iron_ore, player.drop_iron_ore],
	]:
		(methods[0] as Callable).call()
		assert_string_contains(bank.counter.prompt_text(player), "Only planks, slabs, and iron ingots")
		var carried: Player.Carried = player.carried
		bank.counter.interact(player)
		assert_eq(player.carried, carried)
		assert_eq(player.carried_count, 1)
		(methods[1] as Callable).call()
	assert_signal_not_emitted(hub, "board_changed")
	_assert_hub(0)


func test_short_gold_and_full_hands_leave_stock_and_gold_unchanged() -> void:
	_open_bank()
	watch_signals(hub)
	assert_eq(buy_plank.prompt_text(player), "Buy plank (11 gold) · Short gold (0 in treasury)")
	buy_plank.interact(player)
	_assert_hub(0)
	assert_signal_not_emitted(hub, "board_changed")
	hub.add_gold(100)
	player.pick_up_log()
	assert_eq(buy_plank.prompt_text(player), "Buy plank (11 gold) · Hands full")
	buy_plank.interact(player)
	assert_eq(player.carried_planks, 0)
	assert_eq(player.carried, Player.Carried.LOG)
	assert_eq(bank.market.stock_of(BankMarket.PLANKS), 20)
	assert_eq(pickup_point.get_child_count(), 0)
	assert_signal_emit_count(hub, "board_changed", 1)
	_assert_hub(100)


func test_sold_out_and_full_bank_stock_reject_trades() -> void:
	bank.market.buy(BankMarket.PLANKS, 20)
	bank.market.sell(BankMarket.SLABS, BankMarket.STOCK_CAP - 20)
	_open_bank()
	hub.add_gold(100)
	watch_signals(hub)
	assert_eq(buy_plank.prompt_text(player), "Buy plank (28 gold) · Sold out")
	buy_plank.interact(player)
	assert_eq(bank.market.stock_of(BankMarket.PLANKS), 0)
	assert_eq(pickup_point.get_child_count(), 0)
	player.pick_up_slab()
	assert_eq(bank.counter.prompt_text(player), "Bank stock full for this item")
	bank.counter.interact(player)
	assert_eq(player.carried_slabs, 1)
	assert_eq(bank.market.stock_of(BankMarket.SLABS), BankMarket.STOCK_CAP)
	assert_signal_not_emitted(hub, "board_changed")
	_assert_hub(100)


func test_board_and_button_quotes_refresh_when_stock_drifts() -> void:
	bank.market.buy(BankMarket.INGOTS, 4)
	_open_bank()
	hub.add_gold(100)
	assert_string_contains(bank.price_board_label.text, "Ingots  16  ·  33 / 42")
	assert_eq(buy_ingot.prompt_text(player), "[Click / E] Buy iron ingot (42 gold)")
	main.call("_physics_process", 7.0)
	assert_eq(bank.market.stock_of(BankMarket.INGOTS), 16)
	main.call("_physics_process", 1.0)
	assert_string_contains(bank.price_board_label.text, "Ingots  17  ·  31 / 39")
	assert_eq(buy_ingot.prompt_text(player), "[Click / E] Buy iron ingot (39 gold)")
	_assert_hub(100)


func _open_bank() -> void:
	clock.advance(clock.day_length)
	assert_true(bank.is_open())


func _aim_at(target: Vector3) -> void:
	player.global_position = Vector3(target.x, bank.global_position.y, target.z - 1.4)
	player.camera.look_at_from_position(target + Vector3(0.0, 0.65, -3.0), target)
	player.interactor.update_target(player, player.camera)


func _collect_pickup(kind: Player.Carried) -> void:
	assert_false(player.is_carrying())
	assert_eq(pickup_point.get_child_count(), 1)
	var pickup: Node3D = pickup_point.get_child(0) as Node3D
	assert_eq(pickup.position, Vector3.ZERO)
	await wait_physics_frames(2)
	var shape: CollisionShape3D = pickup.get_node("Collision") as CollisionShape3D
	_aim_at(shape.global_position)
	assert_same(player.interactor.ray_target, pickup)
	player.try_interact()
	assert_eq(player.carried, kind)
	assert_eq(player.carried_count, 1)
	await wait_process_frames(1)
	assert_eq(pickup_point.get_child_count(), 0)
	assert_null(player.interactor.current_target)
	assert_null(player.interactor.ray_target)


func _assert_hub(gold: int) -> void:
	assert_eq(hub.hub_gold, gold)
	assert_eq(hub.tax_pot, 50)
	assert_eq(hub.hub_planks, 7)
	assert_eq(hub.hub_slabs, 4)
	assert_eq(hub.hub_iron, 3)

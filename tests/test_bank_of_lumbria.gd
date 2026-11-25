extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const BANK_SCENE: PackedScene = preload("res://scenes/props/bank_of_lumbria.tscn")

var main: Node3D
var town: Town
var player: Player
var bank: BankOfLumbria
var clock: DayClock


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	main.set_physics_process(false)
	town = main.get_node("Town") as Town
	town.progress.unlock_all()
	town.set_physics_process(false)
	player = main.get_node("Player") as Player
	player.set_physics_process(false)
	bank = main.get_node("BankPlaza/BankOfLumbria") as BankOfLumbria
	clock = main.get_node("DayClock") as DayClock


func test_bank_starts_as_a_neutral_landmark_and_hall_shows_day_one() -> void:
	assert_eq(bank.global_position, BankOfLumbria.MAP_CENTRE)
	assert_false(town.perimeter.is_inside_perimeter(bank.global_position))
	assert_false(town.buildings.has(bank))
	for recipe: BuildingRecipe in town.catalog.recipes:
		assert_ne(recipe.scene, BANK_SCENE)
	assert_eq(_day_plaque().text, "Day 1")
	assert_false(bank.is_open())
	assert_true((bank.get_node("TellerShutter") as Node3D).visible)
	assert_true((bank.get_node("Door") as Node3D).visible)
	assert_eq((bank.get_node("StatusSign/Label") as Label3D).text, "CLOSED · OPENS DAY 2")


func test_closed_counter_and_door_reject_use_without_changing_stock() -> void:
	var door: BankControl = bank.get_node("DoorControl") as BankControl
	_seed_stock()
	player.pick_up_plank()
	await wait_physics_frames(2)

	_aim_at(door)
	assert_same(player.interactor.ray_target, door)
	assert_eq(player.current_prompt_text(), "Closed — opens on day 2")
	player.try_use()
	assert_eq(player.current_prompt_text(), "Locked — opens on day 2")

	var counter_position: Vector3 = bank.counter.global_position
	player.global_position = Vector3(counter_position.x, bank.global_position.y, counter_position.z - 1.4)
	player.interactor.update_target(player, null)
	assert_same(player.interactor.current_target, bank.counter)
	assert_eq(player.current_prompt_text(), "Closed — opens on day 2")
	player.try_interact()
	assert_eq(player.current_prompt_text(), "Locked — opens on day 2")
	assert_eq(player.carried_planks, 1)
	_assert_stock()


func test_start_of_day_two_opens_the_bank_and_enables_counter_and_board() -> void:
	_seed_stock()
	var door: CollisionShape3D = bank.get_node("Door/Collision") as CollisionShape3D
	var approach: Transform3D = Transform3D(Basis.IDENTITY, bank.to_global(Vector3(2.15, 0.08, -4.3)))
	await wait_physics_frames(2)
	assert_true(player.test_move(approach, Vector3.BACK * 3.0), "The locked door blocks entry")
	clock.advance(clock.day_length)
	assert_true(bank.is_open())
	assert_eq(_day_plaque().text, "Day 2")
	assert_eq((bank.get_node("StatusSign/Label") as Label3D).text, "OPEN")
	assert_false((bank.get_node("TellerShutter") as Node3D).visible)
	assert_false((bank.get_node("Door") as Node3D).visible)
	assert_string_contains(bank.price_board_label.text, "Planks")
	await wait_physics_frames(2)
	assert_true(door.disabled)
	assert_false(player.test_move(approach, Vector3.BACK * 3.0), "The open doorway is walkable")

	_aim_at(bank.counter)
	assert_same(player.interactor.ray_target, bank.counter)
	assert_eq(player.current_prompt_text(), "Carry a plank, slab, or iron ingot to sell")
	player.try_use()
	assert_eq(player.current_prompt_text(), "Carry a plank, slab, or iron ingot to sell")

	var board: BankControl = bank.get_node("PriceBoard") as BankControl
	_aim_at(board)
	assert_same(player.interactor.ray_target, board)
	assert_eq(player.current_prompt_text(), "[Click / E] Check the price board")
	player.try_interact()
	assert_eq(player.current_prompt_text(), "Sell and buy prices are in gold")
	_assert_stock()

	clock.advance(clock.day_length)
	assert_true(bank.is_open())
	assert_eq(_day_plaque().text, "Day 3")


func test_session_clock_opens_rival_trading_and_the_board_tracks_the_latest_trade() -> void:
	var rivals: RivalEconomy = main.get("rival_economy")
	watch_signals(rivals)
	clock.advance(clock.day_length - 1.0)
	assert_false(bank.is_open())
	assert_false(bank.last_trade_label.visible)
	assert_eq(bank.market.stock_of(BankMarket.SLABS), 20)
	assert_signal_not_emitted(rivals, "traded")

	# Crossing into day 2 grants only one second of open trading time.
	clock.advance(2.0)
	assert_true(bank.is_open())
	assert_eq(bank.last_trade_label.text, "Last trade: —")
	assert_eq(bank.market.stock_of(BankMarket.SLABS), 20)
	clock.advance(39.0)
	assert_true(bank.last_trade_label.visible)
	assert_ne(bank.market.stock_of(BankMarket.SLABS), 20)
	assert_string_contains(bank.price_board_label.text, "Slabs  %d" % bank.market.stock_of(BankMarket.SLABS))

	var last_trade: Array = get_signal_parameters(rivals, "traded")
	var rival: RivalTown = last_trade[0]
	var amount: int = last_trade[2]
	var item: String = BankOfLumbria.GOOD_NAMES[last_trade[1]]
	var verb: String = "sold" if last_trade[3] else "bought"
	var latest: String = bank.last_trade_label.text
	assert_eq(latest, "Last trade: %s %s %d %s%s" % [rival.name, verb, amount, item,
		"" if amount == 1 else "s"])
	bank.advance(bank.drift_seconds)
	assert_eq(bank.last_trade_label.text, latest, "Market drift preserves the most recent trade")


func _aim_at(control: BankControl) -> void:
	var target: Vector3 = control.global_position
	player.global_position = Vector3(target.x, bank.global_position.y, target.z - 1.4)
	var camera: Camera3D = player.camera
	camera.look_at_from_position(target + Vector3(0.0, 0.65, -3.0), target)
	player.interactor.update_target(player, camera)


func _day_plaque() -> Label3D:
	return town.hall.get_node("Console/DayPlaque/Label") as Label3D


func _seed_stock() -> void:
	town.sim.deposit_planks_at_hub(7)
	town.sim.deposit_slabs_at_hub(4)
	town.sim.advance(40.0)
	assert_eq(town.sim.collect_taxes(), 10)
	watch_signals(town.sim)


func _assert_stock() -> void:
	assert_signal_not_emitted(town.sim, "board_changed")
	assert_eq(town.sim.hub_gold, 10)
	assert_eq(town.sim.hub_planks, 7)
	assert_eq(town.sim.hub_slabs, 4)

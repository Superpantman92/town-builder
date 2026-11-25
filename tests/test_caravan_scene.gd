extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")

var main: Node3D
var hub: HubEconomy
var bank: BankOfLumbria
var board: CaravanBoard
var route: CaravanRoute
var clock: DayClock
var player: Player


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	main.set_physics_process(false)
	var town: Town = main.get_node("Town") as Town
	town.progress.unlock_all()
	town.set_physics_process(false)
	hub = town.sim
	bank = main.get_node("BankPlaza/BankOfLumbria") as BankOfLumbria
	board = town.get_node("CaravanBoard") as CaravanBoard
	route = main.get_node("CaravanRoute") as CaravanRoute
	clock = main.get_node("DayClock") as DayClock
	player = main.get_node("Player") as Player
	player.set_physics_process(false)


func test_physical_controls_stage_clear_and_dispatch_with_day_feedback() -> void:
	hub.deposit_planks_at_hub(2)
	hub.deposit_slabs_at_hub(3)
	hub.deposit_iron_at_hub(4)
	assert_same(board.run, route.run)
	assert_eq(board.run.cargo_cap, 10)
	await wait_physics_frames(2)

	var plank: CaravanControl = board.get_node("PlankButton") as CaravanControl
	var slab: CaravanControl = board.get_node("SlabButton") as CaravanControl
	var ingot: CaravanControl = board.get_node("IngotButton") as CaravanControl
	var clear: CaravanControl = board.get_node("ClearButton") as CaravanControl
	_aim_at(plank)
	player.try_use()
	assert_eq(board.run.pending_good, BankMarket.PLANKS)
	assert_eq(board.run.pending_units, 1)
	_aim_at(slab)
	assert_string_contains(player.current_prompt_text(), "switch goods")
	_aim_at(clear)
	player.try_interact()
	assert_eq(board.run.pending_units, 0)
	_aim_at(slab)
	player.try_interact()
	assert_eq(board.run.pending_good, BankMarket.SLABS)
	clear.interact(player)
	_aim_at(ingot)
	player.try_interact()
	assert_eq(board.run.pending_good, BankMarket.INGOTS)
	assert_eq(hub.hub_planks, 2)
	assert_eq(hub.hub_slabs, 3)
	assert_eq(hub.hub_iron, 4)

	_aim_at(board.send_lever)
	assert_string_contains(player.current_prompt_text(), "opens day 2")
	player.try_interact()
	assert_string_contains(board.status.text, "opens day 2")
	assert_eq(hub.hub_iron, 4)
	clock.advance(clock.day_length)
	assert_eq(board.status.text, "Cart at the gate")
	player.try_interact()
	assert_eq(hub.hub_iron, 3)
	assert_eq(board.run.leg, CaravanRun.Leg.OUTBOUND)
	assert_string_contains(board.status.text, "road to Lumbria")
	assert_string_contains(player.current_prompt_text(), "already out")


func test_main_ticks_move_the_cart_and_refresh_both_price_boards() -> void:
	var pad: Marker3D = route.get_node("CartPad") as Marker3D
	var quote: Label3D = board.get_node("IngotQuote") as Label3D
	assert_eq(route.cart.global_position, pad.global_position)
	hub.deposit_iron_at_hub(3)
	clock.advance(clock.day_length)
	assert_eq(quote.text, "3  ·  27 gold")
	# The counter and hall read the same market, including changes while in town.
	player.pick_up_ingot()
	bank.counter.interact(player)
	assert_eq(hub.hub_gold, 27)
	assert_string_contains(bank.price_board_label.text, "Ingots  21")
	for unit: int in range(3):
		board.stage(BankMarket.INGOTS)
	board.send_lever.interact(player)
	assert_eq(quote.text, "0  ·  25 gold")

	main.call("_physics_process", 2.0)
	assert_gt(route.cart.global_position.z, pad.global_position.z)
	# Market drift brings stock back to 20 while the cart is on the road.
	main.call("_physics_process", route.leg_seconds - 2.0)
	assert_eq(route.run.leg, CaravanRun.Leg.RETURNING)
	assert_almost_eq(route.cart.global_position.z, bank.global_position.z - 5.6, 0.001)
	assert_lt(-route.cart.global_basis.z.z, -0.99, "Cart faces back toward town")
	assert_string_contains(bank.price_board_label.text, "Ingots  23  ·  23")
	assert_eq(quote.text, "0  ·  23 gold")
	assert_eq(hub.hub_gold, 27)
	assert_string_contains(board.status.text, "Returning")

	main.call("_physics_process", route.leg_seconds)
	assert_eq(route.cart.global_position, pad.global_position)
	assert_eq(hub.hub_gold, 103)
	assert_eq(board.status.text, "Delivered 76 gold")


func test_route_samples_clear_the_gate_and_travel_along_the_bank_road() -> void:
	var walls: PerimeterWalls = main.get_node("PerimeterWalls") as PerimeterWalls
	var road: Node3D = main.get_node("BankRoad") as Node3D
	var gate: Vector3 = walls.gate_point(0.0)
	assert_true(walls.is_inside_perimeter(route.cart.global_position))
	await wait_physics_frames(2)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(1.7, 1.02, 2.66)
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = 1
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for sample: int in range(81):
		route.follower.progress_ratio = sample / 80.0
		var pose: Transform3D = route.cart.global_transform
		query.transform = pose.translated_local(Vector3(0, 0.55, -0.16))
		assert_true(space.intersect_shape(query, 1).is_empty(), "Clear at %s" % pose.origin)
		if pose.origin.z > gate.z:
			assert_almost_eq(pose.origin.x, road.global_position.x, 0.001, "Follow the road centerline")
			assert_gt(-pose.basis.z.z, 0.99, "Cart faces the bank on the outbound leg")


func _aim_at(control: CaravanControl) -> void:
	var target: Vector3 = control.global_position
	player.global_position = Vector3(target.x, board.global_position.y, target.z + 1.15)
	player.camera.look_at_from_position(target + Vector3(0.0, 0.5, 2.3), target)
	player.interactor.update_target(player, player.camera)
	assert_same(player.interactor.ray_target, control)

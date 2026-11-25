extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const PLOT: Vector3 = Vector3(-7.5, 2.2, 9.5)

var town: Town
var player: Player


func before_each() -> void:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	town.progress.unlock_all()
	player = main.get_node("Player") as Player
	town.set_physics_process(false)
	player.set_physics_process(false)


func test_the_hall_board_builds_and_opens_the_barracks() -> void:
	var board: BuildBoard = town.get_node("BuildBoard") as BuildBoard
	var control: BuildBoardControl = board.control_for(BuildingRecipe.BARRACKS)
	assert_not_null(control)
	assert_null(town.get_node_or_null("Barracks"))
	assert_eq(control.recipe.plank_cost, 20)
	assert_eq(control.recipe.slab_cost, 15)
	assert_true(town.perimeter.is_inside_perimeter(town.rally_point.global_position))
	assert_false(town.perimeter.is_inside_perimeter(town.attack_flag.global_position))
	assert_gt(town.attack_flag.global_position.x, 2.58, "The flag stands off the bank road")
	var rally_plot: Vector3 = town.rally_point.global_position + Vector3(1.4, 0.0, -0.5)
	assert_string_contains(town.placement_problem(control.recipe, rally_plot, 0.0), "rally")
	town.sim.deposit_planks_at_hub(21)
	town.sim.deposit_slabs_at_hub(15)
	control.interact(player)
	town.placer.set_pose(PLOT, PI)
	assert_eq(town.placer.confirm(player), Town.PlaceStatus.PLACED)
	if town.sites.is_empty():
		return
	assert_eq(town.sim.hub_planks, 1)
	assert_eq(town.sim.hub_slabs, 0)
	var site: ConstructionSite = town.sites[0]
	var barracks: Barracks = site.model as Barracks
	assert_null(barracks.roster, "Recruitment stays closed while under construction")
	site.record.add_work(site.record.recipe.foundation_seconds)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FRAME)
	site.record.add_work(site.record.recipe.frame_seconds)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.RISING)
	site.record.add_work(site.record.recipe.rise_seconds)
	assert_eq(barracks.get_parent(), town)
	assert_not_null(barracks.roster)
	assert_eq(town.built_count(BuildingRecipe.BARRACKS), 1)
	assert_eq(town.build_status(control.recipe), Town.BuildStatus.ALREADY_BUILT)


func test_recruitment_control_reports_failure_and_summary_tracks_roster() -> void:
	var barracks: Barracks = town.spawn_finished_building(BuildingRecipe.BARRACKS, PLOT, PI) as Barracks
	var button: BarracksControl = barracks.get_node("RecruitmentBoard/Foot") as BarracksControl
	var feedback: Label3D = barracks.get_node("RecruitmentBoard/Feedback") as Label3D
	var totals: Label3D = barracks.get_node("ArmySummary/Totals") as Label3D
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	player.global_position = barracks.to_global(Vector3(-1.28, 0.0, 2.45))
	camera.look_at_from_position(barracks.to_global(Vector3(-1.28, 2.3, 4.2)), button.global_position)
	await get_tree().physics_frame
	player.interactor.update_target(player, camera)
	assert_true(Interactable.supports(button))
	assert_true(button.can_interact(player))
	assert_eq(player.interactor.ray_target, button)
	assert_string_contains(player.current_prompt_text(), "50 gold + 1 sword")
	assert_eq(barracks.roster.cost_label(ArmyRoster.Kind.RANGED), "60 gold + 1 bow")
	assert_eq(barracks.roster.cost_label(ArmyRoster.Kind.SIEGE), "75 gold + 5 planks + 2 iron")
	town.sim.add_gold(49)
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.SWORD)
	player.try_interact()
	assert_string_contains(feedback.text, "treasury gold")
	assert_string_contains(totals.text, "0/12")
	assert_eq(town.sim.hub_gold, 49)
	assert_eq(town.sim.weapon_count(WeaponType.Kind.SWORD), 1)
	town.sim.add_gold(1)
	player.try_use()
	assert_string_contains(feedback.text, "recruited")
	assert_string_contains(totals.text, "Foot 1")
	assert_string_contains(totals.text, "1/12")
	barracks.roster.remove(0)
	assert_string_contains(totals.text, "Foot 0")
	assert_string_contains(totals.text, "0/12")
	assert_null(barracks.get_node_or_null("Units/FootSoldier1"))
	await get_tree().process_frame


func test_orders_muster_guard_and_march_both_ways_through_the_gate() -> void:
	var barracks: Barracks = town.spawn_finished_building(BuildingRecipe.BARRACKS, PLOT, PI) as Barracks
	barracks.set_physics_process(false)
	town.sim.add_gold(750)
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.SWORD, 6)
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.BOW, 5)
	town.sim.deposit_planks_at_hub(5)
	town.sim.deposit_iron_at_hub(2)
	var foot: BarracksControl = barracks.get_node("RecruitmentBoard/Foot") as BarracksControl
	var ranged: BarracksControl = barracks.get_node("RecruitmentBoard/Ranged") as BarracksControl
	var siege: BarracksControl = barracks.get_node("RecruitmentBoard/Siege") as BarracksControl
	for index: int in 5:
		foot.interact(player)
		ranged.interact(player)
	foot.interact(player)
	siege.interact(player)
	assert_eq(barracks.roster.size(), 12)
	var soldiers: Array[SoldierView] = []
	var ram: Node3D = barracks.get_node("Units/Siege12") as Node3D
	var ram_position: Vector3 = ram.global_position
	for child: Node in barracks.get_node("Units").get_children():
		if child is SoldierView:
			soldiers.append(child as SoldierView)
			assert_true(child.global_position.is_equal_approx(barracks.spawn_pad.global_position))
	assert_eq(soldiers.size(), 11)

	var centre: BarracksControl = barracks.get_node("OrdersBoard/DefendCentre") as BarracksControl
	var perimeter: BarracksControl = barracks.get_node("OrdersBoard/DefendPerimeter") as BarracksControl
	var attack: BarracksControl = barracks.get_node("OrdersBoard/Attack") as BarracksControl
	var status: Label3D = barracks.get_node("OrdersBoard/Status") as Label3D
	centre.interact(player)
	assert_eq(barracks.orders.order, ArmyOrders.Order.DEFEND_CENTRE)
	assert_string_contains(centre.prompt_text(player), "active")
	assert_true(soldiers[0].agent.destination.is_equal_approx(barracks.orders.rally_position(0)),
		"Recruits still muster before reporting to the current order")
	_run_march(barracks)
	for soldier: SoldierView in soldiers:
		assert_true(soldier.agent.has_arrived(), "Every soldier joins the hall formation")
		assert_lt(soldier.global_position.distance_to(town.hall.global_position), 3.5)
		assert_lt(soldier.global_position.z, town.hall.global_position.z)

	perimeter.interact(player)
	assert_eq(barracks.orders.order, ArmyOrders.Order.DEFEND_PERIMETER)
	assert_false(centre.prompt_text(player).contains("active"))
	_run_march(barracks)
	var guard_posts: Array[Vector3] = []
	for soldier: SoldierView in soldiers:
		assert_true(soldier.agent.has_arrived(), "Every soldier reaches a distinct guard post")
		assert_true(town.perimeter.is_inside_perimeter(soldier.global_position))
		var radial_distance: float = soldier.global_position.distance_to(town.perimeter.global_position)
		assert_almost_eq(radial_distance, town.perimeter.inner_radius - 0.75, 0.02)
		assert_does_not_have(guard_posts, soldier.global_position)
		guard_posts.append(soldier.global_position)

	attack.interact(player)
	assert_eq(barracks.orders.order, ArmyOrders.Order.ATTACK)
	assert_eq(barracks.orders.attack_phase, ArmyOrders.AttackPhase.MARCHING)
	_assert_gate_routes(soldiers, true)
	_advance_to_attack_phase(barracks, ArmyOrders.AttackPhase.AT_FLAG)
	assert_eq(status.text, "Holding at the flag")
	for soldier: SoldierView in soldiers:
		assert_false(town.perimeter.is_inside_perimeter(soldier.global_position))
		assert_lt(soldier.global_position.distance_to(town.attack_flag.global_position), 3.3)
	barracks.advance(barracks.attack_wait_seconds * 0.5)
	assert_eq(barracks.orders.attack_phase, ArmyOrders.AttackPhase.AT_FLAG)
	_advance_to_attack_phase(barracks, ArmyOrders.AttackPhase.RETURNING)
	assert_eq(status.text, "Returning to rally")
	_assert_gate_routes(soldiers, false)
	_run_march(barracks)
	assert_eq(barracks.orders.order, ArmyOrders.Order.RALLY)
	assert_eq(status.text, "Rally point")
	for slot: int in soldiers.size():
		assert_true(soldiers[slot].global_position.is_equal_approx(barracks.orders.rally_position(slot)))
	assert_eq(ram.global_position, ram_position, "The visual-only ram stays parked through orders")
	assert_eq(town.sim.workers.size(), 1)


func test_an_order_during_attack_replaces_it_and_routes_back_inside() -> void:
	var barracks: Barracks = town.spawn_finished_building(BuildingRecipe.BARRACKS, PLOT, PI) as Barracks
	barracks.set_physics_process(false)
	town.sim.add_gold(100)
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.SWORD, 2)
	var button: BarracksControl = barracks.get_node("RecruitmentBoard/Foot") as BarracksControl
	button.interact(player)
	button.interact(player)
	var soldier: SoldierView = barracks.get_node("Units/FootSoldier1") as SoldierView
	var second_soldier: SoldierView = barracks.get_node("Units/FootSoldier2") as SoldierView
	barracks.orders.issue(ArmyOrders.Order.DEFEND_PERIMETER)
	_run_march(barracks)
	assert_true(soldier.agent.has_arrived())
	assert_true(second_soldier.agent.has_arrived())
	assert_gt(soldier.global_position.distance_to(second_soldier.global_position), 25.0,
		"Even two guards spread around the palisade")
	barracks.orders.issue(ArmyOrders.Order.ATTACK)
	_advance_to_attack_phase(barracks, ArmyOrders.AttackPhase.AT_FLAG)
	barracks.orders.issue(ArmyOrders.Order.DEFEND_CENTRE)
	_assert_gate_routes([soldier, second_soldier], false)
	_run_march(barracks)
	assert_eq(barracks.orders.order, ArmyOrders.Order.DEFEND_CENTRE)
	assert_true(soldier.agent.has_arrived())
	assert_true(town.perimeter.is_inside_perimeter(soldier.global_position))


func _assert_gate_routes(soldiers: Array[SoldierView], outbound: bool) -> void:
	var inside: Vector3 = town.perimeter.gate_point(-town.gate_inside_depth)
	var outside: Vector3 = town.perimeter.gate_point(town.gate_outside_depth)
	for soldier: SoldierView in soldiers:
		var route: Array[Vector3] = soldier.agent.remaining_route()
		var first: int = route.find(inside if outbound else outside)
		var last: int = route.find(outside if outbound else inside)
		assert_gte(first, 0, "The route enters the gate approach")
		assert_eq(last, first + 1, "The route crosses the gate in the correct direction")
		var from: Vector3 = soldier.global_position
		for to: Vector3 in route:
			if town.sim.is_inside_yard(from) != town.sim.is_inside_yard(to):
				assert_true(is_equal_approx(from.x, to.x) and is_zero_approx(from.x),
					"Every planned wall crossing stays in the gate opening")
			from = to


func _advance_to_attack_phase(barracks: Barracks, phase: ArmyOrders.AttackPhase) -> void:
	for tick: int in 600:
		if barracks.orders.attack_phase == phase:
			break
		barracks.advance(0.04)
	assert_eq(barracks.orders.attack_phase, phase)


func _run_march(barracks: Barracks) -> void:
	for tick: int in 600:
		barracks.advance(0.04)


func test_larger_roster_finds_distinct_perimeter_posts_around_rocks() -> void:
	var recipe: BuildingRecipe = town.catalog.find(BuildingRecipe.BARRACKS)
	town.sim.deposit_planks_at_hub(recipe.plank_cost)
	town.sim.deposit_slabs_at_hub(recipe.slab_cost)
	assert_eq(town.try_place_building(recipe, PLOT, 0.0), Town.PlaceStatus.PLACED)
	var site: ConstructionSite = town.sites[0]
	var barracks: Barracks = site.model as Barracks
	barracks.army_cap = 24
	site.record.add_work(recipe.total_work_seconds())
	barracks.set_physics_process(false)
	town.sim.add_gold(1200)
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.SWORD, 24)
	for index: int in 24:
		assert_eq(barracks.roster.recruit(ArmyRoster.Kind.FOOT), "")
	barracks.orders.issue(ArmyOrders.Order.DEFEND_PERIMETER)
	_run_march(barracks)
	var guard_posts: Array[Vector3] = []
	for soldier: SoldierView in barracks.get_node("Units").get_children():
		assert_true(soldier.agent.has_arrived())
		var radial_distance: float = soldier.global_position.distance_to(town.perimeter.global_position)
		assert_gt(radial_distance, town.perimeter.inner_radius - 1.0)
		assert_true(town.perimeter.is_inside_perimeter(soldier.global_position))
		assert_does_not_have(guard_posts, soldier.global_position)
		guard_posts.append(soldier.global_position)

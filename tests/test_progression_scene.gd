extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const YARD: Vector3 = Vector3(-0.8, 2.2, -14.8)
const MASON: Vector3 = Vector3(9.0, 2.2, 6.0)
const REFINERY: Vector3 = Vector3(-10.0, 2.2, 6.5)
const ARTISAN: Vector3 = Vector3(-9.0, 2.2, -6.0)
const SLABS_REQUIRED: int = TownProgress.STAGES[TownProgress.Stage.IRON]["slabs"]
const INGOTS_REQUIRED: int = TownProgress.STAGES[TownProgress.Stage.CRAFTS]["ingots"]
const FULL_DAYS_REQUIRED: int = TownProgress.STAGES[TownProgress.Stage.DEFENCE]["days_since_trade"]

var main: Node3D
var town: Town
var player: Player
var clock: DayClock
var build_board: BuildBoard
var stock_board: StockBoard
var bank: BankOfLumbria
var caravan: CaravanBoard
var raids: RaidController
var dummy: TrainingDummy
var ore: MineableRock
var toast: Label


func test_fresh_main_keeps_later_recipes_and_controls_locked_even_with_stock() -> void:
	_load_main()
	town.sim.deposit_planks_at_hub(100)
	town.sim.deposit_slabs_at_hub(100)
	town.sim.deposit_iron_at_hub(1)
	town.sim.add_gold(5)
	var available: Array[StringName] = []
	for plaque: BuildBoardControl in build_board.controls():
		if plaque.recipe == null:
			continue
		if town.build_status(plaque.recipe) == Town.BuildStatus.AVAILABLE:
			available.append(plaque.recipe.id)
		else:
			assert_string_contains((plaque.get_node("Status") as Label3D).text, "Locked")
			assert_false((plaque.get_node("Cost") as Label3D).visible)
	assert_eq(available, [BuildingRecipe.LUMBER_YARD])

	var mason: BuildBoardControl = build_board.control_for(BuildingRecipe.MASONHOUSE)
	assert_string_contains(mason.prompt_text(player), "Build a Lumber yard first")
	mason.interact(player)
	assert_false(town.placer.is_active())
	assert_eq(town.begin_placement(mason.recipe), Town.BuildStatus.LOCKED)
	assert_eq(town.placement_problem(mason.recipe, MASON, 0.0), "Build a Lumber yard first")
	assert_eq(town.try_place_building(mason.recipe, MASON, 0.0), Town.PlaceStatus.NOT_ALLOWED)
	assert_eq(town.sim.hub_planks, 100)
	assert_true(town.sites.is_empty())

	for readout: String in ["Masonry", "Iron", "Tools", "Weapons", "Gold"]:
		assert_false(_readout(readout).visible, readout)
	assert_false(_console("WithdrawPlank").can_interact(player))
	assert_false(_console("WithdrawIngot").can_interact(player))
	assert_false(_console("ToolsIssueButton").can_interact(player))
	assert_false(_console("TaxPot").can_interact(player))
	assert_false(bank.counter.can_interact(player))
	assert_false(caravan.visible)
	assert_false(caravan.send_lever.can_interact(player))
	assert_false(dummy.visible)
	assert_eq(ore.prompt_text(player), "")
	ore.interact(player)
	ore.interact_held(player, 1.0)
	assert_eq(ore.strikes_done, 0)
	town.sim.advance(20.0)
	assert_eq(town.sim.tax_pot, 0)


func test_finishing_the_lumber_yard_reveals_masonry_with_feedback() -> void:
	_load_main()
	town.sim.deposit_planks_at_hub(BuildingRecipe.MASONHOUSE_PLANKS)
	var yard: BuildBoardControl = build_board.control_for(BuildingRecipe.LUMBER_YARD)
	var mason: BuildBoardControl = build_board.control_for(BuildingRecipe.MASONHOUSE)
	assert_eq(town.try_place_building(yard.recipe, YARD, 0.0), Town.PlaceStatus.PLACED)
	assert_eq(town.progress.stage, TownProgress.Stage.SETTLEMENT)
	assert_false(toast.visible)
	var site: ConstructionSite = town.sites[0]
	for index: int in yard.recipe.log_cost:
		assert_true(site.record.deliver_log())
	var initial_height: float = mason.position.y
	site.record.add_work(yard.recipe.total_work_seconds())
	assert_eq(town.progress.stage, TownProgress.Stage.WORKSHOP)
	assert_eq(town.build_status(mason.recipe), Town.BuildStatus.AVAILABLE)
	assert_eq((mason.get_node("Status") as Label3D).text, "Ready")
	assert_true(_readout("Masonry").visible)
	assert_false(_readout("Iron").visible)
	assert_true(_console("WithdrawPlank").can_interact(player))
	assert_true(toast.visible)
	assert_eq(toast.text, "New: Masonhouse")
	assert_true((main.get_node("Hud/UnlockJingle") as AudioStreamPlayer).playing)
	await wait_seconds(0.10)
	assert_gt(mason.position.y, initial_height)
	assert_almost_eq(toast.get_global_rect().get_center(), main.get_viewport().get_visible_rect().get_center(),
		Vector2.ONE)


func test_iron_crafts_and_trade_reveal_their_own_controls() -> void:
	_load_main()
	_finish_yard_and_masonry()
	var chute: DepositChute = _console("Chute") as DepositChute
	town.sim.deposit_slabs_at_hub(SLABS_REQUIRED - 1)
	assert_eq(town.progress.stage, TownProgress.Stage.WORKSHOP)
	assert_false(ore.can_interact(player))
	var refinery: BuildingRecipe = town.catalog.find(BuildingRecipe.REFINERY)
	assert_eq(town.build_status(refinery), Town.BuildStatus.LOCKED)
	player.pick_up_slab()
	chute.interact(player)
	assert_eq(town.progress.stage, TownProgress.Stage.IRON)
	assert_true(ore.can_interact(player))
	assert_string_contains(ore.prompt_text(player), "Mine")
	assert_true(_readout("Iron").visible)
	assert_false(_readout("Tools").visible)
	assert_false(_readout("Weapons").visible)
	assert_true(_console("WithdrawIngot").can_interact(player))
	town.sim.deposit_planks_at_hub(refinery.plank_cost)
	town.sim.deposit_slabs_at_hub(refinery.slab_cost - town.sim.hub_slabs)
	var slabs_before: int = town.sim.hub_slabs
	assert_eq(town.try_place_building(refinery, REFINERY, 0.0), Town.PlaceStatus.PLACED)
	assert_eq(town.sim.hub_slabs, slabs_before - refinery.slab_cost)
	assert_eq(town.progress.stage, TownProgress.Stage.IRON)
	town.sites[0].record.add_work(refinery.total_work_seconds())
	assert_eq(town.progress.stage, TownProgress.Stage.IRON)

	town.sim.deposit_iron_at_hub(INGOTS_REQUIRED - 1)
	assert_eq(town.progress.stage, TownProgress.Stage.IRON)
	player.pick_up_ingot()
	chute.interact(player)
	assert_eq(town.progress.stage, TownProgress.Stage.CRAFTS)
	assert_true(_readout("Tools").visible)
	assert_true(_readout("Weapons").visible)
	assert_true(_console("ToolsIssueButton").can_interact(player))
	assert_false(bank.is_open())
	assert_false(caravan.visible)
	town.spawn_finished_building(BuildingRecipe.ARTISAN, ARTISAN)
	assert_eq(town.progress.stage, TownProgress.Stage.TRADE)
	assert_true(bank.is_open(), "Trade opens the bank even on day one")
	assert_true(bank.counter.can_interact(player))
	assert_true(caravan.visible)
	assert_true(caravan.send_lever.can_interact(player))
	assert_true(_readout("Gold").visible)
	assert_true(_console("TaxPot").can_interact(player))
	town.sim.advance(20.0)
	assert_gt(town.sim.tax_pot, 0)
	assert_eq(town.build_status(town.catalog.find(BuildingRecipe.BARRACKS)), Town.BuildStatus.LOCKED)


func test_day_three_cannot_start_a_raid_in_settlement() -> void:
	_load_main()
	watch_signals(raids.director)
	clock.advance(2.9 * clock.day_length)
	raids.advance(0.0, clock)
	assert_eq(clock.current_day, 3)
	assert_eq(town.progress.stage, TownProgress.Stage.SETTLEMENT)
	assert_false(bank.is_open())
	assert_false((raids.get_node("RaidBeacon") as RaidBeacon).visible)
	assert_false(raids.warning_active)
	assert_eq(raids.remaining, 0)
	assert_eq(raids.director.raid_second, 0.0)
	assert_signal_not_emitted(raids.director, "warning_started")
	assert_signal_not_emitted(raids.director, "raid_started")


func test_late_defence_unlock_starts_a_fresh_raid_schedule() -> void:
	_load_main()
	watch_signals(raids.director)
	clock.advance(4.5 * clock.day_length)
	_finish_yard_and_masonry()
	town.sim.deposit_slabs_at_hub(SLABS_REQUIRED)
	town.sim.deposit_iron_at_hub(INGOTS_REQUIRED)
	town.spawn_finished_building(BuildingRecipe.ARTISAN, ARTISAN)
	var defence_day: int = clock.current_day + FULL_DAYS_REQUIRED
	clock.advance((FULL_DAYS_REQUIRED - 0.001) * clock.day_length)
	raids.advance(0.0, clock)
	assert_eq(town.progress.stage, TownProgress.Stage.TRADE)
	assert_false(dummy.visible)
	assert_signal_not_emitted(raids.director, "warning_started")

	clock.advance(0.001 * clock.day_length)
	raids.advance(0.0, clock)
	assert_eq(town.progress.stage, TownProgress.Stage.DEFENCE)
	assert_true(dummy.visible)
	assert_eq(clock.current_day, defence_day)
	assert_signal_not_emitted(raids.director, "raid_started")
	var elapsed: float = clock.day_time * clock.day_length
	assert_gte(raids.director.raid_second, elapsed + RaidDirector.WARNING_SECONDS - 0.001)
	clock.advance(raids.director.raid_second - elapsed + 0.01)
	raids.advance(0.0, clock)
	assert_signal_emitted_with_parameters(raids.director, "warning_started", [defence_day])
	assert_signal_emit_count(raids.director, "raid_started", 1)
	assert_gt(raids.remaining, 0)


func test_unlock_all_restores_free_access_and_the_original_day_schedule() -> void:
	_load_main()
	town.progress.unlock_all()
	town.sim.deposit_planks_at_hub(100)
	town.sim.deposit_slabs_at_hub(100)
	for recipe: BuildingRecipe in town.catalog.recipes:
		assert_eq(town.build_status(recipe), Town.BuildStatus.AVAILABLE)
	assert_true(dummy.visible)
	assert_true(caravan.visible)
	assert_true(ore.can_interact(player))
	assert_false(toast.visible)
	assert_false(bank.is_open())
	clock.advance(clock.day_length)
	assert_true(bank.is_open())
	clock.advance(1.9 * clock.day_length)
	raids.advance(0.0, clock)
	assert_eq(raids.remaining, 2)


func test_main_export_flag_uses_the_same_bypass_at_startup() -> void:
	_load_main(true)
	assert_eq(town.progress.stage, TownProgress.Stage.DEFENCE)
	assert_true(town.progress.fully_unlocked)
	assert_true(caravan.visible)
	assert_true(_console("WithdrawIngot").can_interact(player))
	assert_false(toast.visible)


func _load_main(bypass: bool = false) -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	if bypass:
		main.set("start_fully_unlocked", true)
	add_child_autofree(main)
	main.set_physics_process(false)
	town = main.get_node("Town") as Town
	player = main.get_node("Player") as Player
	town.set_physics_process(false)
	player.set_physics_process(false)
	clock = main.get_node("DayClock") as DayClock
	build_board = town.get_node("BuildBoard") as BuildBoard
	stock_board = _console("StockBoard") as StockBoard
	bank = main.get_node("BankPlaza/BankOfLumbria") as BankOfLumbria
	caravan = town.get_node("CaravanBoard") as CaravanBoard
	raids = main.get_node("Raids") as RaidController
	raids.director.set_seed(1980)
	dummy = town.get_node("TrainingDummy") as TrainingDummy
	toast = main.get_node("Hud/UnlockToast") as Label
	for child: Node in main.get_children():
		if child is MineableRock and not (child as MineableRock).yields_stone():
			ore = child as MineableRock
			break


func _console(child_name: String) -> StaticBody3D:
	return town.hall.get_node("Console/" + child_name) as StaticBody3D


func _readout(child_name: String) -> Label3D:
	return stock_board.get_node(child_name) as Label3D


func _finish_yard_and_masonry() -> void:
	town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, YARD)
	town.spawn_finished_building(BuildingRecipe.MASONHOUSE, MASON)

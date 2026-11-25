extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const PLOT: Vector3 = Vector3(-9.0, 2.2, -6.0)
const YARD: Vector3 = Vector3(-0.8, 2.2, -14.8)

var main: Node3D
var town: Town
var player: Player


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	town.progress.unlock_all()
	player = main.get_node("Player") as Player
	player.set_physics_process(false)
	town.set_physics_process(false)
	town.get_node("Lumberjack").set_physics_process(false)


func test_board_builds_the_workshop_with_shared_construction() -> void:
	assert_null(town.get_node_or_null("ArtisanWorkshop"))
	town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, YARD)
	town.spawn_finished_building(BuildingRecipe.MASONHOUSE, Vector3(9.0, 2.2, 6.0))
	town.spawn_finished_building(BuildingRecipe.REFINERY, Vector3(-10.0, 2.2, 6.5))
	var board: BuildBoard = town.get_node("BuildBoard") as BuildBoard
	var control: BuildBoardControl = board.control_for(BuildingRecipe.ARTISAN)
	var recipe: BuildingRecipe = control.recipe
	assert_eq(recipe.cost_text(), "10 planks + 6 slabs")
	town.sim.deposit_planks_at_hub(10)
	town.sim.deposit_slabs_at_hub(5)
	assert_eq(town.try_place_building(recipe, PLOT, 0.0), Town.PlaceStatus.NOT_ALLOWED)
	town.sim.deposit_slabs_at_hub(1)
	control.interact(player)
	assert_true(town.placer.is_active())
	town.placer.set_pose(Vector3(0.0, 2.2, 10.0), 0.0)
	assert_eq(town.placer.confirm(), Town.PlaceStatus.BLOCKED)
	assert_eq(town.sim.hub_planks, 10)
	assert_eq(town.sim.hub_slabs, 6)
	town.placer.set_pose(PLOT, 0.0)
	assert_eq(town.placer.confirm(), Town.PlaceStatus.PLACED)
	assert_eq(town.sim.hub_planks, 0)
	assert_eq(town.sim.hub_slabs, 0)
	var site: ConstructionSite = town.sites[0]
	var workshop: ArtisanWorkshop = site.model as ArtisanWorkshop
	assert_false(workshop.bench.can_interact(player))
	assert_eq(workshop.collision_layer, 0)
	site.record.add_work(recipe.foundation_seconds)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FRAME)
	site.record.add_work(recipe.frame_seconds)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.RISING)
	assert_false(workshop.bench.can_interact(player))
	site.record.add_work(recipe.rise_seconds)
	assert_eq(workshop.get_parent(), town)
	assert_eq(workshop.global_position, PLOT)
	assert_eq(workshop.collision_layer, CarryItem.WORLD_LAYER)
	assert_true(workshop.bench.can_interact(player))
	assert_not_null(workshop.artisan_worker_slot)
	assert_true(town.sites.is_empty())
	assert_eq(town.built_count(BuildingRecipe.ARTISAN), 1)
	assert_eq(town.build_status(recipe), Town.BuildStatus.ALREADY_BUILT)
	assert_false(workshop.worker_detour(PLOT + Vector3.LEFT * 4.0,
		PLOT + Vector3.RIGHT * 4.0).is_empty())


func test_tool_batch_uses_physical_planks_and_ingot_then_unlocks_tools_at_chute() -> void:
	var workshop: ArtisanWorkshop = town.spawn_finished_building(BuildingRecipe.ARTISAN, PLOT) as ArtisanWorkshop
	var bench: ArtisanBench = workshop.bench
	var yard: Lumberhouse = town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, YARD) as Lumberhouse
	var refinery: Refinery = town.spawn_finished_building(BuildingRecipe.REFINERY,
		Vector3(-10.0, 2.2, 6.5)) as Refinery
	var console: Node3D = town.hall.get_node("Console") as Node3D
	var chute: DepositChute = console.get_node("Chute") as DepositChute
	var plank_readout: Label3D = console.get_node("StockBoard/Planks") as Label3D
	var tool_readout: Label3D = console.get_node("StockBoard/Tools") as Label3D
	var take_plank: HubWithdrawButton = console.get_node("WithdrawPlank") as HubWithdrawButton
	var take_ingot: HubWithdrawButton = console.get_node("WithdrawIngot") as HubWithdrawButton

	assert_eq(plank_readout.modulate, StockBoard.LOCKED_COLOR)
	assert_eq(tool_readout.modulate, StockBoard.LOCKED_COLOR)
	town.sim.add_yard_planks(4)
	yard.plank_rack.interact(player)
	assert_eq(town.sim.hub_planks, 0)
	chute.interact(player)
	assert_eq(plank_readout.text, "Planks 1")
	assert_eq(plank_readout.modulate, StockBoard.READOUT_COLOR)

	player.pick_up_log()
	assert_string_contains(bench.prompt_text(player), "needs planks and iron ingots")
	bench.interact(player)
	assert_eq(player.drop_log(), 1)
	player.pick_up_stone()
	bench.interact(player)
	assert_eq(player.drop_stone(), 1)
	player.pick_up_iron_ore()
	bench.interact(player)
	assert_eq(player.carried, Player.Carried.IRON_ORE)
	refinery.hopper.interact(player)
	refinery.lever.interact(player)
	town.sim.refinery.advance(refinery.smelt_seconds)
	var ingot: IronPickup = refinery.bench_output.get_child(0) as IronPickup
	ingot.interact(player)
	chute.interact(player)
	assert_eq(town.sim.hub_iron, 1)

	yard.plank_rack.interact(player)
	chute.interact(player)
	take_plank.interact(player)
	assert_eq(player.carried_planks, 1)
	assert_eq(plank_readout.text, "Planks 0")
	assert_eq(plank_readout.modulate, StockBoard.READOUT_COLOR)
	take_ingot.interact(player)
	assert_eq(town.sim.hub_iron, 1, "Withdraw requires empty hands")
	bench.interact(player)
	yard.plank_rack.interact(player)
	bench.interact(player)
	yard.plank_rack.interact(player)
	bench.interact(player)
	assert_eq(player.carried_planks, 1, "The bench refuses an extra plank")
	yard.plank_rack.interact(player)

	bench.interact(player)
	assert_eq(bench.output.get_child_count(), 0)
	take_ingot.interact(player)
	assert_eq(player.carried, Player.Carried.INGOT)
	assert_eq(town.sim.hub_iron, 0)
	bench.interact(player)
	assert_eq(bench.prompt_text(player), "[Click / E] Work the saw (0/3)")
	town.sim.deposit_planks_at_hub(3)
	town.sim.deposit_iron_at_hub(2)
	town.sim.stock.add_wood(4)
	for stroke: int in range(1, bench.strokes_per_tool):
		bench.interact(player)
		assert_eq(bench.output.get_child_count(), 0)
		assert_eq(bench.prompt_text(player), "[Click / E] Work the saw (%d/3)" % stroke)
	bench.interact(player)
	bench.interact(player)
	assert_eq(bench.output.get_child_count(), 1)
	assert_eq(bench.prompt_text(player), "Pick up the tool from the tray")
	assert_false(town.sim.board_snapshot().tools.unlocked)
	assert_eq(town.sim.hub_tools, 0)
	assert_eq(town.sim.hub_planks, 3, "Crafting uses the pieces on the bench")
	assert_eq(town.sim.hub_iron, 2)
	assert_eq(town.sim.stock.wood, 4)
	assert_eq(town.sim.pile_wood, 0)

	var tool: ToolPickup = bench.output.get_child(0) as ToolPickup
	assert_eq(tool.collision_layer, CarryItem.LAYER)
	assert_eq(tool.collision_mask, 0)
	tool.interact(player)
	tool.interact(player)
	assert_eq(player.carried, Player.Carried.TOOL)
	assert_eq(player.carried_count, 1)
	assert_eq(chute.prompt_text(player), "[Click / E] Deposit tool")
	assert_eq(town.sim.hub_tools, 0)
	chute.interact(player)
	assert_false(player.is_carrying())
	assert_eq(town.sim.hub_tools, 1)
	assert_eq(tool_readout.text, "Tools 1")
	assert_eq(tool_readout.modulate, StockBoard.READOUT_COLOR)
	assert_eq(town.sim.hub_iron, 2)
	assert_eq(town.sim.hub_planks, 3)
	assert_eq(town.sim.stock.wood, 4)


func test_tools_issued_stamp_spends_once_and_stays_down() -> void:
	var button: ToolsIssueButton = town.hall.get_node("Console/ToolsIssueButton") as ToolsIssueButton
	var cap: MeshInstance3D = button.get_node("Cap") as MeshInstance3D
	var raised: float = cap.position.z
	assert_eq(button.tool_cost, 2)
	town.sim.deposit_tools_at_hub(1)
	assert_string_contains(button.prompt_text(player), "needs 2 tools")
	button.interact(player)
	assert_false(town.sim.tools_issued)
	assert_eq(town.sim.hub_tools, 1)
	assert_eq(cap.position.z, raised)

	town.sim.deposit_tools_at_hub(1)
	button.interact(player)
	assert_true(town.sim.tools_issued)
	assert_eq(town.sim.hub_tools, 0)
	assert_true(town.sim.board_snapshot().tools.unlocked)
	assert_lt(cap.position.z, raised)
	assert_string_contains(button.prompt_text(player), "already issued")
	town.sim.deposit_tools_at_hub(2)
	button.interact(player)
	assert_eq(town.sim.hub_tools, 2)


func test_workbench_and_hall_controls_are_reachable_by_the_camera_ray() -> void:
	var workshop: ArtisanWorkshop = town.spawn_finished_building(BuildingRecipe.ARTISAN, PLOT) as ArtisanWorkshop
	var camera: Camera3D = Camera3D.new()
	main.add_child(camera)
	await wait_physics_frames(2)
	var targets: Array[Node3D] = [
		workshop.bench,
		town.hall.get_node("Console/WithdrawPlank") as Node3D,
		town.hall.get_node("Console/WithdrawIngot") as Node3D,
		town.hall.get_node("Console/ToolsIssueButton") as Node3D,
	]
	for target: Node3D in targets:
		_aim_at(camera, target.global_position + Vector3.BACK * 0.08)
		assert_eq(player.interactor.ray_target, target)

	var bench: ArtisanBench = workshop.bench
	for plank: int in bench.planks_per_tool:
		player.pick_up_plank()
		bench.interact(player)
	player.pick_up_ingot()
	bench.interact(player)
	_aim_at(camera, bench.global_position + Vector3.BACK * 0.08)
	assert_eq(player.interactor.ray_target, bench)
	player.try_use()
	assert_eq(bench.prompt_text(player), "[Click / E] Work the saw (1/3)")
	for remaining: int in range(1, bench.strokes_per_tool):
		player.try_interact()
	assert_eq(bench.output.get_child_count(), 1)
	await wait_physics_frames(2)

	var pickup: ToolPickup = bench.output.get_child(0) as ToolPickup
	_aim_at(camera, pickup.global_position + Vector3.UP * 0.085)
	assert_eq(player.interactor.ray_target, pickup)
	player.try_interact()
	assert_eq(player.carried, Player.Carried.TOOL)


func test_dropped_tool_can_be_picked_up_again() -> void:
	player.pick_up_tool()
	player.global_position = Vector3(0.0, 2.25, 6.0)
	await wait_physics_frames(2)
	player.interactor.ray_target = null
	player.try_use()
	assert_false(player.is_carrying())
	var pickup: ToolPickup
	for child: Node in main.get_children():
		if child is ToolPickup:
			pickup = child as ToolPickup
	assert_not_null(pickup)
	if pickup != null:
		pickup.interact(player)
	assert_eq(player.carried, Player.Carried.TOOL)
	assert_eq(town.sim.hub_tools, 0)


func _aim_at(camera: Camera3D, point: Vector3) -> void:
	player.global_position = Vector3(point.x, PLOT.y, point.z + 1.5)
	camera.global_position = player.global_position + Vector3(0.0, 2.8, 2.7)
	camera.look_at(point)
	player.interactor.update_target(player, camera)

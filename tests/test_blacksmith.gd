extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const REFINERY_PLOT: Vector3 = Vector3(-10.0, 2.2, 6.5)
const FORGE_PLOT: Vector3 = Vector3(-6.0, 2.2, 11.2)
const FORGE_YAW: float = PI * 0.5
const YARD_PLOT: Vector3 = Vector3(-0.8, 2.2, -14.8)

var main: Node3D
var town: Town
var player: Player
var chute: DepositChute


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	town.progress.unlock_all()
	player = main.get_node("Player") as Player
	chute = town.hall.get_node("Console/Chute") as DepositChute
	player.set_physics_process(false)
	town.set_physics_process(false)
	town.get_node("Lumberjack").set_physics_process(false)


func test_board_builds_the_blacksmith_near_the_refinery() -> void:
	assert_null(town.get_node_or_null("Blacksmith"))
	town.spawn_finished_building(BuildingRecipe.REFINERY, REFINERY_PLOT)
	town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, YARD_PLOT)
	town.spawn_finished_building(BuildingRecipe.MASONHOUSE, Vector3(9.0, 2.2, 6.0))
	town.spawn_finished_building(BuildingRecipe.ARTISAN, Vector3(-9.0, 2.2, -6.0))
	var board: BuildBoard = town.get_node("BuildBoard") as BuildBoard
	var control: BuildBoardControl = board.control_for(BuildingRecipe.BLACKSMITH)
	var recipe: BuildingRecipe = control.recipe
	assert_eq(recipe.cost_text(), "12 planks + 8 slabs")
	town.sim.deposit_planks_at_hub(12)
	town.sim.deposit_slabs_at_hub(7)
	assert_eq(town.try_place_building(recipe, FORGE_PLOT, FORGE_YAW), Town.PlaceStatus.NOT_ALLOWED)
	assert_eq(town.sim.hub_planks, 12)
	town.sim.deposit_slabs_at_hub(1)

	control.interact(player)
	assert_true(town.placer.is_active())
	town.placer.set_pose(REFINERY_PLOT, FORGE_YAW)
	assert_eq(town.placer.confirm(), Town.PlaceStatus.BLOCKED)
	assert_eq(town.sim.hub_planks, 12)
	assert_eq(town.sim.hub_slabs, 8)
	town.placer.set_pose(FORGE_PLOT, FORGE_YAW)
	assert_eq(town.placer.confirm(), Town.PlaceStatus.PLACED)
	assert_eq(town.sim.hub_planks, 0)
	assert_eq(town.sim.hub_slabs, 0)

	var site: ConstructionSite = town.sites[0]
	var forge: Blacksmith = site.model as Blacksmith
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FOUNDATION)
	assert_eq(forge.collision_layer, 0)
	assert_false(forge.bellows.can_interact(player))
	site.record.add_work(recipe.foundation_seconds)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FRAME)
	site.record.add_work(recipe.frame_seconds)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.RISING)
	assert_false(forge.cradle.can_interact(player))
	site.record.add_work(recipe.rise_seconds)
	assert_eq(forge.get_parent(), town)
	assert_eq(forge.global_position, FORGE_PLOT)
	assert_eq(forge.collision_layer, CarryItem.WORLD_LAYER)
	assert_true(forge.anvil.can_interact(player))
	assert_not_null(forge.blacksmith_worker_slot)
	assert_false(forge.worker_detour(FORGE_PLOT + Vector3.LEFT * 4.0,
		FORGE_PLOT + Vector3.RIGHT * 4.0).is_empty())
	assert_true(town.sites.is_empty())
	assert_eq(town.build_status(recipe), Town.BuildStatus.ALREADY_BUILT)


func test_refinery_ingot_makes_one_crate_and_chute_unlocks_swords() -> void:
	var forge: Blacksmith = _forge()
	var refinery: Refinery = town.spawn_finished_building(BuildingRecipe.REFINERY, REFINERY_PLOT) as Refinery
	var weapons: Label3D = town.hall.get_node("Console/StockBoard/Weapons") as Label3D
	assert_eq(weapons.modulate, StockBoard.LOCKED_COLOR)
	town.sim.deposit_iron_at_hub(3)
	town.sim.deposit_planks_at_hub(1)
	player.pick_up_iron_ore()
	refinery.hopper.interact(player)
	refinery.lever.interact(player)
	town.sim.refinery.advance(refinery.smelt_seconds)
	var ingot: IronPickup = refinery.bench_output.get_child(0) as IronPickup
	ingot.interact(player)
	assert_eq(player.carried, Player.Carried.INGOT)
	forge.cradle.interact(player)
	assert_false(player.is_carrying())
	assert_true(forge.get_node("Cradle/Ingot").visible)
	assert_false(forge.hammer(), "Cold work cannot progress")
	forge.bellows.interact(player)
	_hammer_batch(forge)
	assert_eq(forge.output.get_child_count(), 1)

	var crate: WeaponCrate = forge.output.get_child(0) as WeaponCrate
	assert_eq(crate.kind, WeaponType.Kind.SWORD)
	assert_false(town.sim.try_spend_weapons(WeaponType.Kind.SWORD))
	assert_false(town.sim.board_snapshot().weapons.unlocked)
	player.pick_up_ingot()
	assert_string_contains(forge.cradle.prompt_text(player), "Pick up the sword crate")
	forge.cradle.interact(player)
	crate.interact(player)
	assert_eq(player.drop_ingot(), 1, "A ready crate blocks the cradle and requires empty hands")

	assert_true(player.try_draw_sword())
	player.visual.sword.update(1.0)
	assert_true(player.is_sword_drawn)
	crate.interact(player)
	crate.interact(player)
	assert_eq(player.carried_count, 1)
	assert_eq(player.weapon_kind, WeaponType.Kind.SWORD)
	assert_eq(player.visual.sword.state, Sword.State.SHEATHED)
	assert_false(town.sim.try_spend_weapons(WeaponType.Kind.SWORD))
	assert_eq(chute.prompt_text(player), "[Click / E] Deposit sword crate")
	chute.interact(player)
	chute.interact(player)
	assert_false(player.is_carrying())
	assert_true(town.sim.board_snapshot().weapons.unlocked)
	assert_eq(weapons.text, "Swords 1   Bows 0")
	assert_eq(weapons.modulate, StockBoard.READOUT_COLOR)
	assert_eq(town.sim.hub_iron, 3, "The forge uses the physical refinery ingot")
	assert_eq(town.sim.hub_planks, 0, "Only the refinery spent fuel")
	assert_eq(town.sim.pile_wood, 0)
	assert_eq(town.sim.stock.wood, 0)
	assert_eq(town.sim.hub_tools, 0)


func test_wrong_input_and_missed_beats_preserve_the_loaded_ingot() -> void:
	var forge: Blacksmith = _forge()
	player.pick_up_iron_ore()
	assert_string_contains(forge.cradle.prompt_text(player), "needs 1 iron ingot")
	assert_false(forge.load_material(player))
	assert_eq(player.drop_iron_ore(), 1)
	assert_false(forge.pump_bellows(), "An empty forge cannot start")

	town.sim.deposit_iron_at_hub(2)
	var withdraw: HubWithdrawButton = town.hall.get_node("Console/WithdrawIngot") as HubWithdrawButton
	withdraw.interact(player)
	assert_eq(town.sim.hub_iron, 1)
	assert_true(forge.load_material(player))
	player.pick_up_ingot()
	assert_string_contains(forge.cradle.prompt_text(player), "Forge busy")
	assert_false(forge.load_material(player))
	assert_eq(player.drop_ingot(), 1)

	assert_true(forge.pump_bellows())
	assert_true(forge.hammer())
	assert_false(forge.hammer(), "A double tap is early")
	forge.advance(forge.beat_close_seconds + 0.1)
	assert_string_contains(forge.anvil.prompt_text(player), "Reset missed beat (1/3")
	assert_false(forge.hammer())
	assert_eq(forge.output.get_child_count(), 0)
	assert_true(forge.get_node("Cradle/Ingot").visible)
	forge.advance(30.0)
	assert_false(forge.hammer(), "Cold work keeps its existing strike")
	assert_string_contains(forge.anvil.prompt_text(player), "1/3")
	assert_true(forge.pump_bellows())
	assert_true(forge.hammer())
	forge.advance(_middle_of_beat(forge))
	assert_true(forge.hammer())
	assert_eq(forge.output.get_child_count(), 1, "The original ingot completes after recovery")
	assert_eq(town.sim.hub_iron, 1, "Stock was charged only at withdrawal")


func test_bow_uses_two_lumber_yard_planks_and_deposits_as_bow() -> void:
	var forge: Blacksmith = _forge()
	var yard: Lumberhouse = town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, YARD_PLOT) as Lumberhouse
	var withdraw: HubWithdrawButton = town.hall.get_node("Console/WithdrawPlank") as HubWithdrawButton
	assert_string_contains(forge.cradle.prompt_text(player), "2 planks for a bow")
	town.sim.add_yard_planks(2)
	yard.plank_rack.interact(player)
	chute.interact(player)
	withdraw.interact(player)
	assert_eq(town.sim.hub_planks, 0)
	forge.cradle.interact(player)
	assert_eq(forge.anvil.prompt_text(player), "Bow needs 1 more plank")
	assert_false(forge.pump_bellows())
	assert_false(forge.hammer())
	player.pick_up_ingot()
	assert_false(forge.load_material(player))
	assert_eq(player.drop_ingot(), 1)

	yard.plank_rack.interact(player)
	forge.cradle.interact(player)
	assert_eq(town.sim.yard_planks, 0)
	town.sim.deposit_planks_at_hub(4)
	town.sim.deposit_iron_at_hub(2)
	forge.bellows.interact(player)
	_hammer_batch(forge)
	var crate: WeaponCrate = forge.output.get_child(0) as WeaponCrate
	assert_eq(crate.kind, WeaponType.Kind.BOW)
	assert_false(town.sim.try_spend_weapons(WeaponType.Kind.BOW))
	crate.interact(player)

	var refinery: Refinery = town.spawn_finished_building(BuildingRecipe.REFINERY, REFINERY_PLOT) as Refinery
	var workshop: ArtisanWorkshop = town.spawn_finished_building(BuildingRecipe.ARTISAN,
		Vector3(-5.7, 2.2, -7.4)) as ArtisanWorkshop
	for target: Node in [yard, yard.plank_rack, refinery.hopper, workshop.bench]:
		assert_true(target.call("can_interact", player))
		target.call("interact", player)
		assert_eq(player.weapon_kind, WeaponType.Kind.BOW, "%s rejected the crate" % target.name)
	assert_eq(town.sim.refinery.ore, 0)
	assert_eq(town.sim.pile_wood, 0)
	assert_eq(town.sim.yard_planks, 0)
	assert_eq(chute.prompt_text(player), "[Click / E] Deposit bow crate")
	chute.interact(player)
	assert_eq(town.sim.board_snapshot().weapons.bows, 1)
	assert_eq(town.sim.board_snapshot().weapons.swords, 0)
	assert_eq(town.sim.hub_planks, 4)
	assert_eq(town.sim.hub_iron, 2)


func test_camera_ray_can_load_pump_hammer_and_collect_the_crate() -> void:
	var forge: Blacksmith = _forge()
	var camera: Camera3D = Camera3D.new()
	main.add_child(camera)
	await wait_physics_frames(2)
	player.pick_up_ingot()
	_aim_at(camera, forge, forge.cradle.global_position)
	assert_eq(player.interactor.ray_target, forge.cradle)
	player.try_use()
	assert_false(player.is_carrying())
	_aim_at(camera, forge, forge.bellows.global_position)
	assert_eq(player.interactor.ray_target, forge.bellows)
	player.try_interact()
	_aim_at(camera, forge, forge.anvil.global_position)
	assert_eq(player.interactor.ray_target, forge.anvil)
	for strike: int in forge.strikes_per_weapon:
		player.try_interact()
		forge.advance(_middle_of_beat(forge))
	assert_eq(forge.output.get_child_count(), 1)
	await wait_physics_frames(2)
	var crate: WeaponCrate = forge.output.get_child(0) as WeaponCrate
	_aim_at(camera, forge, crate.global_position + Vector3.UP * 0.13)
	assert_eq(player.interactor.ray_target, crate)
	player.try_interact()
	assert_eq(player.weapon_kind, WeaponType.Kind.SWORD)


func test_ground_drop_preserves_weapon_kind_and_can_be_reclaimed_once() -> void:
	player.pick_up_weapon(WeaponType.Kind.BOW)
	assert_false(player.pick_up_weapon(WeaponType.Kind.SWORD))
	assert_eq(player.current_prompt_text(), "[Click / E] Drop bow crate")
	player.global_position = Vector3(0.0, 2.25, 7.0)
	await wait_physics_frames(2)
	player.try_use()
	assert_false(player.is_carrying())
	var crate: WeaponCrate
	for child: Node in main.get_children():
		if child is WeaponCrate:
			crate = child as WeaponCrate
	assert_not_null(crate)
	if crate != null:
		assert_eq(crate.kind, WeaponType.Kind.BOW)
		crate.interact(player)
		crate.interact(player)
	assert_eq(player.weapon_kind, WeaponType.Kind.BOW)
	assert_eq(player.carried_count, 1)
	assert_eq(town.sim.board_snapshot().weapons.value, 0)


func _forge() -> Blacksmith:
	return town.spawn_finished_building(BuildingRecipe.BLACKSMITH, FORGE_PLOT, FORGE_YAW) as Blacksmith


func _hammer_batch(forge: Blacksmith) -> void:
	for strike: int in forge.strikes_per_weapon:
		assert_true(forge.hammer())
		forge.advance(_middle_of_beat(forge))


func _middle_of_beat(forge: Blacksmith) -> float:
	return (forge.beat_open_seconds + forge.beat_close_seconds) * 0.5


func _aim_at(camera: Camera3D, forge: Blacksmith, point: Vector3) -> void:
	var front: Vector3 = forge.global_basis.z
	player.global_position = Vector3(point.x, FORGE_PLOT.y, point.z) + front * 1.5
	camera.global_position = player.global_position + Vector3.UP * 2.8 + front * 2.7
	camera.look_at(point)
	player.interactor.update_target(player, camera)

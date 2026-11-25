extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")

var main: Node3D
var town: Town
var player: Player
var build_board: BuildBoard
var stock_board: StockBoard


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	town.progress.unlock_all()
	player = main.get_node("Player") as Player
	build_board = town.get_node("BuildBoard") as BuildBoard
	stock_board = town.hall.get_node("Console/StockBoard") as StockBoard
	town.set_physics_process(false)
	player.set_physics_process(false)


func test_every_build_plaque_fits_in_its_reachable_states() -> void:
	assert_eq(build_board.controls().size(), town.catalog.recipes.size() + 1)
	assert_eq(_label(build_board.cancel_control(), "Title").text, "CANCEL")
	_assert_build_labels_fit("starting board")
	for recipe: BuildingRecipe in town.catalog.recipes:
		var plaque: BuildBoardControl = build_board.control_for(recipe.id)
		assert_eq(_label(plaque, "Title").text, recipe.display_name)
		var cost: Label3D = _label(plaque, "Cost")
		if recipe.pays_with_logs():
			_assert_badge(plaque, "Ready", BuildBoardControl.MET_COLOR)
			assert_eq(cost.text, "Logs 0/%d at site" % recipe.log_cost)
		else:
			_assert_badge(plaque, "Need materials", BuildBoardControl.SHORT_COLOR)
			assert_eq(cost.text, "Planks 0/%d" % recipe.plank_cost)
		var finished_scene: PackedScene = recipe.scene
		recipe.scene = null
		build_board.refresh()
		_assert_badge(plaque, "Not available", BuildBoardControl.INACTIVE_COLOR)
		_assert_build_labels_fit("unavailable " + recipe.display_name)
		recipe.scene = finished_scene
		build_board.refresh()

	town.sim.deposit_planks_at_hub(100)
	town.sim.deposit_slabs_at_hub(100)
	_assert_build_labels_fit("all ready")
	for recipe: BuildingRecipe in town.catalog.recipes:
		var plaque: BuildBoardControl = build_board.control_for(recipe.id)
		_assert_badge(plaque, "Ready", BuildBoardControl.MET_COLOR)
		plaque.interact(player)
		assert_same(town.placer.recipe, recipe)
		_assert_badge(plaque, "Placing…", BuildBoardControl.PLACING_COLOR)
		_assert_build_labels_fit("placing " + recipe.display_name)
		plaque.set_locked("Build the prerequisite first")
		_assert_badge(plaque, "Locked · Build the prerequisite first", BuildBoardControl.LOCKED_COLOR)
		_assert_build_labels_fit("locked " + recipe.display_name)
		assert_false(town.placer.is_active(), "Locking the selected recipe clears its ghost")
		assert_true(plaque.can_interact(player), "The lock reason can still be read")
		assert_string_contains(plaque.prompt_text(player), "Build the prerequisite first")
		plaque.interact(player)
		assert_false(town.placer.is_active(), "A locked plaque cannot select a recipe")
		plaque.set_locked("")
		_assert_badge(plaque, "Ready", BuildBoardControl.MET_COLOR)


func test_build_costs_and_shortfall_use_only_spendable_hub_stock() -> void:
	var refinery: BuildBoardControl = build_board.control_for(BuildingRecipe.REFINERY)
	var planks: Label3D = _label(refinery, "Cost")
	var slabs: Label3D = _label(refinery, "SecondCost")
	town.sim.add_pile_wood(40)
	town.sim.add_yard_planks(40)
	town.sim.add_mason_output(30)
	town.sim.deposit_planks_at_hub(4)
	town.sim.deposit_slabs_at_hub(7)
	assert_eq(planks.text, "Planks 4/12")
	assert_eq(slabs.text, "Slabs 7/8")
	assert_eq(planks.modulate, BuildBoardControl.SHORT_COLOR)
	assert_eq(slabs.modulate, BuildBoardControl.SHORT_COLOR)
	assert_eq(refinery.prompt_text(player), "Refinery: need 8 more planks and 1 more slab")

	town.sim.deposit_slabs_at_hub(1)
	assert_eq(slabs.text, "Slabs 8/8")
	assert_eq(slabs.modulate, BuildBoardControl.MET_COLOR)
	assert_eq(refinery.prompt_text(player), "Refinery: need 8 more planks")
	assert_eq(town.build_status(refinery.recipe), Town.BuildStatus.CANNOT_AFFORD)
	town.sim.deposit_planks_at_hub(8)
	assert_eq(planks.text, "Planks 12/12")
	assert_eq(planks.modulate, BuildBoardControl.MET_COLOR)
	assert_eq(town.build_status(refinery.recipe), Town.BuildStatus.AVAILABLE)
	_assert_badge(refinery, "Ready", BuildBoardControl.MET_COLOR)


func test_catalog_growth_reflows_plaques_and_keeps_lock_reasons() -> void:
	var locked: BuildBoardControl = build_board.control_for(BuildingRecipe.REFINERY)
	locked.set_locked("Finish the research project at the town hall before building a refinery")
	var extra: BuildingRecipe = BuildingRecipe.material_recipe(
		&"extra", "A new building with a long catalog name", 234, 567, locked.recipe.scene
	)
	var first_row: float = (build_board.get_node("Controls") as Node3D).position.y
	town.catalog.register(extra)
	town.catalog.register(BuildingRecipe.material_recipe(&"later", "Later", 0, 0))
	assert_gt((build_board.get_node("Controls") as Node3D).position.y, first_row)
	assert_same(build_board.control_for(locked.recipe.id), locked)
	assert_string_contains(locked.prompt_text(player), "Finish the research project")
	var plaque: BuildBoardControl = build_board.control_for(extra.id)
	assert_same(plaque.recipe, extra)
	assert_eq(build_board.controls()[-1], build_board.cancel_control())
	_assert_badge(build_board.control_for(&"later"), "Not available", BuildBoardControl.INACTIVE_COLOR)
	town.sim.deposit_planks_at_hub(123456)
	town.sim.deposit_slabs_at_hub(987654)
	_assert_build_labels_fit("expanded catalog")
	extra = BuildingRecipe.material_recipe(&"extra", "Renamed building", 0, 5, locked.recipe.scene)
	town.catalog.register(extra)
	assert_same(build_board.control_for(extra.id), plaque)
	assert_eq(_label(plaque, "Title").text, "Renamed building")
	assert_eq(_label(plaque, "Cost").text, "Slabs 987654/5")
	_assert_build_labels_fit("replaced recipe")


func test_plaques_can_be_aimed_at_from_in_front_of_the_expanded_board() -> void:
	town.catalog.register(BuildingRecipe.material_recipe(&"later", "Later", 1, 2))
	town.begin_placement(town.catalog.find(BuildingRecipe.LUMBER_YARD))
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	await wait_physics_frames(2)
	for plaque: BuildBoardControl in build_board.controls():
		var target: Vector3 = plaque.global_position
		player.global_position = Vector3(target.x, build_board.global_position.y, target.z + 1.0)
		camera.look_at_from_position(target + Vector3(0.0, 1.3, 6.0), target)
		player.interactor.update_target(player, camera)
		assert_same(player.interactor.ray_target, plaque, "%s is in reach" % plaque.name)


func test_build_board_keeps_its_construction_and_built_states() -> void:
	var yard: BuildBoardControl = build_board.control_for(BuildingRecipe.LUMBER_YARD)
	var refinery: BuildBoardControl = build_board.control_for(BuildingRecipe.REFINERY)
	var yard_spot: Vector3 = Vector3(-0.8, 2.2, -14.8)
	assert_eq(town.try_place_building(yard.recipe, yard_spot, 0.0), Town.PlaceStatus.PLACED)
	_assert_badge(yard, "Site underway", BuildBoardControl.INACTIVE_COLOR)
	_assert_badge(refinery, "Finish current site", BuildBoardControl.INACTIVE_COLOR)
	_assert_build_labels_fit("site underway")
	var site: ConstructionSite = town.sites[0]
	assert_true(site.record.deliver_log())
	assert_eq(_label(yard, "Cost").text, "Logs 1/%d at site" % yard.recipe.log_cost)
	for log_index: int in yard.recipe.log_cost - 1:
		site.record.deliver_log()
	site.record.add_work(yard.recipe.total_work_seconds())
	_assert_badge(yard, "Already built", BuildBoardControl.INACTIVE_COLOR)
	assert_eq(_label(yard, "Cost").text, "Logs %d/%d at site" % [yard.recipe.log_cost, yard.recipe.log_cost])
	_assert_build_labels_fit("already built")


func test_stock_sections_appear_on_first_use_and_stay_after_spending() -> void:
	_assert_stock_section("Town", "Totals", true)
	_assert_stock_section("Wood", "Planks", false)
	_assert_stock_section("Stone", "Masonry", false)
	_assert_stock_section("IronAndTools", "Iron", false)
	var gold: Label3D = _label(stock_board, "Gold")
	assert_false(gold.visible)
	town.sim.add_gold(2)
	assert_true(gold.visible)
	assert_true(town.sim.try_take_gold(2))
	assert_true(gold.visible)
	assert_eq(gold.text, "Gold 0")

	town.sim.deposit_planks_at_hub(1)
	_assert_stock_section("Wood", "Planks", true)
	assert_true(town.sim.try_withdraw_plank())
	_assert_stock_section("Wood", "Planks", true)
	assert_eq(_label(stock_board, "Planks").text, "Planks 0")
	assert_false(_label(stock_board, "WoodRacks").visible)
	town.sim.deposit_slabs_at_hub(1)
	_assert_stock_section("Stone", "Masonry", true)
	town.sim.deposit_iron_at_hub(1)
	_assert_stock_section("IronAndTools", "Iron", true)
	assert_true(town.sim.try_withdraw_ingot())
	_assert_stock_section("IronAndTools", "Iron", true)
	assert_eq(_label(stock_board, "Iron").text, "Iron 0")


func test_stock_sections_reveal_empty_buildings_and_respect_visibility_overrides() -> void:
	assert_not_null(town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, Vector3(-8.0, 2.2, 5.0)))
	_assert_stock_section("Wood", "Planks", true)
	assert_true(_label(stock_board, "WoodRacks").visible)
	assert_not_null(town.spawn_finished_building(BuildingRecipe.MASONHOUSE, Vector3(-8.0, 2.2, -6.0)))
	_assert_stock_section("Stone", "Masonry", true)
	assert_not_null(town.spawn_finished_building(BuildingRecipe.REFINERY, Vector3(8.0, 2.2, -5.0)))
	_assert_stock_section("IronAndTools", "Iron", true)
	assert_eq(_label(stock_board, "Iron").text, "Iron 0")

	stock_board.set_section_visible(StockBoard.STONE, false)
	town.sim.deposit_slabs_at_hub(3)
	_assert_stock_section("Stone", "Masonry", false)
	stock_board.set_section_visible(StockBoard.STONE, true)
	_assert_stock_section("Stone", "Masonry", true)
	assert_string_contains(_label(stock_board, "Masonry").text, "Slabs 3")
	stock_board.set_section_visible(StockBoard.TOWN, false)
	town.sim.set_autopilot(true)
	_assert_stock_section("Town", "Totals", false)


func test_stock_visibility_can_be_enabled_before_first_use() -> void:
	stock_board.set_section_visible(StockBoard.IRON_AND_TOOLS, true)
	_assert_stock_section("IronAndTools", "Iron", true)
	assert_eq(_label(stock_board, "Iron").text, "Iron 0")
	assert_eq(_label(stock_board, "Iron").modulate, StockBoard.LOCKED_COLOR)


func test_populated_stock_readouts_fit_their_sections() -> void:
	town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, Vector3(-8.0, 2.2, 5.0))
	town.spawn_finished_building(BuildingRecipe.MASONHOUSE, Vector3(-8.0, 2.2, -6.0))
	town.sim.add_pile_wood(40)
	town.sim.add_yard_planks(40)
	town.sim.deposit_planks_at_hub(123)
	town.sim.deposit_slabs_at_hub(123)
	town.sim.deposit_iron_at_hub(123)
	town.sim.deposit_tools_at_hub(123)
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.SWORD, 123)
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.BOW, 123)
	town.sim.add_gold(250)
	_assert_stock_labels_fit("Wood", ["Planks", "WoodRacks"])
	_assert_stock_labels_fit("Stone", ["Masonry"])
	_assert_stock_labels_fit("IronAndTools", ["Iron", "Tools", "Weapons"])
	_assert_stock_labels_fit("Town", ["Totals", "Gold", "Autopilot"])


func test_spawn_camera_aims_past_controls_and_hud_stays_blank_until_aiming() -> void:
	var prompt: InteractPrompt = main.get_node("Hud/InteractPrompt") as InteractPrompt
	assert_false(prompt.visible)
	player.set_physics_process(true)
	for frame: int in 10:
		await wait_physics_frames(1)
		assert_null(player.interactor.ray_target)
		assert_null(player.interactor.current_target)
		assert_false(prompt.visible)
	var camera: Camera3D = player.camera
	var start: Vector3 = camera.project_ray_origin(camera.get_viewport().get_visible_rect().get_center())
	var end: Vector3 = start - camera.global_basis.z * player.interactor.ray_length
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start, end)
	ray.exclude = [player.get_rid()]
	var collider: Node = camera.get_world_3d().direct_space_state.intersect_ray(ray).get("collider") as Node
	assert_true(collider == null or not collider.is_in_group(Interactable.GROUP),
		"The actual centre ray also misses controls outside interaction range")

	player.set_physics_process(false)
	var plank: HubWithdrawButton = town.hall.get_node("Console/WithdrawPlank") as HubWithdrawButton
	var ingot: HubWithdrawButton = town.hall.get_node("Console/WithdrawIngot") as HubWithdrawButton
	var aim: Camera3D = Camera3D.new()
	add_child_autofree(aim)
	var neutral_color: Color = prompt.label_settings.font_color
	for button: HubWithdrawButton in [plank, ingot]:
		var target: Vector3 = button.global_position
		player.global_position = Vector3(target.x, 2.2, target.z + 1.0)
		aim.look_at_from_position(target + Vector3(0.0, 0.15, 3.0), target)
		player.interactor.update_target(player, aim)
		await wait_process_frames(2)
		assert_same(player.interactor.ray_target, button)
		assert_true(prompt.visible)
		var item: String = "plank" if button == plank else "ingot"
		assert_eq(prompt.text, "Withdraw %s (none stored)" % item)
		assert_eq(prompt.label_settings.font_color, neutral_color)
		player.try_interact()
		assert_false(player.is_carrying())
	town.sim.deposit_planks_at_hub(1)
	town.sim.deposit_iron_at_hub(1)
	assert_eq(plank.prompt_text(player), "[Click / E] Withdraw plank")
	assert_eq(ingot.prompt_text(player), "[Click / E] Withdraw ingot")


func _label(parent: Node, path: NodePath) -> Label3D:
	return parent.get_node(path) as Label3D


func _assert_badge(plaque: BuildBoardControl, text: String, color: Color) -> void:
	var badge: Label3D = _label(plaque, "Status")
	assert_eq(badge.text, text, "%s badge" % plaque.name)
	assert_eq(badge.modulate, color, "%s badge color" % plaque.name)


func _assert_stock_section(path: String, readout: String, shown: bool) -> void:
	var title: Label3D = _label(stock_board, NodePath(path + "/Title"))
	assert_eq(title.modulate, StockBoard.READOUT_COLOR if shown else StockBoard.DIM_HEADING_COLOR)
	assert_eq(_label(stock_board, NodePath(readout)).visible, shown, "%s visibility" % readout)


func _assert_stock_labels_fit(section: String, readouts: Array[String]) -> void:
	var panel: MeshInstance3D = stock_board.get_node(section + "/Panel") as MeshInstance3D
	var size: Vector2 = Vector2(panel.scale.x, panel.scale.y)
	var centre: Vector3 = stock_board.to_local(panel.global_position)
	var card: Rect2 = Rect2(Vector2(centre.x, centre.y) - size * 0.5, size)
	var paths: Array[String] = [section + "/Title"]
	paths.append_array(readouts)
	var occupied: Array[Rect2] = []
	for path: String in paths:
		var label: Label3D = _label(stock_board, NodePath(path))
		assert_true(label.visible)
		var bounds: Rect2 = _label_rect(label, stock_board)
		assert_true(card.encloses(bounds), "%s fits inside the %s section" % [label.text, section])
		for previous: Rect2 in occupied:
			assert_false(bounds.intersects(previous), "%s is clear in %s" % [label.text, section])
		occupied.append(bounds)


func _assert_build_labels_fit(state: String) -> void:
	var boxes: Array[Rect2] = []
	var label_bounds: Array[Rect2] = []
	var title_plank: MeshInstance3D = build_board.get_node("TitlePlank") as MeshInstance3D
	var board_title: Label3D = _label(build_board, "Title")
	var title_rect: Rect2 = Rect2(Vector2(title_plank.position.x, title_plank.position.y)
		- Vector2(title_plank.scale.x, title_plank.scale.y) * 0.5, Vector2(title_plank.scale.x, title_plank.scale.y))
	var title_bounds: Rect2 = _label_rect(board_title, build_board)
	assert_true(title_rect.encloses(title_bounds), "Board title fits its plank")
	label_bounds.append(title_bounds)
	for plaque: BuildBoardControl in build_board.controls():
		var shape: CollisionShape3D = plaque.get_node("Collision") as CollisionShape3D
		var size: Vector3 = (shape.shape as BoxShape3D).size
		var panel_size: Vector2 = Vector2(size.x, size.y)
		var centre: Vector3 = build_board.to_local(plaque.global_position)
		var panel: Rect2 = Rect2(Vector2(centre.x, centre.y) - panel_size * 0.5, panel_size)
		for box: Rect2 in boxes:
			assert_false(panel.intersects(box), "%s plaques are separated in %s" % [plaque.name, state])
		boxes.append(panel)
		for child: Node in plaque.get_children():
			var label: Label3D = child as Label3D
			if label == null or not label.visible:
				continue
			var bounds: Rect2 = _label_rect(label, build_board)
			assert_true(panel.encloses(bounds), "%s / %s fits in %s: %s" % [
				plaque.name, label.text, state, bounds,
			])
			for previous: Rect2 in label_bounds:
				assert_false(bounds.intersects(previous), "%s / %s is clear in %s" % [
					plaque.name, label.text, state,
				])
			label_bounds.append(bounds)


func _label_rect(label: Label3D, board: Node3D) -> Rect2:
	var font: Font = label.font if label.font != null else ThemeDB.fallback_font
	var size: Vector2 = font.get_multiline_string_size(
		label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size
	)
	size.y += label.text.count("\n") * label.line_spacing
	size = (size + Vector2.ONE * label.outline_size * 2.0) * label.pixel_size
	var anchor: Vector3 = board.to_local(label.global_position)
	var left: float = anchor.x - (size.x * 0.5 if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER else 0.0)
	var bottom: float = anchor.y - (size.y if label.vertical_alignment == VERTICAL_ALIGNMENT_TOP else size.y * 0.5)
	return Rect2(Vector2(left, bottom), size)

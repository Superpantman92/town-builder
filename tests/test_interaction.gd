extends GutTest
## The player's "E" interaction system: targeting, pickup, drop, and delivery.
##
## Reuses `main.tscn`'s wired Town / HubEconomy / HarvestableTree / DropOff so
## these tests exercise the same authoritative records the lumberjack uses.

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const FAKE_INTERACTABLE: Script = preload("res://tests/fake_interactable.gd")

var main: Node3D
var town: Town
var player: Player


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	player = main.get_node("Player") as Player
	player.set_physics_process(false)


func test_input_map_has_interact_action() -> void:
	assert_true(InputMap.has_action("interact"), "InputMap defines the 'interact' action")


func test_interactor_targets_nearest_in_range_candidate_and_ignores_far_one() -> void:
	var actor := Node3D.new()
	add_child_autofree(actor)
	actor.global_position = Vector3.ZERO

	var near := FAKE_INTERACTABLE.new() as Node3D
	add_child_autofree(near)
	near.add_to_group(Interactable.GROUP)
	near.global_position = Vector3(2.0, 0.0, 0.0)

	var far := FAKE_INTERACTABLE.new() as Node3D
	add_child_autofree(far)
	far.add_to_group(Interactable.GROUP)
	far.global_position = Vector3(3.0, 0.0, 0.0)

	var interactor := Interactor.new()
	interactor.update_target(actor, null)
	assert_eq(interactor.current_target, near, "The nearer candidate within ~2.5 m wins")
	assert_ne(interactor.current_target, far, "A candidate beyond ~2.5 m is ignored")


func test_interactor_ignores_a_candidate_that_cannot_interact() -> void:
	var actor := Node3D.new()
	add_child_autofree(actor)

	var candidate := FAKE_INTERACTABLE.new() as Node3D
	add_child_autofree(candidate)
	candidate.add_to_group(Interactable.GROUP)
	candidate.allow_interact = false
	candidate.global_position = Vector3(1.0, 0.0, 0.0)

	var interactor := Interactor.new()
	interactor.update_target(actor, null)
	assert_null(interactor.current_target, "An unavailable candidate is never targeted")


func _tree_with_ground_logs() -> HarvestableTree:
	var tree_view: HarvestableTree = town.get_node("HarvestableTreeYard") as HarvestableTree
	tree_view.record.begin_fall(Vector3.ZERO)
	tree_view.record.advance(tree_view.record.fall_seconds)
	tree_view.record.buck()
	return tree_view


func test_picking_up_a_ground_log_sets_carried_state_without_changing_stock() -> void:
	var tree_view: HarvestableTree = _tree_with_ground_logs()
	var starting_logs: int = tree_view.record.ground_logs
	assert_gt(starting_logs, 0)
	assert_true(tree_view.can_interact(player))

	tree_view.interact(player)

	assert_true(player.is_carrying())
	assert_eq(player.carried_wood, 1)
	assert_eq(tree_view.record.ground_logs, starting_logs - 1)
	assert_eq(town.sim.pile_wood, 0, "Ground logs are not yet in the pile")
	assert_eq(town.sim.hub_wood, 0)
	assert_false(tree_view.can_interact(player), "The player is now at capacity")


func test_taking_from_the_pile_decrements_stock_and_fails_when_empty() -> void:
	var drop_off: DropOff = town.get_node("DropOff") as DropOff
	assert_false(drop_off.can_interact(player), "Nothing to take from an empty pile")

	town.sim.add_pile_wood(2)
	assert_true(drop_off.can_interact(player))
	drop_off.interact(player)

	assert_eq(town.sim.pile_wood, 1)
	assert_true(player.is_carrying())
	assert_eq(player.carried_wood, 1)

	player.drop_log()
	town.sim.try_take_pile_wood(1)
	assert_false(drop_off.can_interact(player), "An empty pile cannot be taken from")


func test_dropping_spawns_a_ground_log_without_changing_stock() -> void:
	player.pick_up_log()
	player.global_position = Vector3(3.0, 2.2, 5.0)
	var stock_before: int = town.sim.pile_wood

	player.try_interact()

	assert_false(player.is_carrying())
	assert_eq(town.sim.pile_wood, stock_before)
	var found: Node = null
	for child: Node in main.get_children():
		if child is DroppedLog:
			found = child
	assert_not_null(found, "Dropping spawns a DroppedLog the player (or lumberjack) can pick up later")
	assert_almost_eq((found as Node3D).global_position.distance_to(player.global_position), 0.0, 0.01)


func test_delivering_to_the_pile_increments_stock_and_clears_carried_state() -> void:
	var drop_off: DropOff = town.get_node("DropOff") as DropOff
	player.pick_up_log()
	var stock_before: int = town.sim.pile_wood

	drop_off.interact(player)

	assert_eq(town.sim.pile_wood, stock_before + 1)
	assert_eq(town.sim.hub_wood, 0)
	assert_false(player.is_carrying())


func test_carrying_wood_blocks_drawing_the_sword_without_dropping_it() -> void:
	player.pick_up_log()
	assert_true(player.is_carrying())

	assert_false(player.try_draw_sword(), "Drawing while carrying is ignored")
	assert_false(player.is_sword_drawn)
	assert_true(player.is_carrying(), "The wood is not dropped")
	assert_eq(player.carried_wood, 1)


func test_picking_up_wood_auto_sheathes_the_sword() -> void:
	player.visual.try_draw_sword()
	for i: int in 60:
		player.visual.sword.update(1.0 / 60.0)
	assert_true(player.is_sword_drawn)

	player.pick_up_log()

	assert_false(player.is_sword_drawn, "Picking up wood snaps the sword back to sheathed")
	assert_eq(player.visual.sword.state, Sword.State.SHEATHED)
	assert_true(player.is_carrying())


func test_prompt_text_follows_context() -> void:
	assert_eq(player.current_prompt_text(), "", "Nothing to do with empty hands and no target")

	var tree_view: HarvestableTree = _tree_with_ground_logs()
	player.interactor.current_target = tree_view
	assert_eq(player.current_prompt_text(), "[E] Pick up log")

	player.interactor.current_target = null
	player.pick_up_log()
	assert_eq(player.current_prompt_text(), "[E] Drop log")

	var drop_off: DropOff = town.get_node("DropOff") as DropOff
	player.interactor.current_target = drop_off
	assert_eq(player.current_prompt_text(), "[E] Deliver log")

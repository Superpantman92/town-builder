extends GutTest
## Mineable rocks: strike counts, chunk yield, depletion/respawn, and the
## stone carry + hub deposit path.

const ROCK_SCENE: PackedScene = preload("res://scenes/props/mineable_rock.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const LUMBERHOUSE_SCENE: PackedScene = preload("res://scenes/props/lumberhouse.tscn")

var rock: MineableRock
var player: Player


func before_each() -> void:
	rock = ROCK_SCENE.instantiate() as MineableRock
	add_child_autofree(rock)
	player = PLAYER_SCENE.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)


func after_each() -> void:
	for child: Node in get_children():
		if child is StoneChunk:
			remove_child(child)
			child.free()


func _chunk_count() -> int:
	var count: int = 0
	for child: Node in get_children():
		if child is StoneChunk:
			count += 1
	return count


func _find_chunk() -> StoneChunk:
	for child: Node in get_children():
		if child is StoneChunk:
			return child as StoneChunk
	return null


## A flat floor for `CarryItem.ground_below()` to hit when dropping at the feet.
func _add_floor(top_y: float) -> void:
	var floor_body: StaticBody3D = StaticBody3D.new()
	var collider: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(20.0, 1.0, 20.0)
	collider.shape = box
	floor_body.add_child(collider)
	floor_body.position.y = top_y - 0.5
	add_child_autofree(floor_body)


func test_striking_pops_a_chunk_only_after_the_exported_strike_count() -> void:
	assert_true(rock.can_interact(player))
	assert_eq(rock.prompt_text(player), "[Click / E] Mine rock")
	for i: int in rock.strikes_to_crack - 1:
		rock.interact(player)
	assert_eq(_chunk_count(), 0, "No chunk until the last strike lands")

	rock.interact(player)

	assert_eq(_chunk_count(), 1)
	assert_eq(rock.chunks_remaining, rock.chunk_yield - 1)
	assert_eq(rock.strikes_done, 0, "The strike counter resets after popping a chunk")


func test_each_strike_auto_sheathes_and_plays_the_chopping_pose() -> void:
	player.try_draw_sword()
	for i: int in 60:
		player.visual.sword.update(1.0 / 60.0)
	assert_true(player.is_sword_drawn)

	rock.interact(player)
	player._update_mining_swing(1.0 / 60.0)

	assert_false(player.is_sword_drawn, "Striking snaps the sword back to sheathed")
	assert_true(player.visual.chopping)
	assert_false(player.visual.axe.visible, "The leader never shows the peasant axe")


func test_held_e_repeats_strikes_on_a_cooldown() -> void:
	rock.interact_held(player, 0.0)
	assert_eq(rock.strikes_done, 1, "Holding E lands a strike immediately when off cooldown")
	rock.interact_held(player, 0.0)
	assert_eq(rock.strikes_done, 1, "The cooldown blocks an immediate repeat")
	rock.advance(rock.strike_cooldown)
	rock.interact_held(player, 0.0)
	assert_eq(rock.strikes_done, 2, "The cooldown elapsing allows the next strike")


func test_rock_yields_multiple_chunks_then_depletes_and_respawns() -> void:
	for chunk_index: int in rock.chunk_yield:
		for strike: int in rock.strikes_to_crack:
			rock.interact(player)
		if chunk_index < rock.chunk_yield - 1:
			assert_between(rock.rock_mesh.scale.x, MineableRock.DEPLETED_SCALE, 1.0)
			assert_lt(rock.rock_mesh.scale.x, 1.0, "Stone shrinks as chunks break off")
	assert_eq(_chunk_count(), rock.chunk_yield)
	assert_true(rock.is_depleted)
	assert_false(rock.can_interact(player))
	assert_eq(rock.rock_mesh.scale, Vector3.ONE * MineableRock.DEPLETED_SCALE)

	rock.advance(rock.respawn_seconds - 0.01)
	assert_true(rock.is_depleted, "Not yet, a moment before the timer fires")
	rock.advance(0.02)
	assert_false(rock.is_depleted)
	assert_true(rock.can_interact(player))
	assert_eq(rock.chunks_remaining, rock.chunk_yield)
	assert_eq(rock.rock_mesh.scale, Vector3.ONE)


func test_depleted_rock_ignores_strikes() -> void:
	for chunk_index: int in rock.chunk_yield:
		for strike: int in rock.strikes_to_crack:
			rock.interact(player)
	var chunks_before: int = _chunk_count()

	rock.interact(player)

	assert_eq(_chunk_count(), chunks_before, "A depleted rock cannot be struck")


func test_picking_up_a_stone_chunk_shows_the_carried_stone_mesh() -> void:
	for strike: int in rock.strikes_to_crack:
		rock.interact(player)
	var chunk: StoneChunk = _find_chunk()
	assert_not_null(chunk)
	assert_true(chunk.can_interact(player))
	assert_eq(chunk.prompt_text(player), "[Click / E] Pick up stone")

	chunk.interact(player)

	assert_true(player.is_carrying())
	assert_eq(player.carried_stone, 1)
	assert_eq(player.carried_wood, 0)
	player.visual.apply_look()
	assert_true(player.visual.carried_stone.visible)
	assert_false(player.visual.carried_log.visible)
	assert_true(chunk.is_queued_for_deletion())


func test_carrying_stone_blocks_the_sword_and_fills_both_hands() -> void:
	player.pick_up_stone()
	assert_true(player.is_carrying())
	assert_false(player.can_carry_more(), "A stone chunk fills the same one carry slot as a log")

	assert_false(player.try_draw_sword(), "Drawing while carrying stone is ignored")
	assert_false(player.is_sword_drawn)
	assert_true(player.is_carrying(), "The chunk is not dropped")

	assert_eq(player.drop_stone(), 1)
	assert_false(player.is_carrying())
	assert_true(player.can_carry_more())


func test_dropping_a_stone_chunk_spawns_a_ground_chunk_without_changing_stock() -> void:
	_add_floor(2.2)
	player.pick_up_stone()
	player.global_position = Vector3(2.0, 2.9, 3.0)

	player.try_interact()

	assert_false(player.is_carrying())
	assert_not_null(_find_chunk(), "Dropping spawns a ground StoneChunk the player can pick up later")


## #49: a chunk is staged on the masonhouse input; it is never spendable stone.
func test_depositing_a_carried_chunk_stages_it_at_the_masonhouse_only() -> void:
	var hub: HubEconomy = HubEconomy.new()
	player.pick_up_stone()

	assert_eq(hub.add_mason_input(player.drop_stone()), 1)

	assert_eq(hub.mason_input, 1)
	assert_eq(hub.hub_stone, 0)
	assert_eq(hub.hub_slabs, 0)
	assert_eq(hub.hub_planks, 0)
	assert_false(player.is_carrying())


func test_lumberhouse_does_not_accept_or_consume_a_carried_stone_chunk() -> void:
	var lumberhouse: Lumberhouse = LUMBERHOUSE_SCENE.instantiate() as Lumberhouse
	add_child_autofree(lumberhouse)
	var hub: HubEconomy = HubEconomy.new()
	lumberhouse.bind(hub)
	hub.add_pile_wood(2)

	player.pick_up_stone()
	assert_false(
		lumberhouse.can_interact(player), "The lumberhouse only ever handles wood, even with stock in it"
	)

	lumberhouse.interact(player)

	assert_eq(hub.pile_wood, 2, "The pile is untouched by a stone delivery attempt")
	assert_eq(player.carried_stone, 1, "The chunk is not consumed")

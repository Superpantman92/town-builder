extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const DUMMY_SCENE: PackedScene = preload("res://scenes/props/training_dummy.tscn")

var player: Player
var sword: Sword
var slashes: Array[Sword.Slash]
var hits: Array[PhysicsBody3D]


func before_each() -> void:
	slashes = []
	hits = []
	player = PLAYER_SCENE.instantiate() as Player
	add_child_autofree(player)
	sword = player.visual.sword
	player.swing.connect(func() -> void: slashes.append(sword.slash))
	player.sword_hit.connect(func(target: PhysicsBody3D) -> void: hits.append(target))

	var floor_body: StaticBody3D = StaticBody3D.new()
	var collider: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(20.0, 1.0, 20.0)
	collider.shape = box
	floor_body.add_child(collider)
	floor_body.position.y = -0.5
	add_child_autofree(floor_body)


func _draw_sword() -> void:
	assert_true(player.try_draw_sword())
	await wait_seconds(sword.draw_seconds + 0.08)
	assert_true(player.is_sword_drawn)


func _place_dummy(at: Vector3) -> TrainingDummy:
	var target: TrainingDummy = DUMMY_SCENE.instantiate() as TrainingDummy
	target.position = at
	add_child_autofree(target)
	player.sword_hit.connect(target.react_to_sword_hit)
	return target


func test_successive_clicks_alternate_and_recover_before_the_next_slash() -> void:
	await _draw_sword()
	player.try_use()
	assert_eq(slashes, [Sword.Slash.FOREHAND])
	assert_false(player.visual.try_sheathe_sword(), "The wheel is ignored mid-slash")

	await wait_seconds(player.sword_swing_cooldown + 0.06)
	player.try_use()
	assert_eq(slashes, [Sword.Slash.FOREHAND, Sword.Slash.BACKHAND])

	await wait_seconds(player.sword_swing_cooldown + 0.06)
	player.try_use()
	assert_eq(slashes, [Sword.Slash.FOREHAND, Sword.Slash.BACKHAND, Sword.Slash.FOREHAND])


func test_click_during_cooldown_does_not_swing_again() -> void:
	await _draw_sword()
	player.try_use()
	# Check during both the animation and the remaining cooldown.
	player.try_use()
	await wait_seconds((Sword.SLASH_END + player.sword_swing_cooldown) * 0.5)
	assert_false(sword.is_swinging)
	player.try_use()
	assert_eq(slashes, [Sword.Slash.FOREHAND])


func test_each_overlapped_dummy_is_hit_once_per_slash_and_wobbles() -> void:
	var center: TrainingDummy = _place_dummy(Vector3(0.0, 0.0, 1.45))
	var side: TrainingDummy = _place_dummy(Vector3(1.35, 0.0, 0.65))
	player.add_to_group(&"damageable")
	await _draw_sword()

	player.try_use()
	await wait_physics_frames(5)
	assert_true(hits.is_empty(), "The wind-up cannot hit")
	await wait_seconds(0.25)
	assert_eq(hits.size(), 2)
	assert_true(hits.has(center))
	assert_true(hits.has(side))
	assert_gt(center.dummy.rotation.length(), 0.01, "The hit visibly tilts the dummy")
	await wait_seconds(0.40)
	assert_eq(center.dummy.rotation, Vector3.ZERO)
	assert_gt(player.position.z, 0.12, "The slash takes a short step along the ground")
	assert_lt(player.position.z, 0.27)

	hits.clear()
	player.try_use()
	await wait_seconds(0.30)
	assert_eq(hits.size(), 2, "The next slash can hit the same targets again")
	assert_true(hits.has(center))
	assert_true(hits.has(side))


func test_missed_arc_has_a_trail_but_does_not_hit() -> void:
	var behind: TrainingDummy = _place_dummy(Vector3(0.0, 0.0, -1.0))
	await _draw_sword()
	player.try_use()
	await wait_seconds(0.19)
	assert_eq(sword.trail.mesh.get_surface_count(), 1)
	await wait_seconds(0.26)
	assert_eq(sword.trail.mesh.get_surface_count(), 0)
	assert_true(hits.is_empty())
	assert_eq(behind.dummy.rotation, Vector3.ZERO)


func test_sheathed_click_uses_the_unarmed_pose_without_a_sword_hit() -> void:
	_place_dummy(Vector3(0.0, 0.0, 1.45))
	await wait_physics_frames(2)
	player.try_use()
	await wait_physics_frames(4)
	assert_true(player.visual.chopping)
	assert_false(sword.is_swinging)
	assert_true(slashes.is_empty())
	assert_true(hits.is_empty())


func test_picking_up_stone_cancels_a_slash_and_carrying_blocks_the_sword() -> void:
	_place_dummy(Vector3(0.0, 0.0, 1.45))
	await _draw_sword()
	player.try_use()
	player.pick_up_stone()

	assert_false(sword.is_swinging)
	assert_false(player.is_sword_drawn)
	assert_false(player.try_draw_sword())
	player.try_use()
	assert_eq(player.carried_stone, 1, "The cooldown-ignored click keeps the carried stone")
	await wait_seconds(player.sword_swing_cooldown + 0.06)
	assert_false(player.visual.play_sword_swing())
	assert_eq(slashes, [Sword.Slash.FOREHAND])
	assert_true(hits.is_empty())


func test_yard_dummy_is_wired_to_the_leaders_hit_signal() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	add_child_autofree(main)
	var leader: Player = main.get_node("Player")
	var target: TrainingDummy = main.get_node("Town/TrainingDummy")
	assert_true(target.is_in_group(&"damageable"))
	assert_true(leader.sword_hit.is_connected(target.react_to_sword_hit))

extends GutTest
## The leader's placeholder sword: draw/sheathe state machine and InputMap wiring.

const VISUAL_SCENE: PackedScene = preload("res://scenes/character_visual.tscn")

var visual: CharacterVisual
var sword: Sword


func before_each() -> void:
	visual = VISUAL_SCENE.instantiate() as CharacterVisual
	add_child_autofree(visual)
	visual.show_sword = true
	visual.apply_look()
	sword = visual.sword


func test_input_map_has_draw_and_sheathe_actions() -> void:
	assert_true(InputMap.has_action("draw_sword"), "InputMap defines 'draw_sword'")
	assert_true(InputMap.has_action("sheathe_sword"), "InputMap defines 'sheathe_sword'")


func test_sword_starts_sheathed() -> void:
	assert_eq(sword.state, Sword.State.SHEATHED)
	assert_false(sword.is_sword_drawn)
	assert_false(visual.is_sword_drawn)


func test_draw_then_sheathe_round_trip() -> void:
	assert_true(sword.start_draw())
	assert_eq(sword.state, Sword.State.DRAWING)
	assert_false(sword.is_sword_drawn, "Not drawn until the animation finishes")

	for i: int in 60:
		sword.update(1.0 / 60.0)
	assert_eq(sword.state, Sword.State.DRAWN)
	assert_true(sword.is_sword_drawn)

	assert_true(sword.start_sheathe())
	assert_eq(sword.state, Sword.State.SHEATHING)
	for i: int in 60:
		sword.update(1.0 / 60.0)
	assert_eq(sword.state, Sword.State.SHEATHED)
	assert_false(sword.is_sword_drawn)


func test_draw_is_a_no_op_when_already_drawn() -> void:
	sword.start_draw()
	for i: int in 60:
		sword.update(1.0 / 60.0)
	assert_eq(sword.state, Sword.State.DRAWN)
	assert_false(sword.start_draw(), "Drawing again while drawn does nothing")
	assert_eq(sword.state, Sword.State.DRAWN)


func test_sheathe_is_a_no_op_when_already_sheathed() -> void:
	assert_false(sword.start_sheathe(), "Sheathing while sheathed does nothing")
	assert_eq(sword.state, Sword.State.SHEATHED)


func test_input_is_ignored_mid_animation() -> void:
	sword.start_draw()
	sword.update(1.0 / 60.0)
	assert_eq(sword.state, Sword.State.DRAWING)
	assert_false(sword.start_draw(), "A second draw call mid-animation is ignored")
	assert_false(sword.start_sheathe(), "Sheathing mid-draw is ignored (not yet fully drawn)")
	assert_eq(sword.state, Sword.State.DRAWING)


func test_drawn_state_changed_signal_fires_on_full_draw_and_sheathe() -> void:
	var seen: Array = []
	sword.drawn_state_changed.connect(func(is_drawn: bool) -> void: seen.append(is_drawn))

	sword.start_draw()
	for i: int in 60:
		sword.update(1.0 / 60.0)
	assert_eq(seen, [true])

	sword.start_sheathe()
	for i: int in 60:
		sword.update(1.0 / 60.0)
	assert_eq(seen, [true, false])


func test_force_sheathe_snaps_even_mid_draw() -> void:
	sword.start_draw()
	sword.update(0.05)
	assert_eq(sword.state, Sword.State.DRAWING)
	sword.force_sheathe()
	assert_eq(sword.state, Sword.State.SHEATHED)
	assert_false(sword.is_sword_drawn)


func test_transfer_moves_the_gripped_sword_outside_the_hip_and_reverses() -> void:
	var hip: Vector3 = sword.hip_socket.position
	assert_true(visual.scabbard.visible)
	assert_true(visual.try_draw_sword())
	visual.update_motion(0.0, sword.draw_seconds * Sword.GRASP_PROGRESS)
	assert_almost_eq(sword.position, hip, Vector3.ONE * 0.005)
	assert_almost_eq(sword.global_position, sword.hand_socket.global_position, Vector3.ONE * 0.005)

	visual.update_motion(0.0, sword.draw_seconds * (Sword.LIFT_PROGRESS - Sword.GRASP_PROGRESS))
	var lifted: Vector3 = sword.position
	assert_gt(lifted.x, hip.x + 0.20)
	assert_gt(lifted.y, hip.y + 0.40)
	assert_almost_eq(sword.global_position, sword.hand_socket.global_position, Vector3.ONE * 0.005)

	visual.update_motion(0.0, sword.draw_seconds)
	assert_true(sword.is_sword_drawn)
	assert_true(visual.scabbard.visible, "The empty scabbard stays on the hip")
	assert_true(visual.try_sheathe_sword())
	visual.update_motion(0.0, sword.sheathe_seconds * (1.0 - Sword.LIFT_PROGRESS))
	assert_almost_eq(sword.position, lifted, Vector3.ONE * 0.005)

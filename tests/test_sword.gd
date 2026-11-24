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

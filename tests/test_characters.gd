extends GutTest
## Shared humanoid visual and its walk / run / idle cycle.

const VISUAL_SCENE: PackedScene = preload("res://scenes/character_visual.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const WORKER_SCENE: PackedScene = preload("res://scenes/peasant_worker.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const LIMBS: Array[String] = [
	"Rig/Head", "Rig/Torso", "Rig/ArmLeft", "Rig/ArmRight", "Rig/LegLeft", "Rig/LegRight",
]

var visual: CharacterVisual


func before_each() -> void:
	visual = VISUAL_SCENE.instantiate() as CharacterVisual
	add_child_autofree(visual)


func after_each() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_visual_has_head_torso_arms_and_legs() -> void:
	for path: String in LIMBS:
		assert_not_null(visual.get_node_or_null(path), "The character has %s" % path)


func test_leader_and_peasant_share_the_visual_with_different_looks() -> void:
	var leader: Player = PLAYER_SCENE.instantiate() as Player
	var peasant: PeasantWorker = WORKER_SCENE.instantiate() as PeasantWorker
	add_child_autofree(leader)
	add_child_autofree(peasant)
	assert_eq(leader.visual.scene_file_path, VISUAL_SCENE.resource_path)
	assert_eq(peasant.visual.scene_file_path, VISUAL_SCENE.resource_path)
	assert_ne(leader.visual.shirt_color, peasant.visual.shirt_color, "Different tunics")
	assert_eq(peasant.visual.hat_style, CharacterVisual.HatStyle.STRAW)
	assert_eq(leader.visual.hat_style, CharacterVisual.HatStyle.CROWN)
	assert_true(peasant.visual.axe.visible, "The peasant carries an axe")
	assert_false(leader.visual.axe.visible)
	assert_true(leader.visual.sword.visible, "The leader carries a sword")
	assert_false(peasant.visual.sword.visible, "Peasants do not carry swords")
	assert_false(peasant.visual.scabbard.visible, "Peasants do not wear scabbards")
	var leader_shirt: StandardMaterial3D = (leader.visual.get_node("Rig/Torso") as MeshInstance3D).material_override
	var peasant_shirt: StandardMaterial3D = (peasant.visual.get_node("Rig/Torso") as MeshInstance3D).material_override
	assert_ne(leader_shirt, peasant_shirt, "Each instance owns its clothes material")
	assert_eq(leader_shirt.albedo_color, leader.visual.shirt_color)
	assert_eq(peasant_shirt.albedo_color, peasant.visual.shirt_color)


func test_locomotion_follows_horizontal_speed() -> void:
	visual.run_threshold = 6.0
	assert_eq(visual.locomotion_for_speed(0.0), CharacterVisual.Locomotion.IDLE)
	assert_eq(visual.locomotion_for_speed(visual.move_threshold * 0.5), CharacterVisual.Locomotion.IDLE)
	assert_eq(visual.locomotion_for_speed(2.4), CharacterVisual.Locomotion.WALK)
	assert_eq(visual.locomotion_for_speed(7.5), CharacterVisual.Locomotion.RUN)


func test_walking_swings_the_legs_and_idle_returns_to_rest() -> void:
	for i: int in 20:
		visual.update_motion(3.0, 1.0 / 60.0)
	assert_true(visual.is_moving())
	assert_gt(absf(visual.leg_left.rotation.x), 0.05, "The legs swing while walking")
	assert_almost_eq(visual.leg_left.rotation.x, -visual.leg_right.rotation.x, 0.0001, "Legs alternate")
	for i: int in 60:
		visual.update_motion(0.0, 1.0 / 60.0)
	assert_eq(visual.locomotion, CharacterVisual.Locomotion.IDLE)
	assert_almost_eq(visual.leg_left.rotation.x, 0.0, 0.0001, "Legs settle when idle")
	assert_almost_eq(visual.rig.position.y, 0.0, 0.0001, "No bob when idle")


func test_stride_phase_wraps_so_the_cycle_loops() -> void:
	for i: int in 600:
		visual.update_motion(7.5, 1.0 / 60.0)
	assert_eq(visual.locomotion, CharacterVisual.Locomotion.RUN)
	assert_between(visual.stride_phase, 0.0, TAU)


func test_player_runs_when_sprinting_and_walks_otherwise() -> void:
	var leader: Player = PLAYER_SCENE.instantiate() as Player
	add_child_autofree(leader)
	assert_eq(leader.visual.locomotion_for_speed(leader.walk_speed), CharacterVisual.Locomotion.WALK)
	assert_eq(leader.visual.locomotion_for_speed(leader.sprint_speed), CharacterVisual.Locomotion.RUN)
	leader.velocity = Vector3(leader.walk_speed, -3.0, 0.0)
	assert_almost_eq(leader.horizontal_speed(), leader.walk_speed, 0.001, "Falling does not count")


func test_peasant_chop_and_carry_poses() -> void:
	var sim: TownSim = TownSim.new()
	var peasant: PeasantWorker = WORKER_SCENE.instantiate() as PeasantWorker
	add_child_autofree(peasant)
	peasant.set_physics_process(false)
	peasant.bind(sim.add_worker(Vector3.ZERO))
	peasant.agent.carried_wood = 1
	peasant._update_visual(Vector3.ZERO, 1.0 / 60.0)
	assert_true(peasant.visual.carrying)
	assert_true(peasant.visual.carried_log.visible, "The carried log shows")
	peasant.agent.carried_wood = 0
	for task: WorkerAgent.Task in [WorkerAgent.Task.CHOP, WorkerAgent.Task.BUCK]:
		peasant.agent.task = task
		peasant.agent.task_time = 0.0
		peasant._update_visual(Vector3.ZERO, 1.0 / 60.0)
		assert_true(peasant.visual.chopping)
		assert_false(peasant.visual.carried_log.visible)
		assert_lt(peasant.visual.arm_right.rotation.x, -0.6, "The axe arm is raised")
		peasant.agent.task_time = 0.5 / peasant.chop_swings_per_second
		peasant._update_visual(Vector3.ZERO, 1.0 / 60.0)
		assert_eq(peasant.visual.chop_swing, 1.0, "The axe has swung down")


func test_crosshair_is_gone_from_the_main_hud() -> void:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	(main.get_node("Player") as Player).set_physics_process(false)
	assert_null(main.get_node_or_null("Hud/Crosshair"), "The HUD crosshair has been removed")


func test_legs_still_swing_while_the_sword_is_drawn() -> void:
	visual.show_sword = true
	visual.apply_look()
	visual.sword.start_draw()
	for i: int in 60:
		visual.update_motion(0.0, 1.0 / 60.0)
	assert_true(visual.is_sword_drawn, "The draw finishes within a second")
	for i: int in 20:
		visual.update_motion(3.0, 1.0 / 60.0)
	assert_true(visual.is_moving())
	assert_gt(absf(visual.leg_left.rotation.x), 0.05, "Legs still swing while the sword is drawn")
	assert_almost_eq(
		visual.arm_right.rotation.x, visual.sword_ready_pose, 0.1, "The sword arm holds the ready pose"
	)

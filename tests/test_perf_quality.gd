extends GutTest

const ArmyVisual := preload("res://scripts/world/army_visual.gd")
const EngagementLayer := preload("res://scripts/world/engagement_layer.gd")
const StressTest := preload("res://scripts/world/stress_test.gd")
const SettingsScript := preload("res://scripts/core/settings.gd")
const MAIN := preload("res://scenes/main.tscn")
const TEST_CFG := "user://test_graphics_quality.cfg"

var _saved_quality: SettingsScript.GraphicsQuality
var _saved_motion: bool
var _saved_preset: int
var _saved_overrides: Dictionary
var _saved_path: String


func before_each() -> void:
	_saved_quality = Settings.graphics_quality
	_saved_motion = Settings.reduce_motion
	_saved_preset = Settings.graphics_preset
	_saved_overrides = Settings.graphics_overrides.duplicate()
	Settings.graphics_overrides.clear()
	_saved_path = Settings.path
	Settings.path = TEST_CFG
	Settings.graphics_quality = Settings.GraphicsQuality.HIGH
	Settings.reduce_motion = false
	Settings.apply()
	Game.new_game(157, "normal", 3)
	Game.paused = true
	Game.ai_enabled = false
	# The stress setup maxes every town and milestones; the match arc would
	# declare a crown victor during spawn() and freeze the clock this test checks.
	Game.arc_enabled = false


func after_each() -> void:
	Settings.path = _saved_path
	Settings.graphics_quality = _saved_quality
	Settings.reduce_motion = _saved_motion
	Settings.graphics_preset = _saved_preset
	Settings.graphics_overrides = _saved_overrides
	Settings.apply()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	Game.paused = false


func _camera() -> CameraRig:
	var world := Node3D.new()
	add_child_autofree(world)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	world.add_child(sun)
	var rig := CameraRig.new()
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	world.add_child(rig)
	rig.edge_pan = false
	rig.distance = 80.0
	rig.focus(Vector3.ZERO)
	return rig


func test_presets_update_existing_ambience_particles_shadows_and_msaa() -> void:
	var rig: CameraRig = _camera()
	var sun: DirectionalLight3D = rig.get_parent().get_node("Sun")
	var fire := PlotFire.new()
	add_child_autofree(fire)
	var life := TownLife.new()
	life.ambient_enabled = true
	add_child_autofree(life)
	life.configure(Color.BLUE, PackedFloat32Array(), 0.0, true)
	assert_eq(life.get_child_count(), 3)
	assert_true(sun.shadow_enabled)
	assert_eq(get_tree().root.msaa_3d, Viewport.MSAA_4X)
	assert_eq(sun.directional_shadow_max_distance, CameraRig.HIGH_SHADOW_DISTANCE)
	rig.zoom(2.0)
	assert_eq(sun.directional_shadow_max_distance, CameraRig.STRATEGIC_SHADOW_DISTANCE)
	assert_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_ORTHOGONAL)
	rig.zoom(-2.0 / 3.0)
	var high_flames: int = fire.flames.amount

	Settings.set_option("graphics_quality", Settings.GraphicsQuality.MEDIUM)
	assert_eq(Settings.ambient_actor_cap(), 2)
	assert_false(life.get_node("CartDriver").visible)
	assert_lt(fire.flames.amount, high_flames)
	assert_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	assert_eq(get_tree().root.msaa_3d, Viewport.MSAA_2X)
	var medium_flames: int = fire.flames.amount
	rig.zoom(2.0)
	assert_false(sun.shadow_enabled, "Medium skips the strategic shadow pass")
	fire._update_visibility()
	assert_false(fire.flames.emitting, "off-camera plots stop spawning particles")
	rig.reset_distance()
	assert_true(sun.shadow_enabled, "Medium restores shadows at town zoom")
	fire._update_visibility()
	assert_true(fire.flames.emitting)

	Settings.set_option("graphics_quality", Settings.GraphicsQuality.LOW)
	assert_eq(Settings.ambient_actor_cap(), 1)
	assert_false(life.get_node("Villager2").visible)
	assert_lt(fire.flames.amount, medium_flames)
	assert_false(sun.shadow_enabled)
	assert_eq(get_tree().root.msaa_3d, Viewport.MSAA_DISABLED)
	Settings.graphics_quality = Settings.GraphicsQuality.HIGH
	Settings.load_settings()
	assert_eq(Settings.graphics_quality, Settings.GraphicsQuality.LOW, "the selected preset persists")


func test_stress_recognizes_each_explicit_graphics_preset() -> void:
	assert_eq(StressTest.quality_id("low"), Settings.GraphicsQuality.LOW)
	assert_eq(StressTest.quality_id("Medium"), Settings.GraphicsQuality.MEDIUM)
	assert_eq(StressTest.quality_id("HIGH"), Settings.GraphicsQuality.HIGH)
	assert_eq(StressTest.quality_id("auto"), -1)


func test_web_sampler_uses_the_average_after_warmup() -> void:
	for sample: Array in [[30.0, Settings.GraphicsQuality.LOW], [48.0, Settings.GraphicsQuality.MEDIUM],
			[60.0, Settings.GraphicsQuality.HIGH]]:
		var settings := SettingsScript.new()
		autofree(settings)
		settings.path = TEST_CFG
		settings._sample_graphics_frame(Settings.GRAPHICS_WARMUP_SECONDS)
		assert_eq(settings._auto_quality, -1, "warming up does not influence the estimate")
		assert_eq(settings._graphics_frames, 0)
		for i: int in 240:
			settings._sample_graphics_frame(1.0 / float(sample[0]))
		assert_eq(settings.graphics_quality, sample[1])
		assert_eq(settings.graphics_preset, Settings.AUTO, "Auto remains the preference")
		settings.graphics_quality = Settings.GraphicsQuality.HIGH
		settings.load_settings()
		assert_eq(settings.graphics_quality, sample[1], "the measured tier is available on the next launch")
		settings.set_option("graphics_quality", Settings.GraphicsQuality.HIGH)
		settings._sample_graphics_frame(5.0)
		assert_eq(settings.graphics_quality, Settings.GraphicsQuality.HIGH, "a manual selection takes precedence")
		settings.set_option("graphics_quality", Settings.AUTO)
		assert_eq(settings.graphics_quality, sample[1], "returning to Auto reuses the measurement")


func test_preset_picker_thresholds() -> void:
	assert_eq(SettingsScript.pick_graphics_quality(39.9), Settings.GraphicsQuality.LOW)
	assert_eq(SettingsScript.pick_graphics_quality(40.0), Settings.GraphicsQuality.MEDIUM)
	assert_eq(SettingsScript.pick_graphics_quality(54.9), Settings.GraphicsQuality.MEDIUM)
	assert_eq(SettingsScript.pick_graphics_quality(55.0), Settings.GraphicsQuality.HIGH)


func test_column_batch_matches_node_figure_count_and_positions() -> void:
	var units := {"footman": 18, "bowman": 12, "catapult": 2}
	var army := Army.create(1, "player", "player", "merchant", Army.Mode.REINFORCE, units, Game.roads)
	var batched := ArmyVisual.new()
	add_child_autofree(batched)
	var nodes := ArmyVisual.new()
	nodes.batch_columns = false
	add_child_autofree(nodes)
	batched.sync(army)
	nodes.sync(army)
	assert_gt(batched._batches.size(), 0)
	var count: int = batched._figures.size()
	for kind: String in batched._batches:
		var batch: ArmyVisual.ColumnBatch = batched._batches[kind]
		var multi: MultiMesh = batch.node.multimesh
		count += multi.instance_count
		# The headless rendering server keeps the resource counts but cannot read transforms.
		if DisplayServer.get_name() == "headless":
			continue
		for i: int in batch.slots.size():
			var figure: Node3D = nodes._figures[batch.slots[i]]
			var mesh_part: MeshInstance3D = MeshKit.rigid_mesh(figure)
			var batched_transform: Transform3D = multi.get_instance_transform(i)
			var node_transform: Transform3D = figure.transform
			if mesh_part != figure:
				node_transform *= mesh_part.transform
			assert_true(batched_transform.is_equal_approx(node_transform), "each marching slot keeps its pose")
	assert_eq(count, nodes._figures.size())


func _battle_layer(rig: CameraRig) -> Node3D:
	var layer := EngagementLayer.new()
	layer.combat_fx_enabled = true
	rig.get_parent().add_child(layer)
	layer.set_process(false)
	return layer


func _road_battle() -> Engagement:
	var attackers := {"bowman": 4}
	var defenders := {"footman": 6}
	Town.add_units(Game.town("player").units, attackers)
	Town.add_units(Game.town("baron").units, defenders)
	var a: Army = Game.create_army("player", attackers)
	var b: Army = Game.create_army("baron", defenders)
	return Game._start_engagement(a, Vector3.BACK * 7.0, b, Vector3.FORWARD * 7.0)


func test_battle_lod_hides_figures_and_projectiles_but_keeps_marker() -> void:
	var rig: CameraRig = _camera()
	var layer: Node3D = _battle_layer(rig)
	var e: Engagement = _road_battle()
	e.sim.launch(e.sim.soldiers[0], e.sim.soldiers[4])
	layer.sync()
	var view: Node3D = layer.get_node("Engagement%d" % e.id)
	var figures: MultiMeshInstance3D = view.get_node("Units_0_bowman")
	var arrows: MultiMeshInstance3D = layer.get_node("CombatFx/Projectiles_arrow")
	var sparks: MultiMeshInstance3D = layer.get_node("CombatFx/Sparks")
	assert_true(figures.visible)
	assert_true(figures.material_override is ShaderMaterial)
	assert_eq(arrows.multimesh.visible_instance_count, 1)

	rig.zoom(0.75)
	Game.combat_hit.emit(e.id, e.sides[0][0].id, e.sides[1][0].id, "bowman", 10.0, true, "counter", e.center)
	layer.sync(0.1)
	assert_true(figures.visible, "soldiers are still drawn at middle distance")
	assert_true(figures.material_override is StandardMaterial3D, "equipment poses stop at middle distance")
	assert_eq(sparks.multimesh.visible_instance_count, 0, "distant combat signals do not create sparks")

	rig.zoom(2.0)
	layer.sync()
	assert_false(figures.visible)
	assert_eq(arrows.multimesh.visible_instance_count, 0)
	assert_true(layer._views[e.id]["marker"].visible)

	rig.zoom(-2.0 / 3.0)
	rig.focus(rig.camera.global_basis.z * -150.0)
	assert_lt(rig.camera.global_position.distance_to(e.center), EngagementLayer.LOD_DISTANCE)
	layer.sync()
	assert_false(figures.visible, "off-screen combat culls detail even within the distance threshold")

	rig.focus(Vector3.ZERO)
	layer.sync()
	assert_true(figures.visible, "detail repopulates after returning to the battle")


func test_shake_scales_with_distance_respects_reduce_motion_and_decays() -> void:
	var rig: CameraRig = _camera()
	rig.shake_at(Vector3.RIGHT * 70.0, 0.3)
	rig._update_shake(0.03)
	var far_offset: float = absf(rig.camera.h_offset)
	rig._update_shake(CameraRig.SHAKE_SECONDS)
	rig.shake_at(Vector3.ZERO, 0.3)
	rig._update_shake(0.03)
	assert_gt(absf(rig.camera.h_offset), far_offset)
	assert_eq(rig.position, Vector3.ZERO)
	rig._update_shake(CameraRig.SHAKE_SECONDS)
	assert_eq(Vector2(rig.camera.h_offset, rig.camera.v_offset), Vector2.ZERO)

	rig.shake_at(Vector3.ZERO, 0.3)
	rig._update_shake(0.03)
	Settings.reduce_motion = true
	rig._update_shake(0.01)
	rig.shake_at(Vector3.ZERO, 0.3)
	rig._update_shake(0.03)
	assert_eq(Vector2(rig.camera.h_offset, rig.camera.v_offset), Vector2.ZERO)


func test_siege_impacts_and_resolution_trigger_shake() -> void:
	var rig: CameraRig = _camera()
	var layer: Node3D = _battle_layer(rig)
	var e: Engagement = StressTest.spawn()
	assert_not_null(e)
	rig.focus(e.center)
	e.sim.impacts.append({"kind": "wall_hit", "pos": Vector2.ZERO})
	layer.sync()
	rig._update_shake(0.03)
	assert_gt(absf(rig.camera.h_offset), 0.0)
	rig._update_shake(CameraRig.SHAKE_SECONDS)

	e.sim._finish(BattleSim.ATTACKER)
	layer._on_engagement_ended(e)
	rig._update_shake(0.03)
	assert_gt(absf(rig.camera.h_offset), 0.0)
	assert_eq(rig.position, e.center)
	await wait_process_frames(1)


func test_only_a_double_click_frames_a_visible_battle() -> void:
	var rig: CameraRig = _camera()
	var layer: Node3D = _battle_layer(rig)
	var e: Engagement = _road_battle()
	var start := Vector3(14.0, 0, 10.0)
	rig.focus(start)
	layer.sync()
	var marker: Label3D = layer._views[e.id]["marker"]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = rig.camera.unproject_position(marker.global_position)
	Game.paused = false
	layer._unhandled_input(click)
	assert_null(rig._glide)
	assert_eq(rig.position, start)

	click.double_click = true
	layer._unhandled_input(click)
	assert_not_null(rig._glide)
	assert_eq(rig.position, start, "the input starts a smooth camera move")
	Game.paused = true
	await wait_seconds(0.55)
	assert_lt(rig.position.distance_to(e.center), 0.01)
	assert_almost_eq(rig.distance, CameraRig.BATTLE_VIEW_DISTANCE, 0.01)


func test_late_game_stress_scene_runs_headless_frames() -> void:
	var main: Node3D = MAIN.instantiate()
	add_child_autofree(main)
	assert_true(Game.arc_enabled, "the real match enables Crown scoring")
	var stress := StressTest.new()
	stress.late_game = true
	main.add_child(stress)
	Game.paused = false
	var start_clock: float = Game.clock
	await wait_process_frames(12)
	assert_gte(stress.rendered_frames, 10)
	assert_gt(Game.clock, start_clock)
	assert_false(Game.match_over)
	assert_eq(Game.town_order.size(), 5)
	for id: String in Game.town_order:
		assert_eq(Game.town(id).level("town_hall"), 3)
	assert_eq(Game.armies.size(), 10)
	assert_eq(Game.engagements.size(), 3)
	assert_eq(StressTest.soldier_count(), 540)
	assert_engine_error_count(0)
	assert_push_error_count(0)


func test_preset_gates_ground_water_plot_dressing_and_lighting() -> void:
	Settings.graphics_quality = Settings.GraphicsQuality.LOW
	Settings.apply()
	var town: Town = Game.player_town()
	town.set_level("farm", 1)
	town.set_level("woodcutter", 1)
	var main: Node3D = MAIN.instantiate()
	add_child_autofree(main)
	var world: Node3D = main.get_node("World")
	var env: Environment = main.atmosphere.environment
	var site: Node3D = world.sites[town.id]
	var farm: Node3D = site._plots[town.plots_of("farm")[0]]
	var wood: Node3D = site._plots[town.plots_of("woodcutter")[0]]
	assert_null(farm.get_node_or_null("PlotDressing"))
	assert_null(world.get_node_or_null("WornRoadVerge"))
	assert_false(env.fog_enabled)
	assert_false(env.glow_enabled)
	assert_false(env.adjustment_enabled)

	Settings.set_option("graphics_quality", Settings.GraphicsQuality.MEDIUM)
	var field_detail: MeshInstance3D = farm.get_node("PlotDressing")
	var log_detail: MeshInstance3D = wood.get_node("PlotDressing")
	assert_ne(field_detail.mesh, log_detail.mesh)
	assert_eq(field_detail.visibility_range_end, 85.0)
	assert_true(world.get_node("WornRoadVerge").visible)
	assert_true(world.get_node("ShallowWater").visible)
	assert_true(world.get_node("River").material_override is ShaderMaterial)
	assert_true(world.get_node("Ground").material_override is ShaderMaterial)
	assert_true(env.fog_enabled)
	assert_true(env.adjustment_enabled)
	assert_false(env.glow_enabled)

	Settings.set_option("graphics_quality", Settings.GraphicsQuality.HIGH)
	assert_true(env.glow_enabled)
	var rig: CameraRig = main.camera_rig
	rig.distance = 260.0
	main.atmosphere._update_bloom()
	assert_false(env.glow_enabled, "strategic zoom skips the bloom pass")
	rig.distance = 85.0
	main.atmosphere._update_bloom()
	assert_true(env.glow_enabled)
	assert_eq(field_detail.visibility_range_end, 125.0)
	main.atmosphere.set_winter_amount(1.0)
	assert_gt(float(world._ground_finish.get_shader_parameter("snow_mix")), 0.0)
	Settings.set_option("reduce_motion", true)
	assert_eq(world._water_finish.get_shader_parameter("flow_speed"), 0.0)

	Settings.set_option("graphics_quality", Settings.GraphicsQuality.LOW)
	assert_false(field_detail.visible)
	assert_false(world.get_node("WornRoadVerge").visible)
	assert_false(world.get_node("ShallowWater").visible)
	assert_null(world.get_node("River").material_override)
	assert_true(world.get_node("Ground").material_override is StandardMaterial3D)
	assert_false(env.fog_enabled)
	assert_false(env.glow_enabled)
	assert_false(env.adjustment_enabled)


func test_army_label_size_stays_bounded_and_fades_at_zoom_extremes() -> void:
	assert_eq(ArmyVisual.label_pixels(70.0, true), ArmyVisual.label_pixels(190.0, true))
	assert_gte(ArmyVisual.label_pixels(32.0, true), 12.0)
	assert_lte(ArmyVisual.label_pixels(70.0, true), 17.0)
	assert_lt(ArmyVisual.label_pixels(320.0, true), ArmyVisual.label_pixels(190.0, true))
	assert_lt(ArmyVisual.label_alpha(40.0), ArmyVisual.label_alpha(120.0))
	assert_eq(ArmyVisual.label_alpha(365.0), 0.0)


func test_march_dust_reuses_a_slot_and_disables_at_low() -> void:
	var rig: CameraRig = _camera()
	var layer := Node3D.new()
	rig.get_parent().add_child(layer)
	var first := Army.new()
	first.id = 27
	first.units = {"footman": 8}
	first.state = Army.State.MARCHING
	var next := Army.new()
	next.id = 28
	next.units = {"footman": 4}
	next.state = Army.State.MARCHING
	Game.armies.append(first)
	Game.armies.append(next)
	var visual := Node3D.new()
	layer.add_child(visual)
	var visuals: Dictionary = {first.id: visual}
	Game.paused = false
	var dust := MarchDust.new()
	dust.update(layer, visuals, 0.1)
	assert_eq(dust._pool.size(), 1)
	var emitter: CPUParticles3D = dust._pool[0]
	assert_true(emitter.emitting)
	assert_lt(emitter.global_position.z, visual.global_position.z)

	first.state = Army.State.IDLE
	visuals = {next.id: visual}
	dust.update(layer, visuals, 0.1)
	assert_eq(dust._assigned, [next.id])
	assert_same(dust._pool[0], emitter)
	visual.position.z = -450.0
	dust.update(layer, visuals, 0.1)
	assert_false(emitter.emitting, "distant march is culled")

	visual.position.z = 0.0
	dust.update(layer, visuals, 0.1)
	assert_true(emitter.emitting)
	Settings.set_option("graphics_quality", Settings.GraphicsQuality.LOW)
	dust.update(layer, visuals, 0.0)
	assert_false(emitter.emitting, "Low disables existing trails")
	assert_false(emitter.visible)
	Game.paused = true

extends GutTest

const TOWN_SCENE := preload("res://scenes/art/town.tscn")
const BUILDING_SCENE := preload("res://scenes/art/building.tscn")
const FIELD_SCENE := preload("res://scenes/art/field_plot.tscn")
const TownVisual := preload("res://scripts/world/town_visual.gd")

var _town: Town


func before_each() -> void:
	Game.new_game(154)
	Game.paused = true
	Game.ai_enabled = false
	_town = Game.player_town()


func after_each() -> void:
	ModelLibrary.reload()
	Game.paused = false


func _site() -> Node3D:
	var site: Node3D = TOWN_SCENE.instantiate()
	add_child_autofree(site)
	return site


func _scaffold(site: Node3D, target: String) -> ConstructionSite:
	return site.get_node_or_null("Content/Construction/" + target.replace(":", "_")) as ConstructionSite


func test_queued_foundation_rises_and_clears_on_completion() -> void:
	var site: Node3D = _site()
	var plot: int = _town.free_plot_for("woodcutter")
	var target: String = Town.plot_target(plot)
	var completions: int = Sfx.construction_completions
	var pads: MultiMeshInstance3D = site.get_node("Content/EmptyPlotPads")
	var before: int = pads.multimesh.visible_instance_count
	assert_true(Game.request_build(_town.id, plot, "woodcutter"))
	var scaffold: ConstructionSite = _scaffold(site, target)
	assert_not_null(scaffold)
	assert_not_null(scaffold.get_node_or_null("Foundation"))
	var frame: Node3D = scaffold.get_node("Frame")
	var start_height: float = frame.scale.y
	var duration: float = float(_town.queue[0]["time_total"])
	Game.step(duration / 2.0)
	await wait_process_frames(2)
	assert_gt(frame.scale.y, start_height)
	assert_lt(frame.scale.y, 1.0)
	Game.step(duration / 2.0 + 0.01)
	assert_null(_scaffold(site, target))
	assert_not_null(site.get_node_or_null("Content/Plot%d/FieldPlot" % plot))
	assert_eq(pads.multimesh.visible_instance_count, before - 1)
	assert_eq(Sfx.construction_completions, completions + 1)
	assert_gt(Sfx.construction_complete_stream.data.size(), 0)


func test_existing_jobs_are_visible_and_cancelling_leaves_other_work_in_place() -> void:
	var fields: Array[int] = _town.outside_plots()
	assert_true(Game.request_build(_town.id, fields[0], "farm"))
	assert_true(Game.request_build(_town.id, fields[1], "woodcutter"))
	var site: Node3D = _site()
	var remaining: ConstructionSite = _scaffold(site, Town.plot_target(fields[1]))
	assert_not_null(remaining)
	assert_true(Game.cancel_upgrade(_town.id, 0))
	assert_null(_scaffold(site, Town.plot_target(fields[0])))
	assert_same(_scaffold(site, Town.plot_target(fields[1])), remaining)


func test_hall_upgrade_replaces_its_art_and_plays_upgrade_cue() -> void:
	var site: Node3D = _site()
	var first_hall: Node3D = site.get_node("Content/TownHall")
	assert_null(first_hall.get_node_or_null("HallGrowth"))
	var upgrades: int = Sfx.construction_upgrades
	for expected_level: int in [2, 3]:
		_town.stock = {"wood": 3000.0, "stone": 3000.0, "iron": 3000.0, "grain": 100.0, "gold": 1000}
		assert_true(Game.request_upgrade(_town.id, "town_hall"))
		var scaffold: ConstructionSite = _scaffold(site, "town_hall")
		assert_not_null(scaffold)
		assert_null(scaffold.get_node_or_null("Foundation"), "Existing buildings stay under upgrade scaffolding")
		Game.step(Town.level_time("town_hall", expected_level) + 0.01)
		assert_null(_scaffold(site, "town_hall"))
		var hall: Node3D = site.get_node("Content/TownHall")
		assert_eq(int(hall.get("level")), expected_level)
		assert_not_null(hall.get_node_or_null("HallGrowth/WestTower"))
		assert_eq(hall.has_node("HallGrowth/EastTower"), expected_level == 3)
	assert_eq(Sfx.construction_upgrades, upgrades + 2)
	assert_gt(Sfx.construction_upgrade_stream.data.size(), 0)


func test_wall_levels_choose_real_tier_assets_and_preserve_breaches() -> void:
	for level: int in range(4):
		for part: String in ["segment", "tower", "gate"]:
			var id: String = TownVisual.wall_model_id(part, level)
			assert_eq(id, "wall_%s_t%d" % [part, maxi(1, level)])
			assert_true(ModelLibrary.has_model(id), id + " imports")
	_town.levels["wall"] = 2
	var site: Node3D = _site()
	var hall: Node3D = site.get_node("Content/TownHall")
	var gate: Node3D = site.get_node("Content/Walls/Gatehouse/Gate")
	assert_eq(gate.get_meta("model_id"), "wall_gate_t2", "The tier uses Wall 2 even with Town Hall 1")
	_town.levels["wall"] = 3
	Game.build_finished.emit(_town.id, "wall", 3)
	gate = site.get_node("Content/Walls/Gatehouse/Gate")
	assert_eq(gate.get_meta("model_id"), "wall_gate_t3")
	_town.breach = "wall"
	Game.walls_changed.emit(_town.id)
	assert_not_null(site.get_node_or_null("Content/Walls/Gatehouse/WallBreach"))
	assert_not_null(site.get_node_or_null("Content/Walls/Gatehouse/GateBroken"))
	assert_same(site.get_node("Content/TownHall"), hall, "Wall changes preserve other visuals")


func test_repair_scaffold_and_aftermath_follow_burned_state() -> void:
	var plot: int = _town.free_plot_for("woodcutter")
	_town.plots[plot]["building"] = "woodcutter"
	_town.plots[plot]["level"] = 1
	var site: Node3D = _site()
	var path: String = "Content/Plot%d" % plot
	var target: String = Town.plot_target(plot)
	var field: Node3D = site.get_node(path + "/FieldPlot")
	assert_true(bool(field.get("producing")))
	assert_not_null(field.find_child("ChimneyTop", true, false))
	var graphical: bool = DisplayServer.get_name() != "headless"
	assert_eq(field.has_node("ChimneySmoke"), graphical)
	_town.plots[plot]["burned"] = true
	Game.fields_changed.emit(_town.id)
	assert_not_null(site.get_node_or_null(path + "/Rubble"))
	assert_not_null(site.get_node_or_null(path + "/FieldPlot/Fire"))
	assert_null(site.get_node_or_null(path + "/FieldPlot/ChimneySmoke"))
	assert_null(_scaffold(site, target))
	assert_true(Game.request_repair(_town.id, plot))
	assert_true(_scaffold(site, target).repair)
	assert_true(Game.cancel_upgrade(_town.id, 0))
	assert_null(_scaffold(site, target))
	assert_not_null(site.get_node_or_null(path + "/Rubble"))
	assert_true(Game.request_repair(_town.id, plot))
	var upgrades: int = Sfx.construction_upgrades
	var completions: int = Sfx.construction_completions
	Game.step(_town.repair_time(plot) + 0.01)
	assert_null(_scaffold(site, target))
	assert_null(site.get_node_or_null(path + "/Rubble"))
	assert_null(site.get_node_or_null(path + "/FieldPlot/Fire"))
	assert_eq(site.has_node(path + "/FieldPlot/ChimneySmoke"), graphical)
	assert_eq(Sfx.construction_completions, completions + 1)
	assert_eq(Sfx.construction_upgrades, upgrades, "A repair is a completion cue, not an upgrade cue")


func test_an_upgrade_finishing_on_a_burned_plot_keeps_the_damage() -> void:
	_town.levels["town_hall"] = 2
	_town.stock = {"wood": 300.0, "stone": 300.0, "iron": 300.0, "grain": 100.0, "gold": 1000}
	var plot: int = _town.free_plot_for("woodcutter")
	_town.plots[plot]["building"] = "woodcutter"
	_town.plots[plot]["level"] = 1
	var site: Node3D = _site()
	var target: String = Town.plot_target(plot)
	var upgrades: int = Sfx.construction_upgrades
	assert_true(Game.request_upgrade(_town.id, target))
	_town.plots[plot]["burned"] = true
	Game.fields_changed.emit(_town.id)
	Game.step(Town.level_time("woodcutter", 2) + 0.01)
	assert_null(_scaffold(site, target))
	assert_not_null(site.get_node_or_null("Content/Plot%d/Rubble" % plot))
	assert_eq(Sfx.construction_upgrades, upgrades + 1)


func test_ambient_pool_is_fixed_and_headless_skips_actors() -> void:
	var site: Node3D = _site()
	var life: TownLife = site.get_node("Content/TownLife")
	var expected: int = 0 if DisplayServer.get_name() == "headless" else TownLife.MAX_ACTORS
	assert_eq(life.get_child_count(), expected)
	var actors: Array[Node] = life.get_children()
	life.configure(Color.BLUE, PackedFloat32Array([0.8, 1.6, 2.4, 3.2]), 1.8, false)
	assert_eq(life.get_children(), actors, "Changing routes reuses the existing pool")
	assert_eq(life.is_processing(), expected > 0)


func test_level_variant_is_used_when_available() -> void:
	ModelLibrary.set_model("bld_sawmill_l2", ModelLibrary.path_for("bld_foundry"))
	var building: Node3D = BUILDING_SCENE.instantiate()
	building.set("building_id", "sawmill")
	building.set("level", 2)
	add_child_autofree(building)
	assert_eq(building.get_child(0).get_meta("model_id"), "bld_sawmill_l2")


func test_smoke_is_attached_to_working_chimneys_and_wind_to_crops() -> void:
	var active: Node3D = BUILDING_SCENE.instantiate()
	active.set("building_id", "foundry")
	active.set("producing", true)
	add_child_autofree(active)
	var chimney: Node3D = active.find_child("ChimneyTop", true, false)
	assert_not_null(chimney)
	var idle: Node3D = BUILDING_SCENE.instantiate()
	idle.set("building_id", "foundry")
	add_child_autofree(idle)
	assert_null(idle.get_node_or_null("ChimneySmoke"))
	var field: Node3D = FIELD_SCENE.instantiate()
	add_child_autofree(field)
	var crops: MeshInstance3D = field.find_child("Crops", true, false)
	assert_not_null(crops)
	if DisplayServer.get_name() != "headless":
		var smoke: CPUParticles3D = active.get_node("ChimneySmoke")
		assert_true(smoke.emitting)
		assert_eq(smoke.global_position, chimney.global_position)
		assert_true(crops.material_override is ShaderMaterial)


func test_cancelled_scaffold_is_reused_on_a_plot_with_the_same_footprint() -> void:
	var site: Node3D = _site()
	var plots: Array[int] = _town.outside_plots()
	var first: String = Town.plot_target(plots[0])
	var next: String = Town.plot_target(plots[1])
	assert_true(Game.request_build(_town.id, plots[0], "farm"))
	var scaffold: ConstructionSite = _scaffold(site, first)
	assert_not_null(scaffold)
	assert_eq(scaffold.get_node("Frame").get_child_count(), 1, "frame is a single mesh")
	assert_true(Game.cancel_upgrade(_town.id, 0))
	assert_null(_scaffold(site, first))
	assert_false(scaffold.visible)
	assert_false(scaffold.is_processing())
	assert_true(Game.request_build(_town.id, plots[1], "woodcutter"))
	assert_same(_scaffold(site, next), scaffold)
	assert_true(scaffold.visible)
	assert_eq(scaffold.position, TownVisual.plot_pos(_town, plots[1]))

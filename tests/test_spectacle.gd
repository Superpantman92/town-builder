extends GutTest

const MAIN := preload("res://scenes/main.tscn")
const FIELD := preload("res://scenes/art/field_plot.tscn")
const MAP := preload("res://scripts/ui/minimap.gd")

var _reduced_motion: bool


func before_each() -> void:
	_reduced_motion = Settings.reduce_motion
	Settings.reduce_motion = false
	Game.new_game(207, "normal")
	Game.paused = true
	Game.ai_enabled = false


func after_each() -> void:
	Settings.reduce_motion = _reduced_motion
	Game.paused = false
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.match_over = false


func test_wonder_stage_boundaries_and_mesh_growth() -> void:
	assert_eq(WonderModels.stage_at(-0.1, false), WonderModels.Stage.FOUNDATION)
	assert_eq(WonderModels.stage_at(0.32, false), WonderModels.Stage.FOUNDATION)
	assert_eq(WonderModels.stage_at(1.0 / 3.0, false), WonderModels.Stage.SCAFFOLD)
	assert_eq(WonderModels.stage_at(2.0 / 3.0, false), WonderModels.Stage.HALF)
	assert_eq(WonderModels.stage_at(1.0, false), WonderModels.Stage.HALF)
	assert_eq(WonderModels.stage_at(0.0, true), WonderModels.Stage.COMPLETE)
	for wonder: String in LateGame.wonder_ids():
		for distant: bool in [false, true]:
			var last_height: float = 0.0
			for stage: WonderModels.Stage in [WonderModels.Stage.FOUNDATION, WonderModels.Stage.SCAFFOLD,
					WonderModels.Stage.HALF, WonderModels.Stage.COMPLETE]:
				var mesh: Mesh = WonderModels.mesh_for(wonder, stage, distant)
				assert_gt(mesh.get_aabb().end.y, last_height, wonder)
				assert_same(mesh, WonderModels.mesh_for(wonder, stage, distant))
				assert_eq(mesh.get_surface_count(), 1)
				last_height = mesh.get_aabb().end.y


func test_wonder_display_reuses_site_and_celebrates_new_completion_once() -> void:
	var layer := WonderLayer.new()
	add_child_autofree(layer)
	watch_signals(layer)
	var project: Dictionary = Game.late_game.start(Game.PLAYER_TOWN, "cathedral", Game.PLAYER_TOWN, Game.clock)
	Game.late_game_changed.emit()
	var site: WonderLayer.Site = layer._sites[Game.PLAYER_TOWN]
	assert_eq(site.stage, WonderModels.Stage.FOUNDATION)
	project["stages"] = 1
	Game.late_game_changed.emit()
	assert_same(site, layer._sites[Game.PLAYER_TOWN])
	assert_eq(site.stage, WonderModels.Stage.SCAFFOLD)
	Game.late_game.projects.clear()
	Game.late_game.built["cathedral"] = Game.PLAYER_TOWN
	Game.late_game_event.emit({"kind": "wonder_built", "owner": Game.PLAYER_TOWN})
	Game.late_game_event.emit({"kind": "wonder_built", "owner": Game.PLAYER_TOWN})
	layer._process(0.5)
	assert_eq(site.stage, WonderModels.Stage.COMPLETE)
	assert_true(site.cloth.visible)
	assert_signal_emit_count(layer, "completed", 1)
	assert_eq(layer._ceremonies.size(), 0)
	layer._process(WonderLayer.CEREMONY_SECONDS)
	assert_false(layer._beam.visible)
	assert_almost_eq(site.cloth.scale.y, 1.0, 0.01)
	var restored := WonderLayer.new()
	add_child_autofree(restored)
	assert_eq(restored._sites[Game.PLAYER_TOWN].stage, WonderModels.Stage.COMPLETE)
	assert_eq(restored._ceremonies.size(), 0)


func test_crisis_signals_apply_and_clear_town_effects() -> void:
	var layer := CrisisLayer.new()
	add_child_autofree(layer)
	var field: Node3D = FIELD.instantiate()
	add_child_autofree(field)
	var famine: Dictionary = Game.start_crisis("famine")
	assert_false(famine.is_empty())
	assert_eq(layer.active_kind, "famine")
	var dust: MeshInstance3D = layer._dry_ground[Game.PLAYER_TOWN]
	assert_true(dust.visible)
	assert_true(field._withered)
	Game._late_end_crisis()
	assert_eq(layer.active_kind, "")
	assert_false(dust.visible)
	assert_false(field._withered)
	Game.start_crisis("famine")
	assert_same(dust, layer._dry_ground[Game.PLAYER_TOWN])
	Game._late_end_crisis()

	Game.player_town().population = 200
	Game.start_crisis("revolt")
	assert_true(layer._revolt.visible)
	assert_eq(layer._crowd.multimesh.instance_count, 9)
	assert_eq(layer.affected_town, Game.PLAYER_TOWN)
	assert_eq(layer._revolt.position, Game.roads.position_of(Game.PLAYER_TOWN))
	Game._late_end_crisis()
	assert_false(layer._revolt.visible)

	Game.crowns.current = {"player": 8, "baron": 3}
	Game.start_crisis("succession")
	assert_eq(layer.affected_town, Game.PLAYER_TOWN)
	assert_true(layer._pretenders.visible)
	Game._late_end_crisis()
	assert_false(layer._pretenders.visible)


func test_invasion_uses_the_foreign_standard_in_world_and_minimap() -> void:
	var layer := CrisisLayer.new()
	add_child_autofree(layer)
	var crisis: Dictionary = Game.start_crisis("invasion")
	assert_false(crisis.is_empty())
	var host: Army = Game.army(int(crisis["army"]))
	assert_true(CrisisLayer.is_foreign(host))
	assert_eq(MAP.army_color(host), CrisisLayer.FOREIGN_COLOR)
	assert_not_null(layer._smoke)
	var origin: Vector3 = Game.roads.position_of(host.origin)
	assert_gt(layer._smoke.position.distance_to(origin), 0.0)
	var restored := CrisisLayer.new()
	add_child_autofree(restored)
	assert_eq(restored.active_kind, "invasion")
	assert_eq(restored._smoke.position, layer._smoke.position)
	Game._late_end_crisis()
	assert_eq(layer.active_kind, "")
	assert_false(layer._smoke.emitting)


func test_royal_title_events_show_distinct_crests() -> void:
	var main: Node3D = MAIN.instantiate()
	add_child_autofree(main)
	var ceremony: TitleCeremony = main.title_ceremony
	Game.clock = 1000.0
	Game.crowns.current = {"player": 8, "baron": 8}
	assert_true(Game.claim_title("player", "marshal"))
	assert_true(ceremony.visible)
	assert_eq(ceremony._icon.texture, UiTheme.icon("title_marshal"))
	var player_crest: TextureRect = main.arc_hud.standings.get_node("Crowns_player/Icon")
	assert_eq(player_crest.texture, UiTheme.icon("title_marshal"))
	Game.clock += LateGame.rule("title_rules", "min_hold_s", 180.0) + 1.0
	assert_true(Game.contest_title("baron", "marshal"))
	ceremony._show_next()
	assert_eq(ceremony._heading.text, "Royal title contested")


func test_photo_entry_hides_hud_and_exit_restores_view_and_pause_menu() -> void:
	var main: Node3D = MAIN.instantiate()
	add_child_autofree(main)
	var rig: CameraRig = main.camera_rig
	var hud: CanvasLayer = main.get_node("UI")
	var menu: Control = main.ui.menu_popup
	var pause_layer: CanvasLayer = menu.get_parent()
	var advisor_layer: CanvasLayer = main.ui.get_node("AdvisorLayer")
	advisor_layer.hide()
	Game.paused = false
	menu.open()
	var photo_button: Button = menu.find_child("PhotoButton", true, false)
	var pose: Transform3D = rig.camera.global_transform
	var cull_mask: int = rig.camera.cull_mask
	var clock: float = Game.clock
	photo_button.pressed.emit()
	var photo: PhotoMode = main.photo_mode
	assert_true(photo.active)
	assert_false(hud.visible)
	assert_false(pause_layer.visible)
	assert_true(Game.paused)
	assert_true(rig.presentation_active)
	assert_eq(rig.camera.cull_mask & WorldDetail.HUD_LAYER, 0)
	photo._move(Vector3.RIGHT * 10.0)
	var slider: HSlider = photo.find_child("TimeOfDay", true, false)
	var previous_light: float = main.atmosphere.applied["sun"]
	slider.value = 720.0
	assert_ne(float(main.atmosphere.applied["sun"]), previous_light)
	assert_eq(Game.clock, clock)
	var back: Button = photo.find_child("ExitPhoto", true, false)
	back.pressed.emit()
	assert_true(hud.visible)
	assert_true(pause_layer.visible)
	assert_false(advisor_layer.visible)
	assert_true(menu.visible)
	assert_true(Game.paused)
	assert_false(photo.active)
	assert_false(rig.presentation_active)
	assert_eq(rig.camera.global_transform, pose)
	assert_eq(rig.camera.cull_mask, cull_mask)
	assert_eq(main.atmosphere._preview_phase, -1.0)
	menu.hide()
	assert_false(Game.paused)


func test_skip_intro_restores_hud_and_resumes_the_mission() -> void:
	var mission: Dictionary = Campaign.missions()[0]
	assert_true(Game.start_campaign(mission["id"]))
	var main: Node3D = MAIN.instantiate()
	add_child_autofree(main)
	var intro: CampaignCinematic = main.campaign_cinematic
	var hud: CanvasLayer = main.get_node("UI")
	assert_true(intro.active)
	assert_false(hud.visible)
	assert_true(Game.paused)
	var narration: Label = intro.find_child("Narration", true, false)
	assert_eq(narration.text, String(mission["briefing"]))
	var at: Vector3 = main.camera_rig.camera.global_position
	intro._process(3.5)
	assert_ne(main.camera_rig.camera.global_position, at)
	var skip_button: Button = intro.find_child("SkipCinematic", true, false)
	skip_button.pressed.emit()
	assert_false(intro.active)
	assert_true(hud.visible)
	assert_false(Game.paused)
	assert_false(main.camera_rig.presentation_active)
	assert_almost_eq(main.camera_rig.camera.fov, 30.0, 0.01)


func test_skip_story_and_loaded_missions_do_not_replay_intro() -> void:
	var mission: Dictionary = Campaign.missions()[0]
	for loaded: bool in [false, true]:
		assert_true(Game.start_campaign(mission["id"], not loaded))
		Game.loaded_from_save = loaded
		var main: Node3D = MAIN.instantiate()
		add_child(main)
		assert_false(main.campaign_cinematic.active)
		main.free()

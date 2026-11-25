extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const PLOT: Vector3 = Vector3(-7.5, 2.2, 9.5)

var town: Town
var player: Player


func before_each() -> void:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	player = main.get_node("Player") as Player
	town.set_physics_process(false)
	player.set_physics_process(false)


func test_the_hall_board_builds_and_opens_the_barracks() -> void:
	var board: BuildBoard = town.get_node("BuildBoard") as BuildBoard
	var control: BuildBoardControl = board.control_for(BuildingRecipe.BARRACKS)
	assert_not_null(control)
	assert_null(town.get_node_or_null("Barracks"))
	assert_eq(control.recipe.plank_cost, 20)
	assert_eq(control.recipe.slab_cost, 15)
	assert_true(town.perimeter.is_inside_perimeter(town.rally_point.global_position))
	assert_false(town.perimeter.is_inside_perimeter(town.attack_flag.global_position))
	assert_gt(town.attack_flag.global_position.x, 2.58, "The flag stands off the bank road")
	var rally_plot: Vector3 = town.rally_point.global_position + Vector3(1.4, 0.0, -0.5)
	assert_string_contains(town.placement_problem(control.recipe, rally_plot, 0.0), "rally")
	town.sim.deposit_planks_at_hub(21)
	town.sim.deposit_slabs_at_hub(15)
	control.interact(player)
	town.placer.set_pose(PLOT, PI)
	assert_eq(town.placer.confirm(player), Town.PlaceStatus.PLACED)
	if town.sites.is_empty():
		return
	assert_eq(town.sim.hub_planks, 1)
	assert_eq(town.sim.hub_slabs, 0)
	var site: ConstructionSite = town.sites[0]
	var barracks: Barracks = site.model as Barracks
	assert_null(barracks.roster, "Recruitment stays closed while under construction")
	site.record.add_work(site.record.recipe.foundation_seconds)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FRAME)
	site.record.add_work(site.record.recipe.frame_seconds)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.RISING)
	site.record.add_work(site.record.recipe.rise_seconds)
	assert_eq(barracks.get_parent(), town)
	assert_not_null(barracks.roster)
	assert_eq(town.built_count(BuildingRecipe.BARRACKS), 1)
	assert_eq(town.build_status(control.recipe), Town.BuildStatus.ALREADY_BUILT)


func test_recruitment_control_reports_failure_and_summary_tracks_roster() -> void:
	var barracks: Barracks = town.spawn_finished_building(BuildingRecipe.BARRACKS, PLOT, PI) as Barracks
	var button: BarracksControl = barracks.get_node("RecruitmentBoard/Foot") as BarracksControl
	var feedback: Label3D = barracks.get_node("RecruitmentBoard/Feedback") as Label3D
	var totals: Label3D = barracks.get_node("ArmySummary/Totals") as Label3D
	assert_true(Interactable.supports(button))
	assert_true(button.can_interact(player))
	assert_string_contains(button.prompt_text(player), "10 gold + 1 sword")
	button.interact(player)
	assert_string_contains(feedback.text, "treasury gold")
	assert_string_contains(totals.text, "0/12")
	town.sim.add_gold(10)
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.SWORD)
	button.interact(player)
	assert_string_contains(feedback.text, "recruited")
	assert_string_contains(totals.text, "Foot 1")
	assert_string_contains(totals.text, "1/12")
	barracks.roster.remove(0)
	assert_string_contains(totals.text, "Foot 0")
	assert_string_contains(totals.text, "0/12")

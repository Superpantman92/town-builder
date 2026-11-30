extends GutTest
## Issue #232: an army standing on a town plot or wall tile must not steal the
## click. Plot / wall selection wins inside the player's town; the army is
## still picked on the Town Hall square and outside the town.

const TownVisual: GDScript = preload("res://scripts/world/town_visual.gd")


func before_each() -> void:
	Game.new_game(3)
	Game.ai_enabled = false


func _main() -> Node3D:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	return main


## Parks a player army's visual on `ground` so army_at() would pick it there.
func _army_on(main: Node3D, ground: Vector3) -> Army:
	var a: Army = ActionCatalog.primary_army()
	if a == null:
		Game.player_town().units = {"footman": 4}
		a = Game.create_army("player", {"footman": 2})
	main.armies.sync()
	var v: Node3D = main.armies.visuals[a.id]
	v.position = Vector3(ground.x, v.position.y, ground.z)
	assert_eq(main.armies.army_at(ground), a.id, "the army sits under the cursor")
	return a


func test_plot_under_an_army_can_still_be_selected() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var site: Node3D = main.world.sites["player"]
	var pt: Town = Game.player_town()
	var ground: Vector3 = site.to_global(TownVisual.plot_pos(pt, 0))
	_army_on(main, ground)
	var sel: Dictionary = main.selection_at(ground)
	assert_eq(sel["kind"], "plot")
	assert_eq(sel["target"], "plot:0")
	# An outside field plot too.
	var out: int = pt.outside_plots()[0]
	var field: Vector3 = site.to_global(TownVisual.plot_pos(pt, out))
	_army_on(main, field)
	assert_eq(main.selection_at(field)["target"], Town.plot_target(out))


func test_wall_tile_under_an_army_can_still_be_selected() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var site: Node3D = main.world.sites["player"]
	var pt: Town = Game.player_town()
	# Find a wall-ring point that is not a plot.
	var wall: Vector3 = Vector3.INF
	for step: int in 72:
		var ang: float = TAU * float(step) / 72.0
		var local := Vector3(cos(ang), 0, sin(ang)) * (TownVisual.WALL_RADIUS + 0.5)
		if TownVisual.target_at(pt, local) == "wall":
			wall = site.to_global(local)
			break
	assert_ne(wall, Vector3.INF, "found a wall tile")
	_army_on(main, wall)
	assert_eq(main.selection_at(wall)["target"], "wall")


func test_army_still_wins_on_the_town_hall_square_and_click_selects_plot() -> void:
	var main: Node3D = _main()
	await wait_process_frames(2)
	var centre: Vector3 = Game.roads.position_of("player") + Vector3(0, 0, 0.5)
	var a: Army = _army_on(main, centre)
	assert_eq(int(main.selection_at(centre).get("army", -1)), a.id)
	# Full click path: the click on a plot under the army selects the plot.
	var site: Node3D = main.world.sites["player"]
	var ground: Vector3 = site.to_global(TownVisual.plot_pos(Game.player_town(), 1))
	_army_on(main, ground)
	main.ui.select(main.selection_at(ground))
	assert_eq(main.ui.selection.get("target", ""), "plot:1")
	assert_true(main.ui.buttons.has("build"))

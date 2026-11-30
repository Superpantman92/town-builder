extends GutTest
## Issue #144: one early-game army, training only at military buildings,
## the two-button town centre, Space selects the army, and the Military
## Intelligence research that unlocks splitting.

var town: Town


func before_each() -> void:
	# Legacy garrison rules (issue #191 always-assigned troops are in test_allies.gd).
	Game.new_game(7)
	Game.allow_loose_units = true
	Game.paused = true
	Game.ai_enabled = false
	town = Game.player_town()
	town.units = {"footman": 10}
	town.away = {}
	town.training.clear()
	for r: String in Defs.RESOURCE_IDS:
		town.stock[r] = 10000.0
	town.set_level("military", 1)
	Game.armies.clear()
	Game.warnings.clear()


func after_all() -> void:
	Game.paused = false


func _step_for(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		var h: float = minf(0.1, left)
		Game.step(h)
		left -= h


func _sel_of(b: String) -> Dictionary:
	return ActionCatalog.sel_building("player", Town.plot_target(town.plots_of(b)[0]))


func _unlock() -> void:
	town.research[Game.MILITARY_INTEL] = 1


# --- Single army ------------------------------------------------------------

func test_locked_research_allows_exactly_one_formed_army() -> void:
	assert_false(Game.multi_army_unlocked("player"))
	assert_eq(Game.army_cap("player"), 1)
	var a: Army = Game.create_army("player", {"footman": 4})
	assert_not_null(a, "the first army forms")
	assert_null(Game.create_army("player", {"footman": 2}), "no second army")
	assert_eq(Game.create_block_reason("player", {"footman": 2}), Game.NEEDS_MILITARY_INTEL)
	assert_null(Game.split_army(a.id, {"footman": 2}), "Split refused")
	var sel: Dictionary = ActionCatalog.sel_army(a.id)
	assert_eq(ActionCatalog.disabled_reason(sel, "split"), "Needs Military Intelligence")
	assert_eq(ActionCatalog.disabled_reason(_sel_of("military"), "new_army"), "Needs Military Intelligence")
	assert_eq(ActionCatalog.run(_sel_of("military"), "new_army"), "blocked")
	assert_eq(Game.armies_of_town("player").size(), 1)


func test_ai_lords_are_not_gated() -> void:
	var baron: Town = Game.town("baron")
	baron.units = {"footman": 10}
	assert_true(Game.multi_army_unlocked("baron"))
	assert_not_null(Game.create_army("baron", {"footman": 3}))
	assert_not_null(Game.create_army("baron", {"footman": 3}), "AI keeps its normal cap")


func test_recruits_join_the_one_army_in_town_and_never_the_garrison() -> void:
	var a: Army = Game.create_army("player", {"footman": 2})
	town.train_spawn_to = "garrison"
	assert_eq(Game.default_spawn_to("player"), str(a.id), "garrison is never the early default")
	assert_true(Game.request_training("player", "footman", 1, "garrison"), "a garrison request still trains")
	assert_eq(String(Military.queue_of(town, "military").back()["spawn_to"]), str(a.id), "...but joins the army")
	assert_true(Game.request_training("player", "bowman", 1))
	_step_for(Military.unit_train_time(town, "bowman") + 4.1)
	assert_eq(int(a.units.get("footman", 0)), 3, "footman joined at once")
	assert_eq(int(a.units.get("bowman", 0)), 1, "the archer joined the same army")
	assert_eq(Game.armies_of_town("player").size(), 1, "no new named group on spawn")


func test_first_recruits_form_the_army_then_later_ones_join_it() -> void:
	town.units = {}
	assert_true(Game.request_training("player", "footman", 2))
	_step_for(Military.unit_train_time(town, "footman") * 2.0 + 0.2)
	var formed: Array[Army] = Game.armies_of_town("player")
	assert_eq(formed.size(), 1, "one army, never two")
	assert_eq(Town.count_units(formed[0].units), 2)


func test_recruits_walk_to_the_army_when_it_is_away() -> void:
	var a: Army = Game.create_army("player", {"footman": 4})
	assert_true(Game.issue_order(a.id, Army.Order.RAID, "baron"))
	assert_true(Game.request_training("player", "footman", 1))
	_step_for(Military.unit_train_time(town, "footman") + 0.1)
	var walkers: Array[Army] = Game.armies_of("player").filter(
		func(x: Army) -> bool: return x.reinforce_target == a.id)
	assert_eq(walkers.size(), 1, "an unnamed walker heads for the army")
	assert_eq(walkers[0].name, "", "not a second commandable army")
	assert_eq(Game.armies_of_town("player").size(), 1)
	var guard: int = 0
	while Game.armies.has(walkers[0]) and guard < 4000:
		Game.step(0.2)
		guard += 1
	assert_eq(int(a.units.get("footman", 0)), 5, "merged on arrival")


# --- Training only at military buildings ------------------------------------

func test_town_centre_and_empty_hud_have_no_train() -> void:
	assert_false(ActionCatalog.actions_for(ActionCatalog.sel_site("player")).has("train"))
	assert_false(ActionCatalog.actions_for(ActionCatalog.sel_none()).has("train"))
	assert_false(ActionCatalog.actions_for(ActionCatalog.sel_none()).has("new_army"))
	assert_eq(ActionCatalog.run(ActionCatalog.sel_site("player"), "train"), "blocked")
	assert_eq(ActionCatalog.run(_sel_of("military"), "train"), "modal:train")


func test_request_training_needs_the_right_building() -> void:
	assert_false(Game.request_training("player", "catapult", 1, "", "military"), "Military cannot queue a catapult")
	assert_false(Game.request_training("player", "footman", 1, "", "siege_workshop"), "no footman from the Siege Workshop")
	assert_true(Game.request_training("player", "bowman", 1, "", "military"))
	assert_true(Game.request_training("player", "footman", 1, "", "military"))
	assert_false(Game.request_training("player", "catapult", 1), "no Siege Workshop, no catapult")


func test_train_screen_from_the_military_offers_every_ground_unit() -> void:
	var tab := preload("res://scripts/ui/military_tab.gd").new()
	tab.section = "train"
	add_child_autofree(tab)
	tab.building_filter = ActionCatalog.train_building(_sel_of("military"))
	assert_eq(tab.building_filter, "military")
	tab.refresh()
	for b: String in tab._sections:
		assert_eq((tab._sections[b] as Control).visible, b == "military", b)
	assert_false(tab.train("catapult", 1), "a catapult is refused here")
	assert_true(tab.train("footman", 1))
	assert_true(tab.train("bowman", 1))
	assert_string_contains(tab._army_label.text, "No army yet")
	assert_false(tab._spawn_row.visible, "no Spawn to early")


# --- Town centre ---------------------------------------------------------------

func test_town_centre_is_build_population_and_upgrade() -> void:
	assert_eq(ActionCatalog.actions_for(ActionCatalog.sel_site("player")), ["build_population", "upgrade", "trade"] as Array[String])
	for id: String in ["build", "research", "place_trade", "diplomacy", "new_army", "defend_walls"]:
		assert_false(ActionCatalog.actions_for(ActionCatalog.sel_site("player")).has(id), id)


func test_build_population_spends_grain_and_is_blocked_when_short() -> void:
	var cost: float = float(Defs.econ("population")["grain_cost"])
	town.stock["grain"] = cost + 1.0
	var taxes: float = Economy.taxes(town)
	var pop_before: int = town.population
	var sel: Dictionary = ActionCatalog.sel_site("player")
	assert_eq(ActionCatalog.disabled_reason(sel, "build_population"), "")
	assert_eq(ActionCatalog.run(sel, "build_population"), "")
	assert_eq(town.population, pop_before + 1)
	assert_almost_eq(float(town.stock["grain"]), 1.0, 0.001)
	assert_almost_eq(Economy.taxes(town), taxes, 0.001, "citizens pay no silver tax")
	assert_almost_eq(Economy.population_bonus_full(town), float(Defs.econ("population")["bonus_per_pop"]), 0.0001, "a citizen adds production")
	assert_almost_eq(Economy.civilian_upkeep(town), float(Defs.econ("population")["grain_upkeep_per_min"]), 0.0001, "and eats grain")
	assert_string_contains(ActionCatalog.tooltip_text(sel, "build_population"), "+2%")
	assert_true(ActionCatalog.actions_for(sel).has("build_population"), "still on the town centre")
	assert_string_starts_with(ActionCatalog.disabled_reason(sel, "build_population"), "Short")
	assert_eq(ActionCatalog.run(sel, "build_population"), "blocked")
	assert_eq(town.population, pop_before + 1, "nothing bought while short")


# --- Selection ------------------------------------------------------------------

func test_primary_army_cycles_formed_armies() -> void:
	assert_null(ActionCatalog.primary_army())
	_unlock()
	var a: Army = Game.create_army("player", {"footman": 3})
	assert_eq(ActionCatalog.primary_army(), a)
	assert_eq(ActionCatalog.primary_army(a.id), a, "one army: always that army")
	var b: Army = Game.create_army("player", {"footman": 3})
	assert_eq(ActionCatalog.primary_army(), a, "the oldest first")
	assert_eq(ActionCatalog.primary_army(a.id), b, "then the next")
	assert_eq(ActionCatalog.primary_army(b.id), a, "and wraps")


func test_space_selects_and_focuses_the_army_and_return_stays_available() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	Game.paused = true
	Game.ai_enabled = false
	Game.player_town().units = {"footman": 6}
	var a: Army = Game.create_army("player", {"footman": 6})
	assert_true(Game.issue_order(a.id, Army.Order.RAID, "baron"))
	for i: int in 20:
		Game.step(0.5)
	assert_true(main.run_hotkey(KEY_SPACE))
	assert_eq(main.ui.selection["kind"], "own_army")
	assert_eq(int(main.ui.selection["army"]), a.id)
	var at: Vector3 = a.position(Game.roads)
	var cam: Vector3 = main.camera_rig.position
	assert_almost_eq(Vector2(cam.x, cam.z).distance_to(Vector2(at.x, at.z)), 0.0, 0.5, "camera centred on the army")
	assert_eq(a.order, Army.Order.RAID, "Space issues no order")
	assert_true(main.ui.buttons.has("return"), "Return is on the panel of a raiding army")
	assert_eq(ActionCatalog.disabled_reason(main.ui.selection, "return"), "", "recall is available")
	# The bigger banner: a click 6 units off still picks the army.
	main.armies.sync()
	var v: Node3D = main.armies.visuals[a.id]
	main.ui.deselect()
	# Offset away from the home town: plots and wall tiles win the click
	# there (issue #232).
	var away: Vector3 = v.position - Game.roads.position_of("player")
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.RIGHT
	var sel: Dictionary = main.selection_at(v.position + away * 6.0)
	assert_eq(int(sel.get("army", -1)), a.id, "6 units off is inside the click radius (was 4)")
	Game.paused = false


# --- Military Intelligence ---------------------------------------------------------

func test_military_intelligence_research_unlocks_split_within_the_cap() -> void:
	var a: Army = Game.create_army("player", {"footman": 6})
	assert_eq(Intel.research_block_reason(town, Game.MILITARY_INTEL), "Needs Military 2", "mid-game, not a start unlock")
	assert_eq(ActionCatalog.disabled_reason(_sel_of("military"), "research"), "Needs Blacksmith 1, Watchtower 2 or Military 2")
	town.set_level("watchtower", 3)
	assert_eq(Intel.research_block_reason(town, Game.MILITARY_INTEL), "Needs Military 2", "the Watchtower no longer researches it")
	town.set_level("watchtower", 0)
	town.set_level("military", 2)
	var mil: Dictionary = _sel_of("military")
	assert_eq(ActionCatalog.disabled_reason(mil, "research"), "", "the Military opens Research at level 2")
	assert_eq(ActionCatalog.run(mil, "research"), "modal:research")
	assert_true(Game.request_research("player", Game.MILITARY_INTEL))
	_step_for(Intel.research_time(Game.MILITARY_INTEL) + 0.5)
	assert_true(Intel.has_research(town, Game.MILITARY_INTEL))
	assert_true(Game.multi_army_unlocked("player"))
	assert_eq(Intel.town_level(town), 0, "it does not raise the intel level")
	var b: Army = Game.split_army(a.id, {"footman": 2})
	assert_not_null(b, "Split works now")
	assert_eq(Game.armies_of_town("player").size(), 2)
	assert_eq(Game.army_cap("player"), int(Defs.mil("army_cap_base")), "the normal cap applies on top")
	assert_null(Game.split_army(a.id, {"footman": 1}), "cap 2 still holds")


func after_each() -> void:
	Game.allow_loose_units = false

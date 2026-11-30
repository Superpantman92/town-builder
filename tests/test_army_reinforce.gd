extends GutTest
## Army auto-join, spawn-to routing and walking reinforcements (E3b).

var town: Town


func before_each() -> void:
	# Legacy garrison rules (issue #191 always-assigned troops are in test_allies.gd).
	Game.new_game(7)
	Game.allow_loose_units = true
	Game.paused = true
	Game.ai_enabled = false
	# Multi-army rules: Military Intelligence unlocks more than one army (#144).
	Game.player_town().research[Game.MILITARY_INTEL] = 1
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


func _form(n: int) -> Army:
	return Game.create_army("player", {"footman": n})


func _last_batch() -> Dictionary:
	return Military.queue_of(town, "military").back()


func _step_for(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		var h: float = minf(0.1, left)
		Game.step(h)
		left -= h


func test_single_army_auto_joins_instead_of_garrison() -> void:
	var a: Army = _form(2)
	assert_not_null(a)
	assert_true(Game.request_training("player", "footman", 1))
	assert_eq(String(_last_batch()["spawn_to"]), str(a.id), "one army is the default")
	_step_for(4.05)
	assert_eq(int(a.units.get("footman", 0)), 3, "the recruit joined the army")
	assert_eq(int(town.units.get("footman", 0)), 8, "not dumped into the garrison")
	assert_eq(int(town.away.get("footman", 0)), 3, "away books still hold the army")


func test_no_army_auto_creates_the_first_one() -> void:
	town.units = {}
	assert_true(Game.request_training("player", "footman", 1))
	assert_eq(String(_last_batch()["spawn_to"]), "", "auto while no army exists")
	_step_for(4.05)
	var formed: Array[Army] = Game.armies_of_town("player")
	assert_eq(formed.size(), 1, "the first trained unit forms the first army")
	assert_eq(formed[0].name, "1st Army")
	assert_eq(int(formed[0].units.get("footman", 0)), 1)
	assert_true(town.units.is_empty(), "the recruit did not stay loose in the garrison")
	assert_eq(int(town.away.get("footman", 0)), 1)


func test_spawn_to_routes_each_batch_and_garrison_stays_home() -> void:
	town.units = {"footman": 20}
	var a: Army = _form(3)
	var b: Army = _form(2)
	assert_true(Game.request_training("player", "footman", 1, str(a.id)))
	assert_eq(String(_last_batch()["spawn_to"]), str(a.id))
	assert_true(Game.request_training("player", "footman", 1, str(b.id)))
	assert_eq(String(_last_batch()["spawn_to"]), str(b.id))
	assert_eq(Game.default_spawn_to("player"), str(b.id), "last-used persists per town")
	assert_true(Game.request_training("player", "footman", 1, "garrison"))
	assert_eq(Game.default_spawn_to("player"), "garrison")
	# A batch queued without an explicit choice uses the persisted default.
	assert_true(Game.request_training("player", "footman", 1))
	assert_eq(String(_last_batch()["spawn_to"]), "garrison")
	_step_for(4.05)
	assert_eq(int(a.units.get("footman", 0)), 4, "batch A joined A")
	assert_eq(int(b.units.get("footman", 0)), 3, "batch B joined B")
	assert_eq(int(town.units.get("footman", 0)), 17, "both Garrison batches stayed in town")


func test_changing_spawn_to_does_not_reroute_queued_batches() -> void:
	town.units = {"footman": 20}
	var a: Army = _form(3)
	var b: Army = _form(2)
	assert_true(Game.request_training("player", "footman", 1, str(a.id)))
	assert_true(Game.request_training("player", "footman", 1, str(b.id)))
	_step_for(4.05)
	assert_eq(int(a.units.get("footman", 0)), 4)
	assert_eq(int(b.units.get("footman", 0)), 3)


func test_garrison_choice_keeps_recruits_in_town() -> void:
	var a: Army = _form(2)
	assert_true(Game.request_training("player", "footman", 1, "garrison"))
	_step_for(4.05)
	assert_eq(int(a.units.get("footman", 0)), 2, "the army is untouched")
	assert_eq(int(town.units.get("footman", 0)), 9)


func test_walking_reinforcement_joins_a_raiding_army() -> void:
	var a: Army = _form(4)
	assert_true(Game.issue_order(a.id, Army.Order.RAID, "baron"))
	assert_eq(a.state, Army.State.MARCHING)
	assert_true(Game.request_training("player", "footman", 1, str(a.id)))
	_step_for(4.05)
	var walkers: Array[Army] = Game.armies_of("player").filter(
		func(x: Army) -> bool: return x.reinforce_target == a.id)
	assert_eq(walkers.size(), 1, "a real unnamed army walks the road")
	var w: Army = walkers[0]
	assert_eq(w.name, "", "walkers do not count toward the formed-army cap")
	assert_eq(w.mode, Army.Mode.REINFORCE)
	assert_eq(w.state, Army.State.MARCHING)
	assert_gt(w.path.size(), 1, "it has a road path to the army")
	assert_true(Game.armies.has(w), "it is interceptable like any other army")
	assert_eq(Game.armies_of_town("player").size(), 1, "no extra cap slot used")
	var guard: int = 0
	while Game.armies.has(w) and guard < 4000:
		Game.step(0.2)
		guard += 1
	assert_false(Game.armies.has(w), "the walker merged on arrival")
	assert_eq(int(a.units.get("footman", 0)), 5, "the recruit joined the raider")


func test_fallback_when_destination_dies_before_completion() -> void:
	var a: Army = _form(2)
	assert_true(Game.request_training("player", "footman", 1, str(a.id)))
	assert_true(Game.disband_army(a.id), "the chosen army is gone before the batch pops")
	assert_true(Game.armies_of_town("player").is_empty())
	_step_for(4.05)
	assert_eq(int(town.units.get("footman", 0)), 11, "the recruit fell back to the garrison")
	assert_true(town.away.is_empty())
	assert_true(Game.armies_of_town("player").is_empty(), "no stale army is resurrected")


func test_walking_reinforcement_falls_back_when_target_dies() -> void:
	var a: Army = _form(4)
	assert_true(Game.issue_order(a.id, Army.Order.RAID, "baron"))
	assert_true(Game.request_training("player", "footman", 1, str(a.id)))
	_step_for(4.05)
	var walkers: Array[Army] = Game.armies_of("player").filter(
		func(x: Army) -> bool: return x.reinforce_target == a.id)
	assert_eq(walkers.size(), 1)
	var w: Army = walkers[0]
	# The target is destroyed on the road; its away books are cleared too.
	Game._remove_away(town, "player", a.units)
	Game._remove_army(a)
	_step_for(1.0)
	assert_false(Game.armies.has(w), "the walker resolved its fallback")
	assert_eq(int(town.units.get("footman", 0)), 7, "the recruit reached the garrison")
	assert_true(town.away.is_empty())


func test_train_panel_spawn_selector_appears_only_with_two_armies() -> void:
	town.units = {"footman": 20}
	var a: Army = _form(3)
	var tab := preload("res://scripts/ui/military_tab.gd").new()
	tab.town_id = "player"
	add_child_autofree(tab)
	tab.refresh()
	assert_false(tab._spawn_row.visible, "one army needs no selector")
	var b: Army = _form(2)
	tab.refresh()
	assert_true(tab._spawn_row.visible)
	assert_eq(tab._spawn_option.item_count, 3, "Garrison + two armies")
	assert_eq(String(tab._spawn_option.get_item_metadata(tab._spawn_option.selected)), str(a.id))
	tab._spawn_option.select(0)
	tab._on_spawn_selected(0)
	assert_eq(town.train_spawn_to, "garrison")
	assert_true(tab.train("footman", 1))
	assert_eq(String(_last_batch()["spawn_to"]), "garrison")
	assert_eq(str(b.id), str(Game.armies_of_town("player")[1].id))


func after_each() -> void:
	Game.allow_loose_units = false

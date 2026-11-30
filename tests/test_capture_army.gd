extends GutTest
## Issue #150: capturing a fort / town keeps the player's army. Design: the
## capturing army stays a selectable formed army, stationed in the captured
## site on Defend Walls (it garrisons it). Its units stay on the home town's
## away books, so the one-army rule, Space and the army picker stay valid.


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	Game.new_game(41)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		(Game.towns[id] as Town).units = {}
		(Game.towns[id] as Town).away = {}
	Game.armies.clear()
	Game.warnings.clear()
	# PR #141: launching a capture costs gold; keep every lord solvent here.
	for id: String in Game.town_order:
		(Game.towns[id] as Town).stock["gold"] = 1000


func after_each() -> void:
	MapGen.set_forts_enabled(false)
	Game.paused = false
	Game.ai_enabled = false


func _army(units: Dictionary) -> Army:
	Town.add_units(Game.player_town().units, units)
	return Game.create_army("player", units)


## Puts `a` on the doorstep of `target` with an ATTACK order and fights the
## siege out. Returns true when the site flipped to the player.
func _capture(a: Army, target: String, wall: int = 1, garrison: Dictionary = {"footman": 3}) -> bool:
	var dest: Town = Game.site(target)
	dest.set_level("wall", wall)
	dest.units = garrison.duplicate()
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, target), "attack ordered")
	a.fight_to_last = true
	a.travelled = a.path_length - 0.01
	var t: float = 0.0
	while dest.owner != "player" and t < 900.0:
		Game.step(0.1)
		t += 0.1
	return dest.owner == "player"


func _fort_for_baron() -> Town:
	var fort: Town = Game.site("fort_west")
	fort.owner = "baron"
	fort.color = Game.town("baron").color
	return fort


func test_army_survives_a_fort_capture_and_garrisons_it() -> void:
	_fort_for_baron()
	var a: Army = _army({"trained_footman": 40, "siege_engine": 1})
	assert_true(_capture(a, "fort_west"), "fort captured")
	assert_true(Game.armies.has(a), "the army is not lost")
	assert_gt(a.size(), 0)
	assert_eq(a.owner, "player")
	assert_eq(a.location(), "fort_west", "it stands in the captured fort")
	assert_eq(a.order, Army.Order.DEFEND_WALLS)
	assert_eq(a.state, Army.State.DEPLOYED)
	assert_eq(a.origin, "player", "still raised in the home town")
	assert_eq(Town.count_units(Game.player_town().away), a.size(), "away books match the army")
	assert_eq(Game.armies_of_town("player").size(), 1, "still the one army")
	assert_false(Game.warnings.has(a.id))
	assert_true(Game.stationed_defenders("fort_west", "baron", false).has(a), "it defends the walls")


func test_selection_and_space_still_work_after_capture() -> void:
	_fort_for_baron()
	var a: Army = _army({"trained_footman": 40, "siege_engine": 1})
	assert_true(_capture(a, "fort_west"))
	assert_eq(ActionCatalog.primary_army(), a, "Space selects the surviving army")
	var sel: Dictionary = ActionCatalog.sel_army(a.id)
	assert_eq(ActionCatalog.disabled_reason(sel, "raid"), "", "orders still available")
	assert_true(Game.issue_order(a.id, Army.Order.RETURN), "it can march home")
	var t: float = 0.0
	while a.location() != "player" and t < 600.0:
		Game.step(0.2)
		t += 0.2
	assert_eq(a.location(), "player", "back home")
	assert_true(Game.armies.has(a))
	assert_eq(Town.count_units(Game.player_town().units), 0, "units are not doubled into the garrison")


func test_second_capture_attempt_works() -> void:
	_fort_for_baron()
	var a: Army = _army({"trained_footman": 60, "siege_engine": 1})
	assert_true(_capture(a, "fort_west"), "first capture")
	var baron: Town = Game.town("baron")
	assert_true(_capture(a, "baron", 1, {"footman": 2}), "second capture with the same army")
	assert_eq(baron.owner, "player")
	assert_true(Game.armies.has(a))
	assert_eq(a.location(), "baron")
	assert_eq(Game.site("fort_west").owner, "player", "the fort stays held")


func test_ai_armies_of_a_captured_town_are_rehomed() -> void:
	var baron: Town = Game.town("baron")
	var fort: Town = _fort_for_baron()
	# Baron owns a second site? Forts cannot raise armies, so give the Baron
	# the Warlord's town as its fallback home.
	var redmoor: Town = Game.town("warlord")
	redmoor.owner = "baron"
	Town.add_units(baron.units, {"footman": 6})
	var raider: Army = Game.create_army("baron", {"footman": 6})
	assert_not_null(raider)
	# Out in the field (far from the siege) when the capture lands.
	raider.order = Army.Order.HALT
	raider.station("wp_se", Army.State.HALTED)
	var a: Army = _army({"trained_footman": 40, "siege_engine": 1})
	assert_true(_capture(a, "baron", 1, {"footman": 2}))
	assert_true(Game.armies.has(raider), "the raider is not dropped")
	assert_eq(raider.origin, "warlord", "re-homed to the Baron's nearest town")
	assert_eq(int(redmoor.away.get("footman", 0)), raider.size(), "its units count at the new home")
	assert_eq(int(baron.away.get("footman", 0)), 0, "the captured town no longer books them")
	assert_eq(fort.owner, "baron")


func test_five_minutes_after_capture_run_cleanly() -> void:
	_fort_for_baron()
	var a: Army = _army({"trained_footman": 40, "siege_engine": 1})
	assert_true(_capture(a, "fort_west"))
	Game.ai_enabled = true
	var t: float = 0.0
	while t < 300.0:
		Game.step(0.2)
		t += 0.2
	for x: Army in Game.armies:
		assert_true(x.size() >= 0)
		if x.owner == "player" and x.name != "":
			assert_eq(x.origin, "player")
	for id: Variant in Game.warnings:
		assert_not_null(Game.army(int(id)), "no stale warnings")
	assert_lte(Game.armies_of_town("player").size(), 1, "still at most one player army")

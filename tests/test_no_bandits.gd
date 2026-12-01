extends GutTest
## Bandits are out of the game: no faction, army, world event or label may
## use that name, including across a long skirmish (30 in-game days).

const ArmyVisual := preload("res://scripts/world/army_visual.gd")
const DAY_S := 600.0
const DAYS := 30


func after_each() -> void:
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.paused = false
	Game.match_over = false
	Game.time_limit_min = int(Crowns.cfg().get("default_time_limit_min", 45))


func _assert_no_bandits(when: String) -> void:
	for a: Army in Game.armies:
		var text: String = ("%s %s %s" % [a.owner, a.name, Game.owner_name(a.owner)]).to_lower()
		assert_false("bandit" in text, "%s: army %s" % [when, text])
		assert_false("bandit" in ArmyVisual.label_text(a).to_lower(), "%s: label" % when)
	assert_false(WorldEvents.kinds().has("bandits"))
	for ev: Dictionary in Game.world_events.active:
		assert_ne(String(ev.get("kind", "")), "bandits", when)


func test_owners_and_events_have_no_bandit_faction() -> void:
	assert_false((Defs.map.get("owners", {}) as Dictionary).has("bandits"))
	assert_eq(Game.owner_name("bandits"), "Rebels")
	assert_false("bandit" in Game.owner_name("bandits").to_lower())
	assert_false("bandit" in Game.owner_name("rebels").to_lower())
	assert_false("bandit" in Game.owner_name("invaders").to_lower())
	assert_false(WorldEvents.kinds().has("bandits"))
	Game.new_game(2302, "normal", 3)
	assert_true(Game.start_world_event("bandits").is_empty())


func test_revolt_and_invasion_are_not_bandits() -> void:
	Game.new_game(2303, "normal", 3)
	Game.paused = true
	Game.ai_enabled = false
	Game.arc_enabled = true
	var c: Dictionary = Game.start_crisis("revolt")
	assert_false(c.is_empty())
	var rebels: Army = Game.army(int(c["army"]))
	assert_eq(rebels.owner, "rebels")
	assert_eq(rebels.name, "Peasant rebels")
	assert_false("bandit" in ArmyVisual.label_text(rebels).to_lower())
	Game.late_game.end_crisis()
	var inv: Dictionary = Game.start_crisis("invasion")
	var host: Army = Game.army(int(inv["army"]))
	assert_eq(host.owner, "invaders")
	assert_eq(host.name, "Foreign host")
	assert_false("bandit" in ArmyVisual.label_text(host).to_lower())
	_assert_no_bandits("after crises")


func test_no_bandit_army_in_a_thirty_day_match() -> void:
	Game.time_limit_min = 0
	Game.new_game(2301, "normal", 3)
	Game.paused = false
	Game.ai_enabled = true
	Game.arc_enabled = true
	var end_at: float = DAYS * DAY_S
	while Game.clock < end_at and not Game.match_over:
		Game.step(2.0)
		_assert_no_bandits(Game.format_clock(Game.clock))
	assert_true(Game.clock >= end_at - 2.0 or Game.match_over)
	_assert_no_bandits("end")

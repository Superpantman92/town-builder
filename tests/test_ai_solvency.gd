extends GutTest
## Phase E2 acceptance: an AI vs AI match runs 45 minutes under gold-heavy
## unit costs without a town bankrupting itself (mass gold-wage desertion, or
## a farm-owning town wiped out by grain shortfall).

const MINUTES := 45


func before_each() -> void:
	Game.new_game(77)
	Game.paused = true
	Game.ai_enabled = true


func after_each() -> void:
	Game.ai_enabled = false
	Game.paused = false
	Game.match_over = false


func test_ai_vs_ai_45_minutes_stays_solvent() -> void:
	# A strong, well-fed player keeps the match alive so the AI economies run
	# the full 45 minutes instead of ending early on a player capture.
	var p: Town = Game.player_town()
	p.set_level("town_hall", 3)
	p.set_level("wall", 3)
	p.set_level("farm", 3)
	p.set_level("mill", 3)
	p.units = {"footman": 150, "bowman": 80}
	for r: String in Defs.RESOURCE_IDS:
		p.stock[r] = 800.0

	var gold_desertions: Dictionary = {}
	var grain_desertions: Dictionary = {}
	var on_desert := func(town_id: String, unit_id: String) -> void:
		var t: Town = Game.town(town_id)
		if t == null:
			return
		if float(Defs.unit(unit_id).get("gold_upkeep", 0.0)) > 0.0:
			gold_desertions[town_id] = int(gold_desertions.get(town_id, 0)) + 1
		else:
			grain_desertions[town_id] = int(grain_desertions.get(town_id, 0)) + 1
	Game.unit_deserted.connect(on_desert)

	for i: int in MINUTES * 60:
		Game.step(1.0)

	Game.unit_deserted.disconnect(on_desert)

	assert_false(Game.match_over, "the match kept running for the full 45 minutes")
	var living_ai: int = 0
	for owner: String in Game.ai:
		var held: int = Game.towns_held(owner)
		gut.p("%s: %d town(s), gold %.1f, units %d, buildings %d, gold desertions %d, grain desertions %d, gold/min %.2f" % [
			owner, held, float(Treasury.gold(Game._first_town_of(owner))),
			Game._first_town_of(owner).unit_count(), Game._first_town_of(owner).plots_used(),
			int(gold_desertions.get(owner, 0)), int(grain_desertions.get(owner, 0)),
			float(Economy.net_rates(Game._first_town_of(owner))["gold"])])
		if held <= 0:
			continue
		living_ai += 1
		var t: Town = Game.town(String(Game.ai[owner].town_id))
		if t == null or t.owner != owner:
			t = Game._first_town_of(owner)
		assert_not_null(t)
		var living_units: int = t.unit_count() + Town.count_units(t.away)
		assert_gt(living_units, 0, "%s still has an army" % owner)
		assert_lt(int(gold_desertions.get(t.id, 0)), 8, "%s did not mass-desert over unpaid wages" % owner)
		if t.count_of("farm") > 0:
			assert_gt(living_units, 0, "%s with farms is not wiped by grain shortfall" % owner)
			var burned_farm: bool = false
			for pi: int in t.plots_of("farm"):
				if bool(t.plots[pi]["burned"]):
					burned_farm = true
			if not burned_farm:
				assert_gte(float(Economy.net_rates(t)["grain"]), 0.0, "%s feeds its army" % owner)
	assert_gte(living_ai, 2, "AI vs AI kept at least two rivals alive")

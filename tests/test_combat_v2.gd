extends GutTest
## Combat v2 (issue #153): counter matrix, free volleys, stances, hit
## signals, battle reports and AI stance choice (data/combat.json).

const Runner := preload("res://tests/sim_runner.gd")


func _sim(seed_value: int = 5) -> BattleSim:
	return BattleSim.new(BattleSim.Context.ROAD, 0, seed_value)


static func _units(d: Dictionary) -> int:
	return Town.count_units(d)


## Average melee damage of `a` on `b` over many swings.
func _avg_strike(sim: BattleSim, a: BattleSim.Soldier, b: BattleSim.Soldier, n: int = 300) -> float:
	var total: float = 0.0
	for i: int in n:
		b.hp = 1e9
		b.alive = true
		sim.strike(a, b)
		total += 1e9 - b.hp
	return total / float(n)


## Average damage of a sure-hit arrow from `a` on `b`.
func _avg_shot(sim: BattleSim, a: BattleSim.Soldier, b: BattleSim.Soldier, n: int = 300) -> float:
	var total: float = 0.0
	a.accuracy = 1.0
	for i: int in n:
		b.hp = 1e9
		b.alive = true
		sim.launch(a, b)
		for k: int in 40:
			sim.advance_projectiles(0.1)
		total += 1e9 - b.hp
	return total / float(n)


# --- Data / roles ----------------------------------------------------------

func test_roles_and_slinger_entry() -> void:
	assert_eq(Combat.role_of("spearman"), "spear")
	assert_eq(Combat.role_of("skilled_arbalest"), "crossbow")
	assert_eq(Combat.role_of("siege_engine"), "ram")
	assert_eq(Combat.role_of("slinger"), "slinger", "listed before the unit exists (PR #141)")
	assert_gte(Combat.counter("slinger", "infantry"), 1.0, "slingers still chip footmen")
	assert_lt(Combat.counter("slinger", "infantry"), Combat.counter("infantry", "slinger"), "but footmen now win the trade")
	assert_lt(Combat.counter("slinger", "cavalry"), 0.8, "weak vs charging units")
	assert_lt(Combat.counter("slinger", "archer"), 0.8, "outranged by archers")


func test_counter_numbers_stay_modest() -> void:
	var counters: Dictionary = Combat.cfg()["counters"]
	for a: String in counters:
		for d: String in counters[a]:
			var m: float = float(counters[a][d])
			assert_between(m, 0.6, 1.6, "%s vs %s stays in 0.6-1.6" % [a, d])
	assert_gt(Combat.counter("spear", "cavalry"), 1.4, "spears stop charges")
	assert_gt(Combat.counter("infantry", "archer"), 1.2, "footmen cut down archers")
	assert_gt(Combat.counter("archer", "infantry"), 1.2, "archers shred footmen in the open")
	assert_lt(Combat.counter("siege", "infantry"), 0.8, "catapults are poor vs troops")
	assert_gt(Combat.structure_mult("siege"), 1.0, "catapults are strong vs walls")


# --- Counters in the sim ---------------------------------------------------

func test_counter_matrix_applies_to_melee() -> void:
	var sim: BattleSim = _sim()
	var foot: BattleSim.Soldier = sim.add_soldier("footman", 0, Vector2.ZERO)
	var bow: BattleSim.Soldier = sim.add_soldier("bowman", 1, Vector2(0, 1))
	var spear: BattleSim.Soldier = sim.add_soldier("spearman", 1, Vector2(0, 1))
	# Footman 11-15 (avg 13) x1.4 vs a bowman (armour 0).
	assert_almost_eq(_avg_strike(sim, foot, bow), 13.0 * Combat.counter("infantry", "archer"), 0.8)
	# x1.05 vs a spearman (armour 3).
	assert_almost_eq(_avg_strike(sim, foot, spear), 13.0 * Combat.counter("infantry", "spear") - 3.0, 0.8)


func test_crossbows_pierce_armour() -> void:
	var sim: BattleSim = _sim()
	var xb: BattleSim.Soldier = sim.add_soldier("crossbowman", 0, Vector2(0, -15))
	assert_almost_eq(xb.armour_pierce, Combat.role_pierce("crossbow"), 0.001)
	var bow: BattleSim.Soldier = sim.add_soldier("bowman", 0, Vector2(0, -15))
	assert_eq(bow.armour_pierce, 0.0)


func test_point_blank_shots_are_weak() -> void:
	var sim: BattleSim = _sim()
	var bow: BattleSim.Soldier = sim.add_soldier("bowman", 0, Vector2(0, -15))
	var far_t: BattleSim.Soldier = sim.add_soldier("footman", 1, Vector2(0, 0))
	var far_dmg: float = _avg_shot(sim, bow, far_t)
	far_t.pos = Vector2(0, -13.5)
	var close_dmg: float = _avg_shot(sim, bow, far_t)
	assert_lt(close_dmg, far_dmg * 0.8, "melee in their face ruins the shot")


func test_free_volleys_loose_faster_in_the_open() -> void:
	var sim: BattleSim = _sim()
	var bow: BattleSim.Soldier = sim.add_soldier("bowman", 0, Vector2(0, -20))
	var t: BattleSim.Soldier = sim.add_soldier("footman", 1, Vector2(0, 0))
	var p: BattleSim.Projectile = sim.launch(bow, t)
	assert_true(p.volley, "a target 20 m off is a free volley")
	assert_almost_eq(bow.cooldown, bow.interval * Combat.volley("interval_mult"), 0.001)
	t.pos = Vector2(0, -16)
	p = sim.launch(bow, t)
	assert_false(p.volley)
	assert_almost_eq(bow.cooldown, bow.interval, 0.001)


func test_spearmen_beat_equal_cost_siege_group() -> void:
	# 2 catapults (1000 gold) vs 16 spearmen (960 gold).
	for seed_value: int in [1, 2, 3]:
		var r: BattleResult = Runner.resolve({"spearman": 16}, null, {"catapult": 2}, null, {"seed": seed_value, "battle_context": BattleSim.Context.ROAD})
		assert_true(r.attacker_won, "spearmen overrun the crews (seed %d)" % seed_value)
		assert_lt(_units(r.attacker_losses), 8, "and keep most of their men")


func test_archers_beat_footmen_at_range() -> void:
	# Same 600 gold: 10 bowmen vs 10 footmen from 40 m. Skirmishing bowmen
	# keep the range and win; standing still (Balanced) they get caught.
	var wins_skirmish: int = 0
	var wins_balanced: int = 0
	var footmen_lost: int = 0
	for seed_value: int in [1, 2, 3, 4, 5, 6]:
		var sim := BattleSim.create({"bowman": 10}, null, {"footman": 10}, null, BattleSim.Context.ROAD, seed_value, 40.0)
		sim.set_team_stance(BattleSim.ATTACKER, "skirmish")
		var r: BattleResult = Runner.play(sim)
		wins_skirmish += 1 if r.attacker_won else 0
		footmen_lost += _units(r.defender_losses)
		var still := BattleSim.create({"bowman": 10}, null, {"footman": 10}, null, BattleSim.Context.ROAD, seed_value, 40.0)
		wins_balanced += 1 if Runner.play(still).attacker_won else 0
	assert_gte(wins_skirmish, 4, "bowmen at range win most seeds")
	assert_gte(footmen_lost, 40, "footmen caught in the open fall")
	assert_gt(wins_skirmish, wins_balanced, "the stance is what keeps them at range")


func test_footmen_beat_archers_in_melee() -> void:
	# The footmen start on top of the archers: no free volleys.
	for seed_value: int in [1, 2, 3]:
		var sim := BattleSim.create({"footman": 10}, null, {"bowman": 10}, null, BattleSim.Context.ROAD, seed_value, 2.0)
		var r: BattleResult = Runner.play(sim)
		assert_true(r.attacker_won, "footmen in melee win (seed %d)" % seed_value)
		assert_lt(_units(r.attacker_losses), 5)


# --- Stances ---------------------------------------------------------------

func test_aggressive_deals_and_takes_more() -> void:
	var sim: BattleSim = _sim()
	var a: BattleSim.Soldier = sim.add_soldier("footman", 0, Vector2.ZERO)
	var b: BattleSim.Soldier = sim.add_soldier("footman", 1, Vector2(0, 1))
	var base: float = _avg_strike(sim, a, b)
	sim.set_stance(a, "aggressive")
	var charged: float = _avg_strike(sim, a, b)
	assert_gt(charged, base * 1.1, "aggressive hits harder")
	sim.set_stance(a, "balanced")
	sim.set_stance(b, "aggressive")
	assert_gt(_avg_strike(sim, a, b), base * 1.05, "and takes more")
	assert_gt(b.speed, b.base_speed, "faster to engage")


func test_shield_wall_reduces_ranged_damage() -> void:
	var sim: BattleSim = _sim()
	var bow: BattleSim.Soldier = sim.add_soldier("bowman", 0, Vector2(0, -15))
	var t: BattleSim.Soldier = sim.add_soldier("footman", 1, Vector2(0, 0))
	var open_dmg: float = _avg_shot(sim, bow, t)
	sim.set_stance(t, "defensive")
	var wall_dmg: float = _avg_shot(sim, bow, t)
	assert_lt(wall_dmg, open_dmg * 0.75, "shields up against arrows")
	assert_lt(t.speed, t.base_speed, "shield walls are slow")
	assert_false(t.pursue, "and never chase")


func test_shield_wall_changes_the_outcome_against_archers() -> void:
	var lost_balanced: int = 0
	var lost_wall: int = 0
	for seed_value: int in [1, 2, 3]:
		var a := BattleSim.create({"bowman": 14}, null, {"footman": 8}, null, BattleSim.Context.ROAD, seed_value, 40.0)
		lost_balanced += _units(Runner.play(a).defender_losses)
		var b := BattleSim.create({"bowman": 14}, null, {"footman": 8}, null, BattleSim.Context.ROAD, seed_value, 40.0)
		b.set_team_stance(BattleSim.DEFENDER, "defensive")
		lost_wall += _units(Runner.play(b).defender_losses)
	assert_lt(lost_wall, lost_balanced, "the shield wall saves men under arrows")


func test_defensive_does_not_pursue_the_routed() -> void:
	var sim: BattleSim = _sim()
	var d: BattleSim.Soldier = sim.add_soldier("footman", 0, Vector2(0, -2))
	var e: BattleSim.Soldier = sim.add_soldier("footman", 1, Vector2(0, 0))
	e.retreating = true
	sim._retarget(d)
	assert_eq(d.target, e, "balanced chases")
	sim.set_stance(d, "defensive")
	sim._retarget(d)
	assert_null(d.target, "shield wall holds")


func test_skirmishers_kite_back_from_melee() -> void:
	var sim: BattleSim = _sim()
	var bow: BattleSim.Soldier = sim.add_soldier("bowman", 0, Vector2(0, 0))
	var foot: BattleSim.Soldier = sim.add_soldier("footman", 1, Vector2(0, 3))
	sim.set_stance(bow, "skirmish")
	bow.target = foot
	bow.cooldown = 1.0
	var y0: float = bow.pos.y
	sim._act(bow, 0.1)
	assert_lt(bow.pos.y, y0, "steps away from the footman")
	assert_lt(bow.kite_left, Combat.kite("budget"))


func test_stance_slows_or_speeds_the_march() -> void:
	var a := Army.new()
	a.units = {"footman": 5}
	a.speed = Army.march_speed(a.units)
	a.path_length = 100.0
	var base: float = a.eta()
	assert_true(a.set_stance("defensive"))
	assert_gt(a.eta(), base, "shield wall marches slower")
	assert_false(a.set_stance("nonsense"))
	assert_eq(a.stance, "defensive")


# --- Signals ---------------------------------------------------------------

func test_sim_emits_hits_counters_and_casualties() -> void:
	var sim := BattleSim.create({"footman": 6}, null, {"bowman": 6}, null, BattleSim.Context.ROAD, 3, 4.0)
	var hits: Array = [0, 0]
	var deaths: Array = [0]
	sim.hit_landed.connect(func(_a: int, _v: int, _u: String, _vu: String, dmg: float, counter: bool, _tag: String, _p: Vector2) -> void:
		hits[0] += 1
		if counter:
			hits[1] += 1
		assert_gt(dmg, 0.0))
	sim.soldier_fell.connect(func(_k: int, _v: int, _ku: String, _vu: String, _p: Vector2) -> void: deaths[0] += 1)
	Runner.play(sim)
	assert_gt(int(hits[0]), 10)
	assert_gt(int(hits[1]), 5, "footmen on archers are counters")
	assert_gt(int(deaths[0]), 3)
	var row: Dictionary = sim.tally[BattleSim.ATTACKER].get("footman>bowman", {})
	assert_gt(float(row.get("damage", 0.0)), 0.0, "damage tallied for the report")


func test_engagement_forwards_hits_through_game() -> void:
	Game.new_game(33)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		(Game.towns[id] as Town).units = {}
	Town.add_units(Game.town("player").units, {"footman": 10})
	Town.add_units(Game.town("baron").units, {"bowman": 10})
	var a: Army = Game.create_army("player", {"footman": 10})
	var b: Army = Game.create_army("baron", {"bowman": 10})
	assert_true(Game.set_army_stance(a.id, "aggressive"))
	Game.issue_order(a.id, Army.Order.ATTACK, "baron")
	Game.issue_order(b.id, Army.Order.ATTACK, "player")
	var got: Array = [0]
	var cb := func(_e: int, _a: int, _d: int, _u: String, _dmg: float, _c: bool, _t: String, _p: Vector3) -> void: got[0] += 1
	Game.combat_hit.connect(cb)
	var reports: Array = []
	var rb := func(r: Dictionary) -> void: reports.append(r)
	Game.battle_report_filed.connect(rb)
	var t: float = 0.0
	while t < 600.0 and (reports.is_empty()):
		Game.step(0.1)
		t += 0.1
	Game.combat_hit.disconnect(cb)
	Game.battle_report_filed.disconnect(rb)
	Game.paused = false
	assert_gt(int(got[0]), 0, "hits reach Game.combat_hit")
	assert_eq(reports.size(), 1, "the player's battle filed a report")
	assert_eq(Game.battle_reports.size(), 1)
	var r: Dictionary = reports[0]
	var mine: Dictionary = r["sides"][int(r["player_side"])]
	assert_eq(int(mine["before"]["footman"]), 10)
	assert_eq(mine["stance"], "aggressive")
	assert_ne(String(r["verdict"]), "")


# --- Reports ---------------------------------------------------------------

func _report_input() -> Dictionary:
	return {
		"id": 7, "kind": "Road battle", "location": "the road", "winner": 0, "player_side": 0,
		"sides": [
			{"owner": "player", "name": "You", "armies": ["1st Army"], "stance": "defensive",
				"before": {"spearman": 20, "bowman": 10}, "after": {"spearman": 17, "bowman": 9}},
			{"owner": "baron", "name": "The Baron", "armies": ["Raiders"], "stance": "aggressive",
				"before": {"catapult": 3, "footman": 12}, "after": {"footman": 2}},
		],
		"tally": [
			{"spearman>catapult": {"attacker": "spearman", "victim": "catapult", "damage": 600.0, "kills": 3, "mult": 2.0},
				"bowman>footman": {"attacker": "bowman", "victim": "footman", "damage": 300.0, "kills": 4, "mult": 1.3}},
			{"footman>bowman": {"attacker": "footman", "victim": "bowman", "damage": 20.0, "kills": 1, "mult": 1.4}},
		],
		"volley_hits": [12, 0], "loot": {"gold": 40.0}, "captured": false, "note": "",
	}


func test_report_has_before_after_and_casualties() -> void:
	var r: Dictionary = BattleReport.build(_report_input())
	var me: Dictionary = r["sides"][0]
	var them: Dictionary = r["sides"][1]
	assert_eq(int(me["before_total"]), 30)
	assert_eq(int(me["after_total"]), 26)
	assert_eq(int(me["lost_total"]), 4)
	assert_eq(int(me["lost"]["spearman"]), 3)
	assert_eq(int(them["lost"]["catapult"]), 3)
	assert_eq(int(them["lost"]["footman"]), 10)
	assert_eq(int(them["lost_total"]), 13)
	assert_eq(me["stance_name"], "Shield Wall")
	assert_eq(int(r["won"]), 1)
	assert_string_contains(String(r["title"]), "Road battle")


func test_report_names_the_deciding_counters() -> void:
	var r: Dictionary = BattleReport.build(_report_input())
	var lines: Array = r["counters"]
	assert_gt(lines.size(), 0)
	assert_string_contains(String(lines[0]), "Your Spearmen shredded their Short-range Catapults")
	var joined: String = "\n".join(PackedStringArray(lines))
	assert_string_contains(joined, "Your Bowmen outfought their Footmen")
	assert_false(joined.contains("Their Footmen"), "tiny tallies are not 'key counters'")
	assert_string_contains(joined, "12 free volley")


func test_report_verdicts() -> void:
	var input: Dictionary = _report_input()
	assert_string_contains(String(BattleReport.build(input)["verdict"]), "Decisive victory")
	input["player_side"] = 1
	var lost: Dictionary = BattleReport.build(input)
	assert_eq(int(lost["won"]), 0)
	assert_string_contains(String(lost["verdict"]), "Crushing defeat")
	assert_string_contains(String(lost["counters"][0]), "Their Spearmen shredded your")
	input["player_side"] = -1
	var watched: Dictionary = BattleReport.build(input)
	assert_string_contains(String(watched["verdict"]), "You beat The Baron")
	input["winner"] = -1
	assert_string_contains(String(BattleReport.build(input)["verdict"]), "Inconclusive")


func test_report_text_renders() -> void:
	var r: Dictionary = BattleReport.build(_report_input())
	var text: String = BattleReport.bbcode(r)
	assert_string_contains(text, "Spearmen: 20 -> 17")
	assert_string_contains(text, "Loot: 40 gold")
	assert_string_contains(BattleReport.toast_text(r), "Victory")
	assert_eq(BattleReport.plural("trained_footman"), "Trained Footmen")


# --- AI --------------------------------------------------------------------

func test_ai_chooses_stances() -> void:
	assert_eq(Combat.choose_stance({"footman": 10}, 0.6), "defensive", "outnumbered: shield wall")
	assert_eq(Combat.choose_stance({"footman": 10}, 3.0), "aggressive", "weak target: charge")
	assert_eq(Combat.choose_stance({"footman": 10}, 1.2), "balanced")
	assert_eq(Combat.choose_stance({"bowman": 8, "footman": 2}, 1.2), "skirmish", "ranged-heavy kites")


# --- UI glue -----------------------------------------------------------------

func test_stance_buttons_toggle_the_army_stance() -> void:
	Game.new_game(33)
	Game.ai_enabled = false
	Game.player_town().units = {"footman": 10}
	var a: Army = Game.create_army("player", {"footman": 5})
	var sel: Dictionary = ActionCatalog.sel_army(a.id)
	var ids: Array[String] = ActionCatalog.actions_for(sel)
	for id: String in ["stance_aggressive", "stance_defensive", "stance_skirmish"]:
		assert_true(ids.has(id), id)
	assert_eq(ActionCatalog.disabled_reason(sel, "stance_defensive"), "")
	ActionCatalog.run(sel, "stance_defensive")
	assert_eq(a.stance, "defensive")
	assert_true(ActionCatalog.is_active(sel, "stance_defensive"))
	assert_false(ActionCatalog.is_active(sel, "stance_aggressive"))
	ActionCatalog.run(sel, "stance_defensive")
	assert_eq(a.stance, "balanced", "pressing the active stance turns it off")
	Game.town("baron").units = {"footman": 10}
	var e: Army = Game.create_army("baron", {"footman": 5})
	assert_false(ActionCatalog.actions_for(ActionCatalog.sel_army(e.id)).has("stance_defensive"))


func test_live_stance_change_reaches_soldiers() -> void:
	var a := Army.new()
	a.id = 4
	a.units = {"footman": 6}
	var b := Army.new()
	b.id = 5
	b.units = {"footman": 6}
	var e := Engagement.create(1, a, Vector3(0, 0, -10), null, b, Vector3(0, 0, 10), null, 3)
	a.stance = "defensive"
	e.apply_stance(a)
	for s: BattleSim.Soldier in e.soldiers_of(a):
		assert_eq(s.stance, "defensive")
	for s: BattleSim.Soldier in e.soldiers_of(b):
		assert_eq(s.stance, "balanced")
	assert_eq(e.stance_of(a.id), "defensive")


func test_callouts_text_colour_and_pool() -> void:
	var Callouts: GDScript = load("res://scripts/world/combat_callouts.gd")
	assert_eq(Callouts.text_for("counter", 18.4), "COUNTER! 18")
	assert_eq(Callouts.text_for("shield_wall", 4.0), "SHIELD WALL 4")
	assert_eq(Callouts.text_for("", 12.0), "12")
	assert_ne(Callouts.color_for("counter"), Callouts.color_for("shield_wall"))
	var c: Node3D = Callouts.new()
	add_child_autofree(c)
	var pool: int = int(Combat.callout_cfg()["pool"])
	for i: int in pool + 5:
		c.show_callout(Vector3.ZERO, "x", Color.WHITE, false)
	assert_eq(c.active_count(), pool, "pooled: never more labels than the pool")
	assert_eq(c.get_child_count(), pool)


func test_report_toast_and_panel() -> void:
	Game.new_game(33)
	var r: Dictionary = BattleReport.build(_report_input())
	Game.battle_reports.append(r)
	var toasts: VBoxContainer = load("res://scripts/ui/toasts.gd").new()
	add_child_autofree(toasts)
	var got: Array = []
	toasts.connect("report_clicked", func(rep: Dictionary) -> void: got.append(rep))
	var t: PanelContainer = toasts.push_report(r)
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	t.gui_input.emit(click)
	assert_eq(got.size(), 1, "clicking the toast opens the report")
	var panel: Control = load("res://scripts/ui/battle_report_panel.gd").new()
	add_child_autofree(panel)
	get_tree().call_group("battle_reports", "open_list")
	assert_eq(int(panel.get("shown_id")), 7)
	var body: RichTextLabel = panel.find_child("Body", true, false)
	assert_string_contains(body.text, "Spearmen: 20 -> 17")
	Game.battle_reports.clear()


func test_main_scene_wires_callouts_and_reports() -> void:
	Game.new_game(3)
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	assert_not_null(main.get_node_or_null("CombatCallouts"), "callout layer in the world")
	var ui: Control = main.ui
	assert_not_null(ui.report_panel)
	var r: Dictionary = BattleReport.build(_report_input())
	Game.battle_reports.append(r)
	Game.battle_report_filed.emit(r)
	var toast: Control = ui.toasts.find_child("ReportToast", true, false)
	assert_not_null(toast, "your battle pops a report toast")
	ui.toasts.report_clicked.emit(r)
	assert_true(ui.report_panel.visible, "the toast opens the report")
	assert_true(ui.overlay_open())
	assert_true(ui.back_out(), "Esc closes it")
	var watched: Dictionary = r.duplicate(true)
	watched["won"] = -1
	var before: int = ui.toasts.get_child_count()
	Game.battle_report_filed.emit(watched)
	assert_eq(ui.toasts.get_child_count(), before, "watched battles go to the list only")
	Game.battle_reports.clear()
	Game.ai_enabled = false

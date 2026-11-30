extends GutTest
## Issue #158: one Military building replaces the Barracks and Archery Range,
## Military Intelligence is researched there, and the Siege Workshop needs the
## Town Hall at its max level.

const GROUND := ["footman", "spearman", "slinger", "trained_footman", "trained_spearman",
	"bowman", "skilled_bowman", "crossbowman", "skilled_arbalest"]
const UNLOCK := {
	"footman": 1, "spearman": 1, "slinger": 1, "bowman": 1,
	"trained_footman": 2, "trained_spearman": 2, "skilled_bowman": 2,
	"crossbowman": 3, "skilled_arbalest": 4,
}

var town: Town


func before_each() -> void:
	Game.new_game(11)
	Game.paused = true
	Game.ai_enabled = false
	town = Game.player_town()
	for r: String in Defs.RESOURCE_IDS:
		town.stock[r] = 5000.0
	town.stock["gold"] = 5000
	town.units = {}
	town.training.clear()


func after_each() -> void:
	Game.ai_enabled = false
	Game.paused = false


func _free_inside() -> int:
	for i: int in town.plots.size():
		if bool(town.plots[i]["inside"]) and String(town.plots[i]["building"]) == "":
			return i
	return -1


# --- Data ---------------------------------------------------------------------

func test_barracks_and_archery_range_are_gone_from_data() -> void:
	for gone: String in ["barracks", "archery_range"]:
		assert_false(Defs.buildings.has(gone), gone + " building removed")
		assert_false((Defs.mil("training_buildings") as Array).has(gone), gone + " no longer trains")
		assert_false(ModelLibrary.has_model("bld_" + gone), "no orphan model for " + gone)
		assert_false(FileAccess.file_exists("res://assets/models/bld_%s.glb" % gone), "no orphan .glb for " + gone)
		assert_false((Defs.ai["opening"] as Array).has(gone), "AI opening has no " + gone)
		for p: String in (Defs.ai["personalities"] as Dictionary):
			assert_false((Defs.ai["personalities"][p]["build"] as Dictionary).has(gone), "%s build plan has no %s" % [p, gone])
	for u: String in Defs.unit_order:
		var req: Dictionary = Defs.unit(u).get("requires", {})
		assert_false(req.has("barracks") or req.has("archery_range"), u + " requirement renamed")
	assert_false((Defs.military as Dictionary).has("army_cap_barracks_from"))


func test_military_building_definition() -> void:
	var d: Dictionary = Defs.building("military")
	assert_eq(String(d["name"]), "Military")
	assert_eq(String(d["zone"]), "inside")
	assert_true(bool(d["unique"]))
	assert_eq(int(d["max_level"]), 4)
	assert_eq(Town.level_cost("military", 1), {"wood": 10.0, "stone": 30.0}, "Barracks cost curve kept")
	assert_eq(Town.level_cost("military", 3), {"wood": 512.0, "stone": 512.0, "iron": 205.0, "gold": 15.0})
	assert_eq(Town.town_hall_needed("military", 4), 3, "L4 is reachable at the max Town Hall")
	assert_true(ModelLibrary.has_model("bld_military"))
	assert_eq(ModelLibrary.path_for("bld_military"), "res://assets/models/bld_military.glb")
	assert_true((Defs.mil("training_buildings") as Array).has("military"))
	for p: String in (Defs.ai["personalities"] as Dictionary):
		assert_gt(float(Defs.ai["personalities"][p]["build"].get("military", 0)), 0.0, p + " builds the Military")


# --- Training -------------------------------------------------------------------

func test_military_trains_every_ground_unit_at_its_level() -> void:
	assert_eq(Military.units_for("military").size(), GROUND.size())
	for u: String in GROUND:
		assert_eq(Military.training_building(u), "military", u)
	for lv: int in range(0, 5):
		town.set_level("military", lv)
		for u: String in GROUND:
			var unlocked: bool = lv >= int(UNLOCK[u])
			assert_eq(Military.requirement_reason(town, u) == "", unlocked, "%s at Military %d" % [u, lv])
			if not unlocked:
				assert_eq(Military.requirement_reason(town, u), "Needs Military %d" % int(UNLOCK[u]))
	town.set_level("military", 4)
	for u: String in GROUND:
		assert_true(Game.request_training("player", u, 1, "", "military"), u + " queues at the Military")
	assert_eq(Military.queue_of(town, "military").size(), GROUND.size(), "one shared queue")
	assert_false(Game.request_training("player", "catapult", 1, "", "military"))


func test_train_time_bonus_at_military_3() -> void:
	town.set_level("military", 2)
	var base: float = Military.unit_train_time(town, "bowman")
	town.set_level("military", 3)
	assert_almost_eq(Military.unit_train_time(town, "bowman"), base * 0.75, 0.001, "-25% for archers too")


func test_army_cap_follows_military_level() -> void:
	town.research[Game.MILITARY_INTEL] = 1
	var expect: Array[int] = [2, 2, 2, 3, 4]
	for lv: int in range(0, 5):
		town.set_level("military", lv)
		assert_eq(Game.army_cap("player"), expect[lv], "Military L%d" % lv)


# --- Military Intelligence --------------------------------------------------------

func test_military_intelligence_is_researched_at_the_military() -> void:
	var mi: String = Game.MILITARY_INTEL
	assert_eq(Intel.research_building(mi), "military")
	assert_eq(Intel.research_needs_level(mi), 2)
	assert_eq(Intel.research_at("military"), [mi] as Array[String])
	assert_false(Intel.research_at("watchtower").has(mi))
	assert_true(Intel.research_at("watchtower").has("spy_network"), "Spy Network stays at the Watchtower")
	assert_true(Intel.research_at("watchtower").has("royal_cartographers"))
	town.set_level("watchtower", 3)
	town.set_level("military", 1)
	assert_eq(Intel.research_block_reason(town, mi), "Needs Military 2")
	assert_eq(Intel.research_block_reason(town, "spy_network"), "", "Spy Network still at the Watchtower")
	town.set_level("watchtower", 0)
	town.set_level("military", 2)
	assert_eq(Intel.research_block_reason(town, mi), "")
	assert_true(ActionCatalog.actions_for(ActionCatalog.sel_building("player",
		Town.plot_target(town.plots_of("military")[0]))).has("research"), "the Military has a Research button")
	assert_true(Game.request_research("player", mi))
	for i: int in int(Intel.research_time(mi)) + 2:
		Game.step(1.0)
	assert_true(Intel.has_research(town, mi))
	assert_true(Game.multi_army_unlocked("player"))


func test_research_tab_lists_military_intelligence_under_military() -> void:
	town.set_level("military", 2)
	var tab := MilitaryTab.new()
	tab.section = "research"
	add_child_autofree(tab)
	tab.refresh()
	var head: Label = tab.research_box.get_node("ResearchHead_military")
	assert_eq(head.text, "Military research")
	var row: Dictionary = tab._research_rows[Game.MILITARY_INTEL]
	assert_string_contains((row["label"] as Label).text, "Military 2")
	assert_false((row["button"] as Button).disabled, "Research is available at Military 2")


# --- Siege Workshop ---------------------------------------------------------------

func test_siege_workshop_needs_max_town_hall() -> void:
	var max_th: int = int(Defs.building("town_hall")["max_level"])
	var i: int = _free_inside()
	assert_gte(i, 0)
	for th: int in range(1, max_th):
		town.set_level("town_hall", th)
		assert_eq(town.build_block_reason(i, "siege_workshop"), "Needs Town Hall %d" % max_th, "TH%d" % th)
		assert_false(Game.request_build("player", i, "siege_workshop"), "sim refuses at TH%d" % th)
	town.set_level("town_hall", max_th)
	assert_eq(town.build_block_reason(i, "siege_workshop"), "")
	assert_true(Game.request_build("player", i, "siege_workshop"))


func test_build_tab_tooltip_shows_the_town_hall_reason() -> void:
	town.set_level("town_hall", 2)
	var tab := BuildTab.new()
	add_child_autofree(tab)
	tab.show_plot(_free_inside())
	assert_true(tab._rows.has("siege_workshop"))
	var btn: Button = tab._rows["siege_workshop"]["button"]
	assert_true(btn.disabled)
	assert_string_contains(btn.tooltip_text, "Needs Town Hall 3")


func test_ai_does_not_build_siege_before_max_town_hall() -> void:
	var w: Town = Game.town("warlord")
	w.set_level("town_hall", 2)
	for r: String in Defs.RESOURCE_IDS:
		w.stock[r] = 5000.0
	w.stock["gold"] = 5000
	var ai: AiController = Game.ai["warlord"]
	for n: int in 60:
		ai.spend_build(w)
		w.queue.clear()
	assert_eq(w.count_of("siege_workshop"), 0, "no Siege Workshop below the max Town Hall")


# --- Train panel ------------------------------------------------------------------

func test_train_panel_groups_infantry_and_ranged_with_counters() -> void:
	var groups: Array = MilitaryTab.unit_groups("military")
	assert_eq(groups.size(), 2)
	assert_eq(String(groups[0][0]), "Infantry")
	assert_eq(String(groups[1][0]), "Ranged")
	assert_true((groups[0][1] as Array).has("footman"))
	assert_true((groups[1][1] as Array).has("bowman"))
	assert_true((groups[1][1] as Array).has("skilled_arbalest"))
	assert_eq(String(MilitaryTab.unit_groups("siege_workshop")[0][0]), "", "one class, no sub-heading")
	town.set_level("military", 1)
	var tab := MilitaryTab.new()
	tab.section = "train"
	tab.building_filter = "military"
	add_child_autofree(tab)
	tab.refresh()
	var sec: Control = tab._sections["military"]
	assert_not_null(sec.get_node_or_null("Group_Infantry"))
	assert_not_null(sec.get_node_or_null("Group_Ranged"))
	var footman: String = (tab._unit_rows["footman"]["label"] as Label).text
	assert_string_contains(footman, "Footman")
	assert_string_contains(footman, Game.format_clock(Military.unit_train_time(town, "footman")), "train time shown")
	assert_string_contains(footman, "Strong vs", "counter hint shown")
	assert_string_contains(footman, "archers")
	assert_string_contains((tab._unit_rows["bowman"]["label"] as Label).tooltip_text, "Role: archers")


func test_counter_hints_follow_the_combat_matrix() -> void:
	assert_true(Combat.strong_vs("infantry").has("archer"), "footmen cut down archers")
	assert_true(Combat.weak_vs("infantry").has("archer") or Combat.weak_vs("infantry").has("slinger"))
	assert_false(Combat.strong_vs("spear").has("cavalry"), "no unit is cavalry, so it is not listed")
	assert_string_contains(Combat.counter_hint("bowman"), "footmen")


# --- AI ----------------------------------------------------------------------------

func test_ai_builds_military_and_fields_mixed_armies_by_ten_minutes() -> void:
	Game.new_game(5)
	Game.paused = true
	Game.ai_enabled = true
	var trained: Dictionary = {}
	var cb := func(town_id: String, unit_id: String, count: int) -> void:
		var t: Town = Game.town(town_id)
		if t == null or t.owner == Game.PLAYER_TOWN:
			return
		if not trained.has(t.owner):
			trained[t.owner] = {}
		var klass: String = Intel.unit_class(unit_id)
		trained[t.owner][klass] = int(trained[t.owner].get(klass, 0)) + count
	Game.training_finished.connect(cb)
	for i: int in 660:
		Game.step(1.0)
	Game.training_finished.disconnect(cb)
	var mixed: int = 0
	for id: String in Game.ai:
		var t: Town = Game.town(id)
		assert_gte(t.level("military"), 1, id + " built the Military")
		var classes: Dictionary = {}
		for src: Dictionary in [t.units, t.away]:
			for u: String in src:
				classes[Intel.unit_class(u)] = int(classes.get(Intel.unit_class(u), 0)) + int(src[u])
		gut.p("%s fields by 11:00: %s (trained %s)" % [id, classes, trained.get(t.owner, {})])
		if int(classes.get("infantry", 0)) > 0 and int(classes.get("ranged", 0)) > 0:
			mixed += 1
	assert_gte(mixed, 2, "most AI lords field infantry and ranged by ~10 minutes")
	for o: String in trained:
		assert_gt(int(trained[o].get("ranged", 0)), 0, o + " trains ranged units at the Military")

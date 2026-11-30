extends GutTest
## Issue #150: the minimap tracks every party the player can see and alerts
## on raid / capture launches (pings, notice, Sfx), and party markers click.

const MinimapScript := preload("res://scripts/ui/minimap.gd")

var map: Control


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	Game.new_game(41)
	Game.paused = true
	Game.ai_enabled = false
	Game.armies.clear()
	Game.warnings.clear()
	map = MinimapScript.new()
	map.size = Vector2(200, 200)
	add_child_autofree(map)


func after_each() -> void:
	MapGen.set_forts_enabled(false)
	Game.paused = false


func _army(town_id: String, units: Dictionary) -> Army:
	Town.add_units(Game.town(town_id).units, units)
	return Game.create_army(town_id, units)


## A road node where a lone baron army is outside the player's sight, or "".
func _hidden_node() -> String:
	var a: Army = _army("baron", {"footman": 1})
	var out: String = ""
	for id: String in Game.roads.nodes:
		a.station(id)
		if not Game.army_visible(a, Game.PLAYER_TOWN):
			out = id
			break
	Game.disband_army(a.id)
	Game.armies.erase(a)
	return out


func test_marker_shape_per_mode() -> void:
	var a: Army = _army("player", {"footman": 4})
	a.mode = Army.Mode.RAID
	assert_eq(MinimapScript.marker_shape(a), "triangle")
	a.mode = Army.Mode.CAPTURE
	assert_eq(MinimapScript.marker_shape(a), "diamond")
	a.mode = Army.Mode.REINFORCE
	assert_eq(MinimapScript.marker_shape(a), "circle")
	a.mode = Army.Mode.RETURN
	assert_eq(MinimapScript.marker_shape(a), "square")


func test_tracks_own_and_visible_parties_only() -> void:
	var mine: Army = _army("player", {"footman": 4})
	assert_true(map.tracked_armies().has(mine))
	var hidden: String = _hidden_node()
	if hidden == "":
		pending("every road node is in sight at this intel level")
		return
	var enemy: Army = _army("baron", {"footman": 3})
	enemy.station(hidden)
	assert_false(map.tracked_armies().has(enemy), "no intel, no marker")
	enemy.mode = Army.Mode.RAID
	enemy.order = Army.Order.RAID
	var horns: int = Sfx.party_horns
	var quiet: int = Sfx.party_alerts
	assert_false(map.announce_launch(enemy, "merchant"), "an unseen launch on someone else raises no alert")
	assert_eq(Sfx.party_horns + Sfx.party_alerts, horns + quiet)


func test_raid_on_the_player_pings_notifies_and_sounds_the_horn() -> void:
	var raider: Army = _army("baron", {"footman": 6})
	var horns: int = Sfx.party_horns
	var texts: Array[String] = []
	map.party_alert.connect(func(_id: int, text: String, about: bool) -> void:
		if about:
			texts.append(text))
	assert_true(Game.issue_order(raider.id, Army.Order.RAID, "player"))
	assert_eq(Sfx.party_horns, horns + 1, "horn when the player is the target")
	assert_eq(texts.size(), 1)
	assert_eq(texts[0], "Raid: Greywatch -> Your town")
	assert_eq(map.pings.size(), 2, "origin and target ripple")
	assert_eq(map.notices.size(), 1)
	map.scan_launches()
	assert_eq(Sfx.party_horns, horns + 1, "announced once")


func test_capture_between_rivals_uses_the_quiet_cue() -> void:
	var a: Army = _army("baron", {"footman": 12})
	var quiet: int = Sfx.party_alerts
	var horns: int = Sfx.party_horns
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, "fort_west"))
	# Fort attacks raise no town warning: the per-frame scan still catches it
	# while the party is still in the Baron's outskirts (in sight).
	map.scan_launches()
	assert_eq(Sfx.party_alerts, quiet + 1, "quiet cue for someone else's war")
	assert_eq(Sfx.party_horns, horns)
	assert_string_starts_with(String(map.notices[0]["text"]), "Capture: Greywatch -> ")


func test_players_own_launch_is_announced_quietly() -> void:
	var a: Army = _army("player", {"footman": 6})
	var quiet: int = Sfx.party_alerts
	assert_true(Game.issue_order(a.id, Army.Order.RAID, "baron"))
	assert_eq(Sfx.party_alerts, quiet + 1)
	assert_string_contains(String(map.notices[0]["text"]), "-> Greywatch")


func test_alerts_fade() -> void:
	var raider: Army = _army("baron", {"footman": 6})
	Game.issue_order(raider.id, Army.Order.RAID, "player")
	map._age_alerts(MinimapScript.PING_TIME + 0.1)
	assert_eq(map.pings.size(), 0)
	map._age_alerts(MinimapScript.NOTICE_TIME)
	assert_eq(map.notices.size(), 0)


func test_click_selects_own_party_and_only_centres_on_others() -> void:
	var mine: Army = _army("player", {"footman": 4})
	var clicked: Array[int] = []
	map.army_clicked.connect(func(id: int) -> void: clicked.append(id))
	var at: Vector2 = map.world_to_map(MinimapScript.army_world_pos(mine))
	assert_eq(map.party_at(at + Vector2(2, 1)), mine, "a marker is clickable")
	map.click_party(mine)
	assert_eq(clicked, [mine.id] as Array[int])
	var enemy: Army = _army("baron", {"footman": 3})
	map.click_party(enemy)
	assert_eq(clicked.size(), 1, "enemy parties are not selected")


func test_minimap_click_selects_the_army_in_the_match_ui() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(1)
	Game.paused = true
	var a: Army = _army("player", {"footman": 4})
	main.ui.minimap.click_party(a)
	assert_eq(String(main.ui.selection.get("kind", "")), "own_army")
	assert_eq(int(main.ui.selection.get("army", -1)), a.id)

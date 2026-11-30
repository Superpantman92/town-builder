extends GutTest

const CombatAlert := preload("res://scripts/ui/combat_alert.gd")


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	Game.new_game(3)
	watch_signals(AlertBus)



func after_each() -> void:
	MapGen.set_forts_enabled(false)

func test_incoming_alerts_only_for_watched_towns_and_offensive_modes() -> void:
	var army := Army.new()
	army.owner = "baron"
	Game.attack_warned.emit(army, "merchant")
	assert_signal_not_emitted(AlertBus, "raid_incoming")
	var player: String = Game.PLAYER_TOWN
	Game.attack_warned.emit(army, player)
	assert_signal_emitted_with_parameters(AlertBus, "raid_incoming", [player])
	Game.diplomacy.make_alliance(player, "merchant")
	army.mode = Army.Mode.CAPTURE
	Game.attack_warned.emit(army, "merchant")
	assert_signal_emitted_with_parameters(AlertBus, "capture_incoming", ["merchant"])
	Game.attack_warned.emit(army, "warlord")
	for mode: Army.Mode in [Army.Mode.REINFORCE, Army.Mode.RETURN, Army.Mode.INTERCEPT]:
		army.mode = mode
		Game.attack_warned.emit(army, player)
	assert_signal_emit_count(AlertBus, "raid_incoming", 1)
	assert_signal_emit_count(AlertBus, "capture_incoming", 1)


func test_launch_alerts_only_for_the_players_offensive_modes() -> void:
	var army := Army.new()
	army.owner = "baron"
	Game.army_sent.emit(army)
	army.mode = Army.Mode.CAPTURE
	Game.army_sent.emit(army)
	assert_signal_not_emitted(AlertBus, "raid_launched")
	assert_signal_not_emitted(AlertBus, "capture_launched")
	army.owner = Game.PLAYER_TOWN
	Game.army_sent.emit(army)
	army.mode = Army.Mode.RAID
	Game.army_sent.emit(army)
	for mode: Army.Mode in [Army.Mode.REINFORCE, Army.Mode.RETURN, Army.Mode.INTERCEPT]:
		army.mode = mode
		Game.army_sent.emit(army)
	assert_signal_emit_count(AlertBus, "raid_launched", 1)
	assert_signal_emit_count(AlertBus, "capture_launched", 1)


func test_flash_appearance_and_audio_for_each_alert() -> void:
	var alert := CombatAlert.new()
	add_child_autofree(alert)
	assert_false(alert.visible)
	assert_not_null(alert._swords.texture)
	assert_eq(alert.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var horns: int = Sfx.horns
	var capture_warnings: int = Sfx.capture_warnings
	var raids: int = Sfx.raids_launched
	var captures: int = Sfx.captures_launched

	AlertBus.raid_incoming.emit(Game.PLAYER_TOWN)
	_assert_flash(alert, "RAID", UiTheme.RED)
	assert_eq(Sfx.horns, horns + 1)
	AlertBus.capture_incoming.emit(Game.PLAYER_TOWN)
	_assert_flash(alert, "CAPTURE PARTY", Color("#FFAA5C"))
	AlertBus.raid_launched.emit()
	_assert_flash(alert, "RAID", UiTheme.GREEN)
	AlertBus.capture_launched.emit()
	_assert_flash(alert, "CAPTURE", Color("#7CB8FF"))
	AlertBus.tile_raided.emit(25)
	_assert_flash(alert, "RAID LOOT +25g", UiTheme.GOLD_LIGHT)
	assert_eq(Sfx.horns, horns + 1, "only incoming raids use the horn")
	assert_eq(Sfx.capture_warnings, capture_warnings + 1)
	assert_eq(Sfx.raids_launched, raids + 1)
	assert_eq(Sfx.captures_launched, captures + 1)
	for player: AudioStreamPlayer in Sfx.get_children():
		assert_gt((player.stream as AudioStreamWAV).data.size(), 0)
		assert_false(player.playing, "counter updates stay silent in headless Godot")


func test_new_alert_interrupts_dismissal_and_restarts_its_hold() -> void:
	var alert := CombatAlert.new()
	add_child_autofree(alert)
	AlertBus.raid_incoming.emit(Game.PLAYER_TOWN)
	var entering: Tween = alert.get_meta(UiMotion.TWEEN_KEY)
	entering.custom_step(UiMotion.SCALE_FADE_TIME + 0.01)
	assert_eq(alert.modulate.a, 1.0)
	assert_eq(alert.scale, Vector2.ONE)
	alert._hold.timeout.emit()
	assert_true(UiMotion.is_closing(alert))
	var leaving: Tween = alert.get_meta(UiMotion.TWEEN_KEY)
	AlertBus.capture_launched.emit()
	assert_false(leaving.is_valid())
	assert_false(UiMotion.is_closing(alert))
	assert_gt(alert._hold.time_left, CombatAlert.HOLD_TIME)
	_assert_flash(alert, "CAPTURE", Color("#7CB8FF"))
	alert._hold.timeout.emit()
	leaving = alert.get_meta(UiMotion.TWEEN_KEY)
	leaving.custom_step(UiMotion.SCALE_FADE_TIME + 0.01)
	assert_false(alert.visible)


func test_match_alerts_cover_incoming_warnings_and_formed_and_garrison_orders() -> void:
	var main: Node3D = preload("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	Game.ai_enabled = false
	var player: String = Game.PLAYER_TOWN
	# Several player armies at once need Military Intelligence (single-army rule).
	Game.player_town().research[Game.MILITARY_INTEL] = 1
	Game.player_town().set_level("military", 4)  # room for three armies
	Game.player_town().stock["gold"] = 500.0
	var warning: PanelContainer = main.get_node("UI/WarningBanner")
	var alert: CombatAlert = main.get_node("UI/CombatAlert")
	Game.town("baron").units["footman"] = 3
	assert_not_null(Game.send_army("baron", player, {"footman": 1}, Army.Mode.RAID))
	await wait_process_frames(1)
	_assert_flash(alert, "RAID", UiTheme.RED)
	assert_true(warning.visible)
	assert_true(warning.find_child("Respond_walls", true, false).visible)
	assert_almost_eq(alert.get_global_rect().get_center(), alert.get_viewport_rect().get_center(),
		Vector2.ONE, "the flash is centred in the viewport")
	assert_false(warning.get_global_rect().intersects(alert.get_global_rect()))

	Game.player_town().units["footman"] = 3
	var army: Army = Game.create_army(player, {"footman": 1})
	main.ui.select(ActionCatalog.sel_army(army.id))
	main.ui.begin_target("capture")
	assert_true(main.ui.click_target("fort_west"))
	_assert_flash(alert, "CAPTURE", Color("#7CB8FF"))
	assert_signal_emit_count(AlertBus, "capture_launched", 1)

	var picker: PanelContainer = main.ui.picker
	var free_army: Army = Game.create_army(player, {"footman": 1})
	picker.open("raid", "baron")
	for i: int in picker.options.size():
		if picker.options[i]["army"] == free_army.id:
			picker.pick(i)
			break
	assert_eq(picker.options[picker.picked]["army"], free_army.id)
	assert_not_null(picker.confirm())
	_assert_flash(alert, "RAID", UiTheme.GREEN)
	assert_signal_emit_count(AlertBus, "raid_launched", 1)

	picker.open("capture", "merchant")
	picker.pick(picker.options.size() - 1)
	assert_eq(picker.options[picker.picked]["army"], -1)
	assert_not_null(picker.confirm())
	_assert_flash(alert, "CAPTURE", Color("#7CB8FF"))
	assert_signal_emit_count(AlertBus, "capture_launched", 2)


func _assert_flash(alert: CombatAlert, text: String, color: Color) -> void:
	assert_true(alert.visible)
	assert_eq(alert.title.text, text)
	assert_eq(alert.title.get_theme_color("font_color"), color)
	assert_eq(alert._panel.border_color, color)

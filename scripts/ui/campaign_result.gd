extends ScreenPanel

var _shade: ColorRect


func _init() -> void:
	super("", Vector2(510, 440))
	name = "CampaignResult"
	theme = UiTheme.get_theme()
	z_index = 30
	close_button.hide()


func _ready() -> void:
	super._ready()
	hide()
	Game.match_ended.connect(show_result)
	if Game.match_over:
		show_result(Game.match_winner == Game.PLAYER_TOWN)


func show_result(won: bool) -> void:
	if _shade != null:
		return
	_shade = ColorRect.new()
	_shade.color = Color(0.04, 0.035, 0.03, 0.67)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.z_index = z_index - 1
	get_parent().add_child(_shade)
	var mission: Dictionary = Game.campaign.definition()
	title_label.text = "Mission complete" if won else "Mission failed"
	title_label.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT if won else Color("#ed8c75"))
	add_heading(String(mission["name"]))
	match Game.match_reason:
		"time":
			add_text("Time ran out.")
		"defeat":
			add_text("Your last town fell.")
		"crowns":
			add_text("%s reached the Crown target." % Game.owner_name(Game.match_winner))
	for row: Dictionary in Game.campaign.rows:
		CampaignGoals.add_row(content, row, 15)
	if won:
		var stars: int = Game.campaign.stars()
		var total: int = (mission.get("bonus", []) as Array).size()
		if total > 0:
			add_text("%d of %d bonus stars earned" % [stars, total])
	if not Game.campaign.story_skipped:
		add_text("%s · “%s”" % [Game.owner_name(String(mission["lord"])),
			String(mission["story"]["victory" if won else "defeat"])])
	var buttons := VBoxContainer.new()
	content.add_child(buttons)
	var next: String = Campaign.next_id(Game.campaign.mission_id)
	var can_advance: bool = won and Game.record_campaign_victory() == OK
	if can_advance and next != "":
		_button(buttons, "NextMission", "Next mission", _to_map.bind(next), true)
	elif can_advance:
		add_heading("The Road to the Crown is complete")
	elif won:
		var status: Label = add_text("Campaign progress could not be saved.")
		_button(buttons, "SaveCampaignProgress", "Retry saving progress", func() -> void:
			if Game.record_campaign_victory() == OK:
				_to_map(next if next != "" else CampaignMap.MAP_ROUTE)
			else:
				status.text = "Saving campaign progress failed again.", true)
	_button(buttons, "RetryMission", "Replay mission" if won else "Retry mission", _replay, not won)
	_button(buttons, "MissionMap", "Mission map", _to_map.bind(CampaignMap.MAP_ROUTE))
	open()


func _button(parent: VBoxContainer, id: String, text: String, action: Callable, primary: bool = false) -> void:
	var button := Button.new()
	button.name = id
	button.text = text
	button.custom_minimum_size.y = 38
	button.theme_type_variation = "GoldButton" if primary else "Button"
	button.pressed.connect(action)
	parent.add_child(button)


func _replay() -> void:
	Game.restart_match()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _to_map(route: String) -> void:
	CampaignMap.title_destination = route
	get_tree().change_scene_to_file(CampaignMap.MENU_SCENE)

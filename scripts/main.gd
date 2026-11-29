extends Node3D
## Main scene glue: clicks on the map, hotkeys, and which panel is open.

@onready var camera_rig: Node3D = $CameraRig
@onready var world: Node3D = $World
@onready var hud: PanelContainer = $UI/HUD
@onready var town_panel: PanelContainer = $UI/TownPanel
@onready var site_info: PanelContainer = $UI/SiteInfo
@onready var send_dialog: PanelContainer = $UI/SendArmyDialog
@onready var army_panel: PanelContainer = $UI/ArmyPanel
@onready var armies: Node3D = $Armies

const WarningBanner := preload("res://scripts/ui/warning_banner.gd")
const EndScreen := preload("res://scripts/ui/end_screen.gd")
const Tutorial := preload("res://scripts/ui/tutorial.gd")
const DiplomacyPanel := preload("res://scripts/ui/diplomacy_panel.gd")
const OfferPopup := preload("res://scripts/ui/offer_popup.gd")
const ArmyCommand := preload("res://scripts/ui/army_command.gd")
const RoutePreview := preload("res://scripts/world/route_preview.gd")
const EngagementLayer := preload("res://scripts/world/engagement_layer.gd")
const StressTest := preload("res://scripts/world/stress_test.gd")

var diplomacy: PanelContainer
## Phase A roster rail, command bar and radial.
var command: Control
var route_preview: Node3D


func _ready() -> void:
	town_panel.hide()
	site_info.hide()
	send_dialog.hide()
	army_panel.hide()
	hud.town_button_pressed.connect(toggle_town_panel)
	town_panel.send_army_requested.connect(open_send_dialog)
	site_info.send_army_requested.connect(open_send_dialog)
	Game.ai_enabled = true
	var battles := EngagementLayer.new()
	battles.name = "EngagementLayer"
	add_child(battles)
	route_preview = RoutePreview.new()
	route_preview.name = "RoutePreview"
	add_child(route_preview)
	command = ArmyCommand.new()
	command.name = "ArmyCommand"
	command.route_preview = route_preview
	$UI.add_child(command)
	command.army_selected.connect(func(id: int) -> void: armies.selected_id = id)
	var banner := WarningBanner.new()
	banner.anchor_left = 0.5
	banner.anchor_right = 0.5
	banner.offset_left = -290.0
	banner.offset_right = 290.0
	banner.offset_top = 40.0
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	$UI.add_child(banner)
	var tut := Tutorial.new()
	tut.anchor_left = 1.0
	tut.anchor_right = 1.0
	tut.anchor_top = 1.0
	tut.anchor_bottom = 1.0
	tut.offset_left = -400.0
	tut.offset_right = -10.0
	tut.offset_top = -130.0
	tut.offset_bottom = -10.0
	tut.grow_vertical = Control.GROW_DIRECTION_BEGIN
	$UI.add_child(tut)
	diplomacy = DiplomacyPanel.new()
	diplomacy.offset_left = 340.0
	diplomacy.offset_top = 44.0
	diplomacy.hide()
	$UI.add_child(diplomacy)
	var dip_btn := Button.new()
	dip_btn.name = "DiplomacyButton"
	dip_btn.text = "Diplomacy (G)"
	dip_btn.tooltip_text = "Relations, alliances, trade offers, Market swaps and the Lumbria Exchange"
	dip_btn.focus_mode = Control.FOCUS_NONE
	dip_btn.anchor_top = 1.0
	dip_btn.anchor_bottom = 1.0
	dip_btn.offset_left = 8.0
	dip_btn.offset_top = -40.0
	dip_btn.offset_bottom = -8.0
	dip_btn.offset_right = 138.0
	dip_btn.pressed.connect(toggle_diplomacy)
	$UI.add_child(dip_btn)
	var offer := OfferPopup.new()
	offer.anchor_left = 0.5
	offer.anchor_right = 0.5
	offer.offset_left = -200.0
	offer.offset_right = 200.0
	offer.offset_top = 130.0
	$UI.add_child(offer)
	var end := EndScreen.new()
	end.anchor_left = 0.5
	end.anchor_right = 0.5
	end.anchor_top = 0.5
	end.anchor_bottom = 0.5
	end.offset_left = -200.0
	end.offset_right = 200.0
	end.offset_top = -120.0
	end.offset_bottom = 120.0
	$UI.add_child(end)
	Game.match_ended.connect(_on_match_ended)
	focus_player()
	if Game.stress_test or StressTest.requested():
		Game.stress_test = false
		var st := StressTest.new()
		st.name = "StressTest"
		add_child(st)


func _exit_tree() -> void:
	Game.ai_enabled = false
	Game.has_view = false
	if Game.match_ended.is_connected(_on_match_ended):
		Game.match_ended.disconnect(_on_match_ended)


static func _side_color(owner: String, c: Color) -> Color:
	if owner == "player":
		return Color(0.2, 0.4, 0.85)
	if owner == "neutral":
		return Color(0.62, 0.32, 0.18)
	return c


func _on_match_ended(_won: bool) -> void:
	Game.paused = true


func toggle_diplomacy() -> void:
	diplomacy.visible = not diplomacy.visible
	if diplomacy.visible:
		diplomacy.refresh()


func focus_player() -> void:
	camera_rig.focus(Game.roads.position_of(Game.PLAYER_TOWN))


func toggle_town_panel() -> void:
	if town_panel.visible:
		town_panel.hide()
	else:
		open_site(Game.PLAYER_TOWN)


func open_send_dialog(target: String = "") -> void:
	send_dialog.open(Game.PLAYER_TOWN, target)


func open_army(army_id: int) -> void:
	army_panel.show_army(army_id)


func open_site(site_id: String) -> void:
	if site_id == Game.PLAYER_TOWN:
		site_info.hide()
		town_panel.show()
		town_panel.refresh()
	elif site_id != "":
		site_info.show_site(site_id)


func _process(_delta: float) -> void:
	camera_rig.set("order_keys", command.selected_id >= 0 and Game.army(command.selected_id) != null)
	# Fights far from here run the FAR sim (5 Hz, no projectile visuals).
	Game.view_point = camera_rig.position
	Game.has_view = true


## Space: jump the camera to the most recent battle (else home).
func focus_latest_battle() -> void:
	if not Game.engagements.is_empty():
		camera_rig.focus(Game.engagements[Game.engagements.size() - 1].center)
	elif Game.has_latest_battle:
		camera_rig.focus(Game.latest_battle_pos)
	else:
		focus_player()


func toggle_pause() -> void:
	if Game.match_over:
		return
	Game.paused = not Game.paused
	Game.speed_changed.emit(Game.speed)


## One action per key (docs 2.5). Army orders A R O W H B X live in
## ArmyCommand.KEYS and only fire while an army is selected; none of these
## keys overlaps them, so H is Halt and nothing else.
const HOTKEYS := {
	KEY_F: "focus_selection", KEY_SPACE: "focus_latest_battle", KEY_T: "toggle_town_panel",
	KEY_G: "toggle_diplomacy", KEY_P: "toggle_pause", KEY_1: "speed_1", KEY_2: "speed_2",
	KEY_3: "speed_3", KEY_ESCAPE: "back_out",
}


## F: centre on the selected army, else on the home town.
func focus_selection() -> void:
	var a: Army = Game.army(command.selected_id) if command.selected_id >= 0 else null
	if a != null:
		camera_rig.focus(a.position(Game.roads))
	else:
		focus_player()


func back_out() -> void:
	town_panel.hide()
	site_info.hide()
	send_dialog.hide()
	army_panel.hide()
	diplomacy.hide()


## Runs the action bound to `keycode`. False when the key is unbound.
func run_hotkey(keycode: int) -> bool:
	if not HOTKEYS.has(keycode):
		return false
	var action: String = HOTKEYS[keycode]
	if action.begins_with("speed_"):
		# Plain 1/2/3 set the speed (orders stay allowed while paused).
		Game.set_speed(Game.SPEEDS[int(action.substr(6)) - 1])
	else:
		call(action)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if command.handle_key((event as InputEventKey).keycode):
			get_viewport().set_input_as_handled()
			return
		if run_hotkey((event as InputEventKey).keycode):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and command.selected_id >= 0:
			var g: Vector3 = camera_rig.ground_at(mb.position)
			if not command.open_radial(world.site_at(g), mb.position):
				# Not an enemy town: intercept, hold at that road point.
				command.hold_here(g)
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var ground: Vector3 = camera_rig.ground_at(mb.position)
			if command.pending_order != Army.Order.NONE:
				command.click_target(world.site_at(ground))
				return
			var army_id: int = armies.army_at(ground)
			if army_id >= 0:
				var a: Army = Game.army(army_id)
				if a != null and a.owner == Game.PLAYER_TOWN and a.name != "":
					command.select(army_id)
				else:
					open_army(army_id)
			else:
				open_site(world.site_at(ground))

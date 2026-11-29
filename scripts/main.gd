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


func _ready() -> void:
	town_panel.hide()
	site_info.hide()
	send_dialog.hide()
	army_panel.hide()
	hud.town_button_pressed.connect(toggle_town_panel)
	town_panel.send_army_requested.connect(open_send_dialog)
	site_info.send_army_requested.connect(open_send_dialog)
	focus_player()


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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_H, KEY_SPACE:
				focus_player()
			KEY_T:
				toggle_town_panel()
			KEY_ESCAPE:
				town_panel.hide()
				site_info.hide()
				send_dialog.hide()
				army_panel.hide()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var ground: Vector3 = camera_rig.ground_at(mb.position)
			var army_id: int = armies.army_at(ground)
			if army_id >= 0:
				open_army(army_id)
			else:
				open_site(world.site_at(ground))

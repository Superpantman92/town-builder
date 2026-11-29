extends Node3D
## Main scene glue: clicks on the map, hotkeys, and which panel is open.

@onready var camera_rig: Node3D = $CameraRig
@onready var world: Node3D = $World
@onready var hud: PanelContainer = $UI/HUD
@onready var town_panel: PanelContainer = $UI/TownPanel
@onready var site_info: PanelContainer = $UI/SiteInfo


func _ready() -> void:
	town_panel.hide()
	site_info.hide()
	hud.town_button_pressed.connect(toggle_town_panel)
	focus_player()


func focus_player() -> void:
	camera_rig.focus(Game.roads.position_of(Game.PLAYER_TOWN))


func toggle_town_panel() -> void:
	if town_panel.visible:
		town_panel.hide()
	else:
		open_site(Game.PLAYER_TOWN)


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
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var ground: Vector3 = camera_rig.ground_at(mb.position)
			open_site(world.site_at(ground))

extends Node
## Player-facing combat events. The simulation remains the source of orders and warnings.

signal raid_incoming(target: String)
signal capture_incoming(target: String)
signal raid_launched
signal capture_launched
signal tile_raided(gold: int)


func _ready() -> void:
	Game.attack_warned.connect(_on_attack_warned)
	Game.army_sent.connect(notify_launch)


## Formed armies already exist when the UI orders them to march.
func notify_launch(army: Army) -> void:
	if army.owner != Game.PLAYER_TOWN:
		return
	match army.mode:
		Army.Mode.RAID:
			raid_launched.emit()
		Army.Mode.CAPTURE:
			capture_launched.emit()


func _on_attack_warned(army: Army, town_id: String) -> void:
	if not Game.watches(Game.PLAYER_TOWN, town_id):
		return
	match army.mode:
		Army.Mode.RAID:
			raid_incoming.emit(town_id)
		Army.Mode.CAPTURE:
			capture_incoming.emit(town_id)

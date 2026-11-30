extends Node
## Player-facing combat events. The simulation remains the source of orders and warnings.
## Bridges Game's launch/incoming signals (raids v3) and the older attack_warned /
## army_sent paths, de-duplicated per army so one launch makes one banner.

signal raid_incoming(target: String)
signal capture_incoming(target: String)
signal raid_launched
signal capture_launched
signal tile_raided(gold: int)

## "kind:army_id" -> Game.clock of the last emission.
var _seen: Dictionary = {}


func _ready() -> void:
	Game.attack_warned.connect(_on_attack_warned)
	Game.army_sent.connect(notify_launch)
	Game.raid_launched.connect(func(army_id: int, _targets: Array) -> void: _on_launch_id(army_id))
	Game.capture_launched.connect(func(army_id: int, _target: String) -> void: _on_launch_id(army_id))
	Game.raid_incoming.connect(func(target: String, army_id: int) -> void: _on_incoming_id(target, army_id))
	Game.capture_incoming.connect(func(target: String, army_id: int) -> void: _on_incoming_id(target, army_id))
	Game.match_started.connect(func() -> void: _seen.clear())


## Formed armies already exist when the UI orders them to march.
func notify_launch(army: Army) -> void:
	if army == null or army.owner != Game.PLAYER_TOWN:
		return
	match army.mode:
		Army.Mode.RAID:
			if _first("rl", army.id):
				raid_launched.emit()
		Army.Mode.CAPTURE:
			if _first("cl", army.id):
				capture_launched.emit()


func _on_launch_id(army_id: int) -> void:
	notify_launch(Game.army(army_id))


func _on_incoming_id(target: String, army_id: int) -> void:
	var a: Army = Game.army(army_id)
	if a != null:
		_on_attack_warned(a, target)


func _on_attack_warned(army: Army, town_id: String) -> void:
	if army.owner == Game.PLAYER_TOWN or not Game.watches(Game.PLAYER_TOWN, town_id):
		return
	match army.mode:
		Army.Mode.RAID:
			if _first("ri", army.id):
				raid_incoming.emit(town_id)
		Army.Mode.CAPTURE:
			if _first("ci", army.id):
				capture_incoming.emit(town_id)


## True the first time `kind` fires for this army within a few seconds.
func _first(kind: String, army_id: int) -> bool:
	var key: String = "%s:%d" % [kind, army_id]
	var now: float = Game.clock
	if _seen.has(key) and now - float(_seen[key]) < 5.0:
		return false
	_seen[key] = now
	return true

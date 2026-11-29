extends Node3D
## Spawns visuals for armies in sight and moves them along their roads.

const ARMY_SCENE: PackedScene = preload("res://scenes/art/army.tscn")

## army id -> visual node
var visuals: Dictionary = {}
## Army the player has selected (roster rail / click), or -1.
var selected_id: int = -1


func _ready() -> void:
	Game.army_removed.connect(_on_removed)


func _process(_delta: float) -> void:
	sync()


func sync() -> void:
	var visible_armies: Array[Army] = Game.visible_armies(Game.PLAYER_TOWN)
	var in_sight: Dictionary = {}
	var at_node: Dictionary = {}
	for a: Army in visible_armies:
		in_sight[a.id] = true
		if not visuals.has(a.id):
			var v: Node3D = ARMY_SCENE.instantiate()
			v.set("army_id", a.id)
			v.set("color", _color_of(a))
			v.position = a.position(Game.roads)
			add_child(v)
			visuals[a.id] = v
		visuals[a.id].sync(a)
		visuals[a.id].set("selected", a.id == selected_id)
		# In battle, the engagement layer draws every soldier instead.
		(visuals[a.id] as Node3D).visible = a.engagement_id < 0
		# Armies standing at the same node form up side by side in the square.
		if a.engagement_id >= 0 or a.state == Army.State.MARCHING or a.off_road:
			continue
		var k: String = a.location()
		var n: int = int(at_node.get(k, 0))
		at_node[k] = n + 1
		(visuals[a.id] as Node3D).position += Vector3(-6.0 + 6.0 * float(n), 0, 8.0)
	for id: int in visuals.keys():
		if not in_sight.has(id):
			_on_removed(id)


func _on_removed(id: int) -> void:
	if visuals.has(id):
		var visual: Node3D = visuals[id]
		visual.hide()
		visual.queue_free()
		visuals.erase(id)


func _color_of(a: Army) -> Color:
	var home: Town = Game.town(a.origin)
	return home.color if home != null else Palette.NEUTRAL


## Id of the army closest to a ground point within `radius`, or -1.
func army_at(p: Vector3, radius: float = 4.0) -> int:
	var best: int = -1
	var best_d: float = radius
	for a: Army in Game.visible_armies(Game.PLAYER_TOWN):
		var q: Vector3 = (visuals[a.id] as Node3D).position if visuals.has(a.id) else a.position(Game.roads)
		var d: float = Vector2(p.x, p.z).distance_to(Vector2(q.x, q.z))
		if d < best_d:
			best_d = d
			best = a.id
	return best

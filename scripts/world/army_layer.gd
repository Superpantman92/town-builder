extends Node3D
## Spawns visuals for armies in sight and moves them along their roads.

const ARMY_SCENE: PackedScene = preload("res://scenes/art/army.tscn")
const ARMY_VISUAL := preload("res://scripts/world/army_visual.gd")

## army id -> visual node
var visuals: Dictionary = {}
## Army the player has selected (roster rail / click), or -1.
var selected_id: int = -1
var _accessible_palette: bool
var _dust: MarchDust


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		_dust = MarchDust.new()
	Game.army_removed.connect(_on_removed)
	Settings.changed.connect(_refresh_palette)
	_accessible_palette = Settings.accessible_palette


func _refresh_palette() -> void:
	if _accessible_palette == Settings.accessible_palette:
		return
	_accessible_palette = Settings.accessible_palette
	for id: int in visuals.keys():
		_on_removed(id)
	sync()


func _process(delta: float) -> void:
	sync()
	if _dust != null:
		_dust.update(self, visuals, delta)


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
			v.set("foreign_host", CrisisLayer.is_foreign(a))
			v.position = a.position(Game.roads)
			add_child(v)
			visuals[a.id] = v
		var visual: Node3D = visuals[a.id]
		# In battle, the engagement layer draws every soldier instead.
		visual.visible = a.engagement_id < 0
		visual.set("selected", a.id == selected_id)
		visual.sync(a)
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
	if CrisisLayer.is_foreign(a):
		return CrisisLayer.FOREIGN_COLOR
	var home: Town = Game.town(a.origin)
	return Palette.lord(a.owner, home.color if home != null else Palette.NEUTRAL)


## Id of the army closest to a ground point, or -1. Each army is clickable
## within its visual's pick radius (7 close up, 16 zoomed out; issue #144),
## or `radius` when given. Your own armies get the full radius, others 60%,
## so your banner wins a crowded click.
func army_at(p: Vector3, radius: float = -1.0) -> int:
	var best: int = -1
	var best_score: float = 1.0
	for a: Army in Game.visible_armies(Game.PLAYER_TOWN):
		var v: Node3D = visuals.get(a.id)
		var q: Vector3 = v.position if v != null else a.position(Game.roads)
		var r: float = radius
		if r <= 0.0:
			r = float(v.call("pick_radius")) if v != null else ARMY_VISUAL.PICK_RADIUS
		if a.owner != Game.PLAYER_TOWN:
			r *= 0.6
		var score: float = Vector2(p.x, p.z).distance_to(Vector2(q.x, q.z)) / maxf(r, 0.01)
		if score <= best_score:
			best_score = score
			best = a.id
	return best

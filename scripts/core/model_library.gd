extends Node
## Autoloaded as `ModelLibrary` (docs/REDESIGN_ARMIES_UI.md 2.7). Maps model
## ids such as `unit_footman` or `wall_gate` to `.glb` scenes listed in
## `data/models.json`. A missing or unloadable model falls back to the
## primitive the caller builds, so art can be dropped in with no code changes.

const MODELS_PATH := "res://data/models.json"

## id -> res:// path
var mapping: Dictionary = {}
var _cache: Dictionary = {}


func _ready() -> void:
	reload()


func reload(path: String = MODELS_PATH) -> void:
	mapping.clear()
	_cache.clear()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	if data is Dictionary:
		var m: Variant = (data as Dictionary).get("models", {})
		if m is Dictionary:
			for id: String in m:
				mapping[id] = String(m[id])


## Points `id` at a model path (tests and modding; data/models.json is the normal route).
func set_model(id: String, path: String) -> void:
	mapping[id] = path
	_cache.erase(id)


func path_for(id: String) -> String:
	return String(mapping.get(id, ""))


## True when `id` maps to a model that exists in the project.
func has_model(id: String) -> bool:
	return scene_for(id) != null


func scene_for(id: String) -> PackedScene:
	if _cache.has(id):
		return _cache[id]
	var path: String = path_for(id)
	var scene: PackedScene = null
	if path != "" and ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is PackedScene:
			scene = res
	_cache[id] = scene
	return scene


## A new node for `id`: the mapped model, else `fallback.call()` (a Node3D
## built from primitives), else an empty Node3D.
func instance(id: String, fallback: Callable = Callable()) -> Node3D:
	var scene: PackedScene = scene_for(id)
	if scene != null:
		var n: Node = scene.instantiate()
		if n is Node3D:
			n.set_meta("model_id", id)
			return n
		n.free()
	if fallback.is_valid():
		var fb: Variant = fallback.call()
		if fb is Node3D:
			(fb as Node3D).set_meta("model_fallback", id)
			return fb
	var empty := Node3D.new()
	empty.set_meta("model_fallback", id)
	return empty

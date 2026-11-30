class_name StateHash
extends RefCounted
## Issue #217: canonical hash of the simulation state.
##
## Walks the same object graph as SaveGame (script variables of `Game` and of
## every object it reaches) but sorts dictionary keys and property names, so
## the hash depends only on *what* the state is, never on insertion order.
## Objects are numbered on first visit of that sorted walk (identity kept).
## Session-only and presentation variables are left out (see SKIP_ROOT).

## Game variables that are not simulation state: per-session flags, the camera,
## the time controls, and the replay / hash bookkeeping itself.
const SKIP_ROOT: Array[String] = ["speed", "view_point", "has_view", "recorder", "playback",
	"hash_trace", "hash_trace_print", "_tick_acc", "_in_step", "_cmd_depth", "tutorial_done"]

var _ids: Dictionary = {}
var _root: Object


## Hex SHA-256 (first 16 hex digits) of the canonical sim state of `game`.
static func of(game: Object) -> String:
	return digest(StateHash.new()._canon_root(game))


## The canonical tree hashed by of(): sorted [name, value, ...] of `game`.
func _canon_root(game: Object) -> Array:
	_root = game
	var props: Array = []
	var names: Array[String] = []
	for p: Dictionary in game.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var n: String = String(p["name"])
		if n in SaveGame.SKIP_GAME_VARS or n in SKIP_ROOT:
			continue
		names.append(n)
	names.sort()
	for n: String in names:
		props.append(n)
		props.append(_canon(game.get(n)))
	return props


## Hex digest of any canonical Variant tree.
static func digest(tree: Variant) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(tree))
	return ctx.finish().slice(0, 8).hex_encode()


func _canon(v: Variant) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			var o: Object = v
			if o == null or not is_instance_valid(o):
				return null
			if o == _root:
				return "\u0001root"
			if o is Node:
				return null
			if _ids.has(o):
				return ["\u0001ref", _ids[o]]
			_ids[o] = _ids.size()
			if o is RandomNumberGenerator:
				var r := o as RandomNumberGenerator
				return ["\u0001rng", r.seed, r.state]
			var names: Array[String] = []
			for p: Dictionary in o.get_property_list():
				if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE != 0:
					names.append(String(p["name"]))
			names.sort()
			var out: Array = ["\u0001obj", String((o.get_script() as Script).resource_path) if o.get_script() != null else o.get_class()]
			for n: String in names:
				out.append(n)
				out.append(_canon(o.get(n)))
			return out
		TYPE_ARRAY:
			var a: Array = v
			var out: Array = []
			out.resize(a.size())
			for i: int in a.size():
				out[i] = _canon(a[i])
			return out
		TYPE_DICTIONARY:
			var d: Dictionary = v
			var keys: Array = d.keys()
			var sort_keys: Dictionary = {}
			for k: Variant in keys:
				sort_keys[k] = "%02d:%s" % [typeof(k), var_to_str(k) if typeof(k) != TYPE_OBJECT else str(_canon(k))]
			keys.sort_custom(func(x: Variant, y: Variant) -> bool: return String(sort_keys[x]) < String(sort_keys[y]))
			var out: Array = ["\u0001dict"]
			for k: Variant in keys:
				out.append(sort_keys[k])
				out.append(_canon(d[k]))
			return out
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return null
	return v

class_name SaveGame
extends RefCounted
## Issue #170: save / load of a whole match.
##
## The match is an object graph rooted at the `Game` autoload: towns, forts,
## armies, engagements (with their BattleSim soldiers and projectiles),
## commanders, AI controllers, the order book, trade board, crowns, world
## events, rivalry, intel reports, the clock, difficulty and every RNG state.
## `snapshot()` walks that graph through the script variables of each object
## (no per-class code), so a new field on `Town` or `Army` is saved without
## touching this file. Objects keep their identity (an Army in `Game.armies`
## and in an engagement side is one object after loading), typed arrays and
## dictionaries keep their types, and RandomNumberGenerator keeps seed + state.
## Battles are saved exactly (every soldier, projectile and morale value), so
## a loaded match replays the same ticks as the original.
##
## Files are binary Variant blobs (`FileAccess.store_var`, no objects) under
## `user://saves/` (IndexedDB on the web): 3 manual slots and a 2-slot
## autosave rotation. A header carries MAGIC + VERSION and identifies the
## migration needed for older saves.

const MAGIC := "LUMBRIA_SAVE"
## Version 2 adds seeded maps. Version 1 matches migrate to Classic.
## Version 3 (issue #190) expands the Classic road network.
## Version 4 (issue #191) adds joint ops / aid (`Game.ops`) and always-assigned
## troops; older saves get a fresh `ops` and their loose units move into armies.
## Version 5 (issue #195) adds the late game (wonders, titles, crises).
## Version 6 (issue #202) adds the trade roads (caravans, embargoes); older
## saves get a fresh `trade_roads` (no caravans on the road).
## Version 7 (issue #209) adds town mood, edicts and reputation; older saves
## get a fresh `town_life` (every town at the starting mood, no edicts).
## Version 8 (issue #212) adds siege camps, engines and wall sections; older
## saves get a fresh `sieges` (no camps, undamaged walls).
## Version 9 (issue #214) adds the living chronicle (moments, heroes,
## grievances); older saves get a fresh, empty `chronicle`.
## Version 10 (issue #219) adds Diplomacy 3 (vassals, marriages, hostages,
## claims); older saves get a fresh, empty `accords`.
const VERSION := 10
const DIR := "user://saves"
const MANUAL_SLOTS := 3
const AUTOSAVE_SLOTS := 2
## Real seconds between autosaves during a match.
const AUTOSAVE_INTERVAL_S := 120.0
const INCOMPATIBLE := "Incompatible save (made by another version of the game)"

## Game variables that are per-session, not match state.
const SKIP_GAME_VARS: Array[String] = ["SPEEDS", "paused", "stress_test", "loaded_from_save", "allow_loose_units", "march_cost_mult",
	"_tick_acc", "_in_step", "_cmd_depth", "playback", "hash_trace", "hash_trace_print"]

const _REF := "\u0001ref"
const _ARR := "\u0001arr"
const _DICT := "\u0001dict"
const _ROOT := "\u0001root"

static var _by_name: Dictionary = {}
static var _names: Dictionary = {}


# --- graph encoding ---------------------------------------------------------

var _root: Object
var _ids: Dictionary = {}
var _entries: Array = []
var _queue: Array[Object] = []


## Encodes `game` (the Game node) as a plain Variant tree (no objects).
static func snapshot(game: Object) -> Dictionary:
	_ensure_registry()
	var enc := SaveGame.new()
	enc._root = game
	var root_props: Dictionary = {}
	for p: Dictionary in game.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var n: String = String(p["name"])
		if n in SKIP_GAME_VARS:
			continue
		root_props[n] = enc._enc(game.get(n))
	enc._drain()
	return {"root": root_props, "objects": enc._entries}


func _drain() -> void:
	while not _queue.is_empty():
		var o: Object = _queue.pop_back()
		var id: int = int(_ids[o])
		if o is RandomNumberGenerator:
			var r := o as RandomNumberGenerator
			_entries[id] = {"native": "rng", "seed": r.seed, "state": r.state}
			continue
		var props: Dictionary = {}
		for p: Dictionary in o.get_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
				continue
			var n: String = String(p["name"])
			props[n] = _enc(o.get(n))
		_entries[id] = {"class": _names.get(o.get_script(), ""), "props": props}


func _enc(v: Variant) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			var o: Object = v
			if o == null or not is_instance_valid(o):
				return null
			if o == _root:
				return {_ROOT: true}
			if o is Node:
				return null
			if _ids.has(o):
				return {_REF: _ids[o]}
			if not (o is RandomNumberGenerator) and not _names.has(o.get_script()):
				push_warning("SaveGame: unsaved object %s" % o)
				return null
			_ids[o] = _entries.size()
			_entries.append(null)
			_queue.append(o)
			return {_REF: _ids[o]}
		TYPE_ARRAY:
			var a: Array = v
			var out: Array = []
			out.resize(a.size())
			for i: int in a.size():
				out[i] = _enc(a[i])
			if a.is_typed():
				return {_ARR: out, "t": a.get_typed_builtin(), "c": a.get_typed_class_name(),
					"s": _names.get(a.get_typed_script(), "")}
			return out
		TYPE_DICTIONARY:
			var d: Dictionary = v
			var out: Dictionary = {}
			for k: Variant in d:
				out[k] = _enc(d[k])
			if d.is_typed():
				return {_DICT: out, "kt": d.get_typed_key_builtin(), "kc": d.get_typed_key_class_name(),
					"ks": _names.get(d.get_typed_key_script(), ""), "vt": d.get_typed_value_builtin(),
					"vc": d.get_typed_value_class_name(), "vs": _names.get(d.get_typed_value_script(), "")}
			return out
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return null
	return v


# --- graph decoding ---------------------------------------------------------

var _objs: Array = []


## Applies a snapshot to `game`. Returns "" or an error text.
static func restore(game: Object, snap: Dictionary, version: int = VERSION) -> String:
	_ensure_registry()
	if not snap.has("root") or not snap.has("objects"):
		return INCOMPATIBLE
	var dec := SaveGame.new()
	dec._root = game
	var entries: Array = snap["objects"]
	dec._objs.resize(entries.size())
	for i: int in entries.size():
		var e: Dictionary = entries[i]
		if String(e.get("native", "")) == "rng":
			dec._objs[i] = RandomNumberGenerator.new()
			continue
		var s: Script = _by_name.get(String(e.get("class", "")))
		if s == null:
			return INCOMPATIBLE
		dec._objs[i] = _instantiate(s)
	for i: int in entries.size():
		var e: Dictionary = entries[i]
		var o: Object = dec._objs[i]
		if o is RandomNumberGenerator:
			(o as RandomNumberGenerator).seed = int(e["seed"])
			(o as RandomNumberGenerator).state = int(e["state"])
			continue
		var props: Dictionary = e["props"]
		for n: String in props:
			o.set(n, dec._dec(props[n]))
	var root: Dictionary = snap["root"]
	if not root.has("map_data"):
		root = root.duplicate()
		root["map_style"] = MapGen.CLASSIC
		root["map_size"] = MapGen.NORMAL
		root["map_data"] = MapGen.generate(0)
	if not root.has("ops"):
		root = root.duplicate()
		var fresh := AllianceOps.new()
		fresh.reset()
		game.set("ops", fresh)
	if not root.has("campaign"):
		game.set("campaign", Campaign.new())
	for n: String in root:
		game.set(n, dec._dec(root[n]))
	if not root.has("scouted_tracks"):
		game.set("scouted_tracks", {})
	if version < 3 and game.get("map_style") == MapGen.CLASSIC:
		_upgrade_classic(game)
	if not root.has("late_game"):
		# Saves before version 5 have no late game: start a fresh one.
		var lg := LateGame.new()
		lg.reset(int(game.get("match_seed")))
		game.set("late_game", lg)
	if not root.has("trade_roads"):
		var tr := TradeRoads.new()
		tr.reset(int(game.get("match_seed")))
		game.set("trade_roads", tr)
	if not root.has("town_life"):
		var tl := TownMood.new()
		tl.reset(int(game.get("match_seed")))
		game.set("town_life", tl)
		game.set("_life_acc", 0.0)
	if not root.has("sieges"):
		var sw := SiegeWarfare.new()
		sw.reset(int(game.get("match_seed")))
		game.set("sieges", sw)
	if not root.has("accords"):
		var ac := Accords.new()
		ac.reset(int(game.get("match_seed")))
		game.set("accords", ac)
	if not root.has("chronicle"):
		var ch := Chronicle.new()
		ch.reset(int(game.get("match_seed")))
		game.set("chronicle", ch)
	for o: Object in dec._objs:
		if o != null and o.has_method("_after_load"):
			o.call("_after_load")
	if game.has_method("_after_load"):
		game.call("_after_load")
	return ""


static func _upgrade_classic(game: Object) -> void:
	var layout: Dictionary = MapGen.generate(0)
	var updated: RoadGraph = RoadGraph.from_dict(layout)
	var roads: RoadGraph = game.get("roads")
	# Keep the shared graph object. The expanded layout retains every old edge
	# at its original coordinates, including edges with armies mid-march.
	roads.nodes = updated.nodes
	roads.edges = updated.edges
	roads.adjacency = updated.adjacency
	roads.terrain = updated.terrain
	roads.routes = updated.routes
	roads.march_speeds = updated.march_speeds
	game.set("map_data", layout)


func _dec(v: Variant) -> Variant:
	match typeof(v):
		TYPE_ARRAY:
			var a: Array = v
			var out: Array = []
			out.resize(a.size())
			for i: int in a.size():
				out[i] = _dec(a[i])
			return out
		TYPE_DICTIONARY:
			var d: Dictionary = v
			if d.has(_REF):
				return _objs[int(d[_REF])]
			if d.has(_ROOT):
				return _root
			if d.has(_ARR):
				var items: Array = _dec(d[_ARR])
				var typed := Array([], int(d["t"]), StringName(d["c"]), _script_or_null(String(d["s"])))
				typed.assign(items)
				return typed
			if d.has(_DICT):
				var inner: Dictionary = _dec(d[_DICT])
				var td := Dictionary({}, int(d["kt"]), StringName(d["kc"]), _script_or_null(String(d["ks"])),
					int(d["vt"]), StringName(d["vc"]), _script_or_null(String(d["vs"])))
				td.assign(inner)
				return td
			var out: Dictionary = {}
			for k: Variant in d:
				out[k] = _dec(d[k])
			return out
	return v


static func _script_or_null(n: String) -> Variant:
	return _by_name.get(n, null) if n != "" else null


## New instance of `s`, filling required `_init` arguments with empty values.
static func _instantiate(s: Script) -> Object:
	var argc: int = 0
	var types: Array[int] = []
	for m: Dictionary in s.get_script_method_list():
		if String(m["name"]) == "_init":
			var args: Array = m["args"]
			argc = args.size() - (m["default_args"] as Array).size()
			for i: int in argc:
				types.append(int((args[i] as Dictionary)["type"]))
			break
	var argv: Array = []
	for t: int in types:
		argv.append(type_convert(null, t) if t != TYPE_NIL and t != TYPE_OBJECT else null)
	return s.callv("new", argv)


## Maps class names to scripts: every global class under res://scripts/ and
## its inner classes ("BattleSim.Soldier").
static func _ensure_registry() -> void:
	if not _by_name.is_empty():
		return
	var globals: Array[Script] = []
	for c: Dictionary in ProjectSettings.get_global_class_list():
		var path: String = String(c["path"])
		if not path.begins_with("res://scripts/"):
			continue
		var s: Script = load(path)
		if s == null:
			continue
		_by_name[String(c["class"])] = s
		_names[s] = String(c["class"])
		globals.append(s)
	for s: Script in globals:
		_add_inner(String(_names[s]), s)


static func _add_inner(prefix: String, s: Script) -> void:
	var consts: Dictionary = s.get_script_constant_map()
	for k: String in consts:
		var v: Variant = consts[k]
		if v is GDScript and not _names.has(v):
			var n: String = "%s.%s" % [prefix, k]
			_by_name[n] = v
			_names[v] = n
			_add_inner(n, v)


# --- state hash (tests, desync checks) ---------------------------------------

## Hash of the whole match state (same snapshot, same hash).
static func state_hash(game: Object) -> int:
	return hash(var_to_bytes(snapshot(game)))


# --- files -------------------------------------------------------------------

static func slot_path(slot: String) -> String:
	return "%s/%s.sav" % [DIR, slot]


static func manual_slots() -> Array[String]:
	var out: Array[String] = []
	for i: int in MANUAL_SLOTS:
		out.append("slot%d" % (i + 1))
	return out


static func autosave_slots() -> Array[String]:
	var out: Array[String] = []
	for i: int in AUTOSAVE_SLOTS:
		out.append("auto%d" % (i + 1))
	return out


## Short summary written next to the state (menus read only this).
static func describe(game: Object) -> Dictionary:
	var held: int = 0
	if game.has_method("towns_held"):
		held = int(game.call("towns_held", "player"))
	var info: Dictionary = {"clock": float(game.get("clock")), "difficulty": String(game.get("difficulty")),
		"seed": int(game.get("match_seed")), "map_style": String(game.get("map_style")),
		"map_size": String(game.get("map_size")), "towns": held, "saved_unix": int(Time.get_unix_time_from_system())}
	var campaign: Campaign = game.get("campaign")
	if campaign != null and campaign.active():
		info["mission"] = campaign.mission_id
	return info


## Writes the match to `slot`. Returns "" or an error text.
static func save_to(game: Object, slot: String) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var info: Dictionary = describe(game)
	info["serial"] = _max_serial() + 1
	var f := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if f == null:
		return "Could not write the save (%s)" % error_string(FileAccess.get_open_error())
	f.store_var({"magic": MAGIC, "version": VERSION, "info": info, "slot": slot})
	f.store_var(snapshot(game))
	f.close()
	if OS.has_feature("web"):
		# Flush IndexedDB now: the tab may close right after a hide autosave.
		JavaScriptBridge.eval("if (window.FS && FS.syncfs) { FS.syncfs(false, function(){}); }", true)
	return ""


## Header of `slot`: {} when empty, {"error": text} when unreadable.
static func read_header(slot: String) -> Dictionary:
	var path: String = slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"error": "Could not read the save"}
	var h: Variant = f.get_var()
	if typeof(h) != TYPE_DICTIONARY or String((h as Dictionary).get("magic", "")) != MAGIC \
			or int((h as Dictionary).get("version", -1)) not in [1, 2, 3, 4, 5, 6, 7, 8, 9, VERSION]:
		return {"error": INCOMPATIBLE}
	return h


## Loads `slot` into `game`. Returns "" or an error text (the game is left
## untouched when the header or format is wrong).
static func load_from(game: Object, slot: String) -> String:
	var h: Dictionary = read_header(slot)
	if h.is_empty():
		return "Empty save slot"
	if h.has("error"):
		return String(h["error"])
	var f := FileAccess.open(slot_path(slot), FileAccess.READ)
	if f == null:
		return "Could not read the save"
	f.get_var()
	var snap: Variant = f.get_var()
	if typeof(snap) != TYPE_DICTIONARY:
		return INCOMPATIBLE
	return restore(game, snap, int(h["version"]))


static func delete_slot(slot: String) -> void:
	if FileAccess.file_exists(slot_path(slot)):
		DirAccess.remove_absolute(slot_path(slot))


static func _max_serial() -> int:
	var m: int = 0
	for s: String in autosave_slots() + manual_slots():
		var h: Dictionary = read_header(s)
		if not h.is_empty() and not h.has("error"):
			m = maxi(m, int((h["info"] as Dictionary).get("serial", 0)))
	return m


## Next autosave slot: the empty or oldest of the rotation.
static func next_autosave_slot() -> String:
	var best: String = ""
	var best_time: int = 0
	for s: String in autosave_slots():
		var h: Dictionary = read_header(s)
		if h.is_empty() or h.has("error"):
			return s
		var t: int = int((h["info"] as Dictionary).get("serial", 0))
		if best == "" or t < best_time:
			best = s
			best_time = t
	return best


## Writes the next autosave in the rotation; returns the slot used or "".
static func autosave(game: Object) -> String:
	var s: String = next_autosave_slot()
	return s if save_to(game, s) == "" else ""


## Newest readable save of `slots` (default: every slot), or "".
static func latest(slots: Array[String] = []) -> String:
	if slots.is_empty():
		slots = autosave_slots() + manual_slots()
	var best: String = ""
	var best_time: int = -1
	for s: String in slots:
		var h: Dictionary = read_header(s)
		if h.is_empty() or h.has("error"):
			continue
		var t: int = int((h["info"] as Dictionary).get("serial", 0))
		if t > best_time:
			best = s
			best_time = t
	return best

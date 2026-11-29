class_name Army
extends RefCounted
## One army marching along the road graph (GDD section 5).

enum Mode { RAID, CAPTURE, REINFORCE, RETURN, INTERCEPT }

const MODE_NAMES: Array[String] = ["Raid", "Capture", "Reinforce", "Return", "Intercept"]

var id: int = 0
var owner: String = ""
## Town the units belong to (pop, upkeep, where they go home).
var origin: String = ""
## Node id the army is walking to.
var target: String = ""
var mode: Mode = Mode.RAID
## Unit id -> count.
var units: Dictionary = {}
## Resource id -> amount carried home.
var loot: Dictionary = {}
## Raid option: burn up to 2 outer fields.
var burn_fields: bool = false
## Node ids from the start node to `target`.
var path: Array[String] = []
var path_length: float = 0.0
var travelled: float = 0.0
## Metres per second of game time.
var speed: float = 1.0
## INTERCEPT: id of the incoming army this one waits for at `target`.
var intercept_army: int = -1
var _roads_ref: RoadGraph


static func create(p_id: int, p_owner: String, p_origin: String, p_target: String, p_mode: Mode, p_units: Dictionary, roads: RoadGraph) -> Army:
	var a := Army.new()
	a.id = p_id
	a.owner = p_owner
	a.origin = p_origin
	a.target = p_target
	a.mode = p_mode
	a.units = p_units.duplicate()
	a.path = roads.shortest_path(p_origin, p_target)
	a.path_length = roads.path_length(a.path)
	a.speed = march_speed(a.units)
	a._roads_ref = roads
	return a


## Slowest unit speed x the map scale constant.
static func march_speed(p_units: Dictionary) -> float:
	var slowest: float = INF
	for u: String in p_units:
		if int(p_units[u]) > 0:
			slowest = minf(slowest, float(Defs.unit(u)["speed"]))
	if slowest == INF:
		slowest = 1.0
	return slowest * float(Defs.mil("march_speed_scale"))


static func total_carry(p_units: Dictionary) -> float:
	var c: float = 0.0
	for u: String in p_units:
		c += float(Defs.unit(u)["carry"]) * int(p_units[u])
	return c


func size() -> int:
	return Town.count_units(units)


func progress() -> float:
	if path_length <= 0.0:
		return 1.0
	return clampf(travelled / path_length, 0.0, 1.0)


func eta() -> float:
	return maxf(path_length - travelled, 0.0) / maxf(speed, 0.001)


func arrived() -> bool:
	return travelled >= path_length


## Walks for dt seconds. Returns true when the army reaches its target.
func advance(dt: float) -> bool:
	travelled = minf(travelled + speed * dt, path_length)
	return arrived()


func can_recall() -> bool:
	return recall_block_reason() == ""


func recall_block_reason() -> String:
	if mode == Mode.RETURN:
		return "Already returning"
	if progress() >= float(Defs.mil("recall_max_progress")):
		return "Too close to recall (%d%%)" % roundi(float(Defs.mil("recall_max_progress")) * 100.0)
	return ""


## Turns the army around on the spot; it walks back what it travelled.
func recall() -> bool:
	if not can_recall():
		return false
	turn_home()
	return true


## Mode RETURN, path reversed from the current position back to `origin`.
func turn_home() -> void:
	var back: Array[String] = path.duplicate()
	back.reverse()
	path = back
	travelled = maxf(path_length - travelled, 0.0)
	target = origin
	mode = Mode.RETURN


func position(roads: RoadGraph) -> Vector3:
	return roads.position_along(path, travelled)


## Road edge [from, to] the army is on now (both the last node when waiting).
func current_edge() -> Array[String]:
	if path.size() < 2:
		var n: String = path[0] if not path.is_empty() else origin
		return [n, n]
	var left: float = travelled
	for i: int in range(1, path.size()):
		var seg: float = _seg_len(i)
		if left < seg or i == path.size() - 1:
			if left >= seg:
				return [path[i], path[i]]
			return [path[i - 1], path[i]]
		left -= seg
	return [path[path.size() - 1], path[path.size() - 1]]


func _seg_len(i: int) -> float:
	if _roads_ref == null:
		return 0.0
	return _roads_ref.position_of(path[i - 1]).distance_to(_roads_ref.position_of(path[i]))


## True when both armies stand on the same road edge (a node counts as on
## every edge that touches it).
static func share_edge(a: Army, b: Army) -> bool:
	var ea: Array[String] = a.current_edge()
	var eb: Array[String] = b.current_edge()
	if ea[0] == ea[1]:
		return eb.has(ea[0])
	if eb[0] == eb[1]:
		return ea.has(eb[0])
	return (ea[0] == eb[0] and ea[1] == eb[1]) or (ea[0] == eb[1] and ea[1] == eb[0])


func mode_name() -> String:
	return MODE_NAMES[mode]


## Path nodes still ahead of the army, excluding its target (intercept spots).
func nodes_ahead() -> Array[String]:
	var out: Array[String] = []
	var dist: float = 0.0
	for i: int in range(1, path.size() - 1):
		dist += _seg_len(i)
		if dist > travelled + 0.01:
			out.append(path[i])
	return out

class_name Army
extends RefCounted
## One army marching along the road graph (GDD section 5).

enum Mode { RAID, CAPTURE, REINFORCE, RETURN, INTERCEPT }

const MODE_NAMES: Array[String] = ["Raid", "Capture", "Reinforce", "Return", "Intercept"]

## Redesign Phase A orders (docs/REDESIGN_ARMIES_UI.md 1.2). NONE = idle.
enum Order { NONE, ATTACK, RAID, DEFEND_OUTSKIRTS, DEFEND_WALLS, RETURN, HALT, RETREAT }
const ORDER_NAMES: Array[String] = ["Idle", "Attack", "Raid", "Defend Outskirts", "Defend Walls", "Return", "Halt", "Retreat"]
## Command bar hotkeys, one per order (NONE has none).
const ORDER_KEYS: Array[String] = ["", "A", "R", "O", "W", "B", "H", "X"]
## Banner order icons: sword, torch, shield, tower (+ return / halt / retreat).
const ORDER_ICONS: Array[String] = ["", "⚔", "🔥", "🛡", "♜", "↩", "✋", "⚑"]

## IDLE: standing at a node (`location`). MARCHING: walking `path`.
## DEPLOYED: holding a town (defend orders). HALTED: holding on the road.
enum State { IDLE, MARCHING, DEPLOYED, HALTED }
const STATE_NAMES: Array[String] = ["Idle", "Marching", "Deployed", "Halted"]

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
## Phase A army entity. Display name ("1st Army") and order state.
var name: String = ""
var order: Order = Order.NONE
var state: State = State.MARCHING
## Town or node the current order is about (attack / raid / defend target).
var order_target: String = ""
## Legacy send_army / AI armies disband into the garrison when they get home;
## player armies made with Game.create_army stay formed up in the square.
var disband_on_return: bool = true
## Speed multiplier (RETREAT runs faster).
var speed_mult: float = 1.0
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
	a.peak_size = a.size()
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
	if state != State.MARCHING:
		return 0.0
	return maxf(path_length - travelled, 0.0) / maxf(speed * speed_mult, 0.001)


## Seconds to walk `distance` metres with these units (ETA maths).
static func eta_for(distance: float, p_units: Dictionary, mult: float = 1.0) -> float:
	return distance / maxf(march_speed(p_units) * mult, 0.001)


func arrived() -> bool:
	return travelled >= path_length


## Walks for dt seconds. Returns true when the army reaches its target.
func advance(dt: float) -> bool:
	if state != State.MARCHING:
		return false
	travelled = minf(travelled + speed * speed_mult * dt, path_length)
	return arrived()


## Node the army stands on when it is not between two nodes, else "".
func location() -> String:
	var e: Array[String] = current_edge()
	return e[0] if e[0] == e[1] else ""


## Route from where the army stands now to `dest`: {"path", "length",
## "travelled"} with the first edge partly walked when it is mid-road.
## Empty "path" when unreachable.
func route_to(dest: String, roads: RoadGraph) -> Dictionary:
	var e: Array[String] = current_edge()
	if e[0] == e[1]:
		var p: Array[String] = roads.shortest_path(e[0], dest)
		return {"path": p, "length": roads.path_length(p), "travelled": 0.0}
	var here: Vector3 = position(roads)
	var da: float = here.distance_to(roads.position_of(e[0]))
	var db: float = here.distance_to(roads.position_of(e[1]))
	var via_a: Array[String] = roads.shortest_path(e[0], dest)
	var via_b: Array[String] = roads.shortest_path(e[1], dest)
	var best: Dictionary = {"path": [] as Array[String], "length": 0.0, "travelled": 0.0}
	var best_cost: float = INF
	# Through a: walk back from b towards a, so the path starts [b, a, ...].
	if not via_a.is_empty():
		var cost_a: float = da + roads.path_length(via_a)
		if cost_a < best_cost:
			best_cost = cost_a
			var pa: Array[String] = [e[1]]
			pa.append_array(via_a)
			best = {"path": pa, "length": roads.path_length(pa), "travelled": db}
	if not via_b.is_empty():
		var cost_b: float = db + roads.path_length(via_b)
		if cost_b < best_cost:
			var pb: Array[String] = [e[0]]
			pb.append_array(via_b)
			best = {"path": pb, "length": roads.path_length(pb), "travelled": da}
	return best


## Starts walking `route` (from route_to).
func follow(route: Dictionary) -> void:
	path = (route["path"] as Array[String]).duplicate()
	path_length = float(route["length"])
	travelled = float(route["travelled"])
	target = path[path.size() - 1] if not path.is_empty() else target
	state = State.MARCHING


## Stands still at `node`.
func station(node: String, p_state: State = State.IDLE) -> void:
	path = [node]
	path_length = 0.0
	travelled = 0.0
	target = node
	state = p_state


## Progress of the current offensive march (0..1), or 0 when not attacking.
func offensive_progress() -> float:
	if state != State.MARCHING or (order != Order.ATTACK and order != Order.RAID):
		return 0.0
	return progress()


## True when the 75% recall lock forbids any new order.
func order_locked() -> bool:
	return offensive_progress() >= float(Defs.mil("recall_max_progress"))


func order_name() -> String:
	return ORDER_NAMES[order]


func order_icon() -> String:
	return ORDER_ICONS[order]


## Combat strength 0..1 relative to the army at its largest.
var peak_size: int = 0


func strength() -> float:
	return clampf(float(size()) / maxf(float(peak_size), 1.0), 0.0, 1.0)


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
	if order != Order.NONE and _roads_ref != null:
		if order != Order.RETREAT:
			order = Order.RETURN
		mode = Mode.RETURN
		if location() == origin:
			station(origin)
			return
		var r: Dictionary = route_to(origin, _roads_ref)
		if not (r["path"] as Array).is_empty():
			follow(r)
			return
	state = State.MARCHING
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

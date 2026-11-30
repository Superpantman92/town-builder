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
## Short text tags (the bundled fonts carry no symbol glyphs for these).
const ORDER_ICONS: Array[String] = ["", "ATK", "RAID", "DEF", "WALL", "RET", "HALT", "CAP"]

## IDLE: standing at a node (`location`). MARCHING: walking `path`.
## DEPLOYED: holding a town (defend orders). HALTED: holding on the road.
## RAIDING: off the road in a town's outskirts, looting fields (Phase B1).
enum State { IDLE, MARCHING, DEPLOYED, HALTED, RAIDING }
const STATE_NAMES: Array[String] = ["Idle", "Marching", "Deployed", "Halted", "Raiding"]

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
## Deprecated save/UI field: raids now always burn every tile. The sim never
## reads it; kept so old saves and the army info text do not break.
var burn_fields: bool = false
## Multi-target raid list: [{town_id, plot}, ...] (max raid_max_targets).
## Empty means the single-target API picks the town's richest fields.
var raid_targets: Array[Dictionary] = []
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
## Phase B1 map combat: id of the Engagement this army fights in, or -1.
## Engaged armies stand still; the battle line is drawn by the engagement.
var engagement_id: int = -1
## Seconds of the 3 s re-form left after winning a fight (no marching).
var reform_left: float = 0.0
## "Fight to the last": never auto-retreat at low strength (docs 1.4).
var fight_to_last: bool = false
## Off the road (raiding fields, deployed in the outskirts) at `world_pos`.
var off_road: bool = false
var world_pos: Vector3 = Vector3.ZERO
## Walking reinforcement: id of the formed army it marches to merge into (-1
## for a normal army). Unnamed, so it never takes a formed-army cap slot.
var reinforce_target: int = -1
## Last node routed to, so the walker only repaths when its target moves on.
var reinforce_goal: String = ""
## Outskirts raid progress: {"town", "fields", "i", "t", "entry", "leaving"}.
var raid: Dictionary = {}
## Arrow damage taken from wall archers not yet enough to kill a unit.
var wounds: float = 0.0
## Combat v2 stance id (data/combat.json "stances"): aggressive, balanced,
## defensive (shield wall) or skirmish. Chosen at launch or while marching.
var stance: String = "balanced"
## Combat v3 (issue #161): commander leading this army (null = none).
var commander: Commander = null
## Veterancy points (Commander.vet_rank: Green / Seasoned / Veteran / Elite).
var veterancy: float = 0.0
## Issue #170: Focus target tactic (melee go for ranged / siege; data/tactics.json).
var focus_target: bool = false
## Issue #212: at enemy walls "assault" storms at once, "invest" pitches a
## siege camp; "" lets the AI choose (the player's default is assault).
var siege_plan: String = ""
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
	if state != State.MARCHING or engagement_id >= 0:
		return 0.0
	return reform_left + maxf(path_length - travelled, 0.0) / maxf(speed * speed_mult * stance_march_mult(), 0.001)


## Seconds to walk `distance` metres with these units (ETA maths).
static func eta_for(distance: float, p_units: Dictionary, mult: float = 1.0) -> float:
	return distance / maxf(march_speed(p_units) * mult, 0.001)


func arrived() -> bool:
	return travelled >= path_length


## Walks for dt seconds. Returns true when the army reaches its target.
func advance(dt: float) -> bool:
	if engagement_id >= 0:
		return false
	if reform_left > 0.0:
		var use: float = minf(dt, reform_left)
		reform_left -= use
		dt -= use
	if state != State.MARCHING or dt <= 0.0:
		return false
	travelled = minf(travelled + speed * speed_mult * stance_march_mult() * dt, path_length)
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
	# Off the road looting, the army is at the end of its march: always recallable.
	if state == State.RAIDING:
		return ""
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
	off_road = false
	raid = {}
	raid_targets.clear()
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
	if off_road:
		return world_pos
	return roads.position_along(path, travelled)


## Road distance still to walk until node `node` on the path (INF if not ahead).
func distance_to_node(node: String) -> float:
	var dist: float = 0.0
	for i: int in range(1, path.size()):
		dist += _seg_len(i)
		if path[i] == node and dist > travelled + 0.01:
			return dist - travelled
	return INF


## Free carry left for more loot. Gold ignores carry (Market v3).
func carry_left() -> float:
	var used: float = 0.0
	for r: String in loot:
		if r == "gold":
			continue
		used += float(loot[r])
	return maxf(total_carry(units) - used, 0.0)


func add_loot(more: Dictionary) -> void:
	for r: String in more:
		loot[r] = float(loot.get(r, 0.0)) + float(more[r])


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


## March speed factor of the stance (shield walls plod, charges hurry).
func stance_march_mult() -> float:
	var m: float = Combat.stance_value(stance, "march_speed", 1.0)
	if commander != null and commander.is_ready():
		# Combat v3: a Raider commander marches faster.
		m *= commander.effect("march_speed")
	return m


## Sets the stance; false for an unknown id.
func set_stance(stance_id: String) -> bool:
	if not Combat.valid_stance(stance_id):
		return false
	stance = stance_id
	return true


## Combat v3: veterancy rank name ("Green" .. "Elite").
func veterancy_name() -> String:
	return Commander.vet_rank_name(veterancy)


## Adds `n` fresh (Green) recruits' worth of dilution to the veterancy.
func dilute_veterancy(old_size: int, added: int) -> void:
	veterancy = Commander.vet_merge(veterancy, old_size, 0.0, added)

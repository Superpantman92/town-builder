class_name Engagement
extends RefCounted
## A real-time battle on the world map (docs/REDESIGN_ARMIES_UI.md 1.3-1.5).
## Wraps a ROAD-context BattleSim in a local frame: side 0 stands at -y,
## side 1 at +y, and `fwd` points from side 0 to side 1 on the ground. Any
## number of armies can join either side while it runs. Pure logic: `Game`
## owns the list, steps it, and applies the results to the armies.

var id: int = 0
## Centre of the engagement zone on the map (y = 0).
var center: Vector3 = Vector3.ZERO
## Ground direction from side 0 to side 1, and its right-hand normal.
var fwd: Vector3 = Vector3(0, 0, 1)
var right: Vector3 = Vector3(1, 0, 0)
var sim: BattleSim
## Armies per side (Army objects), in join order.
var sides: Array[Array] = [[], []]
## Seconds left of the 2 s DEPLOY into a battle line.
var deploy_left: float = 0.0
## Seconds since the engagement started.
var age: float = 0.0
## Town whose outskirts this is fought in, or "" on a road.
var site_id: String = ""
## army id -> seconds left in the free-hit retreat window.
var retreating: Dictionary = {}
## army id -> true once the army has left (retreated or was applied).
var left: Dictionary = {}
## army id -> units it brought into the fight.
var joined_units: Dictionary = {}
## army id -> {unit id: soldiers spawned}.
var spawned: Dictionary = {}
## Loot dropped by beaten or fleeing armies; the victors recover it.
var loot_pool: Dictionary = {}


static func create(p_id: int, a: Army, pa: Vector3, a_town: Town, b: Army, pb: Vector3, b_town: Town, seed_value: int) -> Engagement:
	var e := Engagement.new()
	e.id = p_id
	e.center = Vector3((pa.x + pb.x) * 0.5, 0.0, (pa.z + pb.z) * 0.5)
	var d := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z)
	if d.length() < 0.01:
		d = Vector3(0, 0, 1)
	e.fwd = d.normalized()
	e.right = Vector3(e.fwd.z, 0.0, -e.fwd.x)
	e.sim = BattleSim.new(BattleSim.Context.ROAD, 0, seed_value)
	e.deploy_left = float(Defs.mil("deploy_time"))
	e.add_army(a, BattleSim.ATTACKER, pa, a_town)
	e.add_army(b, BattleSim.DEFENDER, pb, b_town)
	return e


func to_local(p: Vector3) -> Vector2:
	var d: Vector3 = p - center
	return Vector2(d.dot(right), d.dot(fwd))


func to_world(l: Vector2) -> Vector3:
	return center + right * l.x + fwd * l.y


func has_army(a: Army) -> bool:
	return sides[0].has(a) or sides[1].has(a)


func side_of(a: Army) -> int:
	if sides[0].has(a):
		return 0
	if sides[1].has(a):
		return 1
	return -1


## Every army still fighting (not left).
func active_armies() -> Array[Army]:
	var out: Array[Army] = []
	for side: Array in sides:
		for a: Army in side:
			if not left.has(a.id):
				out.append(a)
	return out


## Deploys `a` into a battle line where it stands: melee front, spears
## behind, ranged 8 m behind, siege at the back (docs 1.3).
func add_army(a: Army, side: int, at: Vector3, town: Town) -> void:
	sides[side].append(a)
	joined_units[a.id] = a.units.duplicate()
	var sign_y: float = -1.0 if side == BattleSim.ATTACKER else 1.0
	var l: Vector2 = to_local(at)
	var base: float = maxf(absf(l.y), 6.0)
	var cx: float = clampf(l.x, -20.0, 20.0)
	var total: int = Town.count_units(a.units)
	var per: int = maxi(1, ceili(float(total) / float(Defs.mil("max_soldiers_per_side"))))
	var ids: Array[String] = []
	for u: String in Defs.unit_order:
		if int(a.units.get(u, 0)) > 0:
			ids.append(u)
	ids.sort_custom(func(x: String, y: String) -> bool: return BattleSim.rank_of(x) < BattleSim.rank_of(y))
	var counts: Dictionary = {}
	var ranged_off: float = float(Defs.mil("ranged_line_offset"))
	var row_in_rank: Dictionary = {}
	for u: String in ids:
		var n: int = ceili(float(a.units[u]) / float(per))
		counts[u] = n
		var rk: int = BattleSim.rank_of(u)
		var rank_depth: float = [0.0, BattleSim.ROW_SPACING, ranged_off, ranged_off + 4.0][rk]
		for i: int in n:
			var slot: int = int(row_in_rank.get(rk, 0))
			row_in_rank[rk] = slot + 1
			var row: int = slot / BattleSim.ROW_WIDTH
			var col: int = slot % BattleSim.ROW_WIDTH
			var depth: float = base + rank_depth + float(row) * BattleSim.ROW_SPACING
			var pos := Vector2(cx + BattleSim._spread(col), sign_y * depth)
			var s: BattleSim.Soldier = sim.add_soldier(u, side, pos, town)
			s.army_id = a.id
	spawned[a.id] = counts


## Soldiers of army `a` (alive or not).
func soldiers_of(a: Army) -> Array[BattleSim.Soldier]:
	var out: Array[BattleSim.Soldier] = []
	for s: BattleSim.Soldier in sim.soldiers:
		if s.army_id == a.id:
			out.append(s)
	return out


func alive_of(a: Army) -> int:
	var n: int = 0
	for s: BattleSim.Soldier in sim.soldiers:
		if s.army_id == a.id and s.alive:
			n += 1
	return n


## Surviving units of `a` (alive or safely off the field), scaled back from
## soldiers to the real unit counts.
func survivors(a: Army) -> Dictionary:
	var standing: Dictionary = {}
	for s: BattleSim.Soldier in sim.soldiers:
		if s.army_id == a.id and (s.alive or s.left_field):
			standing[s.unit] = int(standing.get(s.unit, 0)) + 1
	var brought: Dictionary = joined_units.get(a.id, {})
	var made: Dictionary = spawned.get(a.id, {})
	var out: Dictionary = {}
	for u: String in brought:
		var sp: int = int(made.get(u, 0))
		if sp <= 0:
			continue
		var k: int = int(standing.get(u, 0))
		var n: int = clampi(roundi(float(k) * float(brought[u]) / float(sp)), 0, int(brought[u]))
		if k > 0:
			n = maxi(n, 1)
		if n > 0:
			out[u] = n
	return out


## Units lost by `a` so far.
func losses(a: Army) -> Dictionary:
	var out: Dictionary = {}
	var surv: Dictionary = survivors(a)
	var brought: Dictionary = joined_units.get(a.id, {})
	for u: String in brought:
		var l: int = int(brought[u]) - int(surv.get(u, 0))
		if l > 0:
			out[u] = l
	return out


## Strength 0..1 of `a` against its size at its largest (morale check).
func strength_of(a: Army) -> float:
	var alive: Dictionary = {}
	for s: BattleSim.Soldier in sim.soldiers:
		if s.army_id == a.id and s.alive:
			alive[s.unit] = int(alive.get(s.unit, 0)) + 1
	var brought: Dictionary = joined_units.get(a.id, {})
	var made: Dictionary = spawned.get(a.id, {})
	var n: float = 0.0
	for u: String in alive:
		n += float(alive[u]) * float(brought.get(u, 0)) / maxf(float(made.get(u, 1)), 1.0)
	return clampf(n / maxf(float(maxi(a.peak_size, Town.count_units(brought))), 1.0), 0.0, 1.0)


## Morale break: the army's soldiers turn and run (+20% speed) and stay
## hittable for the free-hit window before they leave the field.
func start_retreat(a: Army) -> void:
	var side: int = side_of(a)
	if side < 0 or retreating.has(a.id):
		return
	var dir := Vector2(0, -1.0 if side == BattleSim.ATTACKER else 1.0)
	for s: BattleSim.Soldier in soldiers_of(a):
		if s.alive and not s.retreating:
			s.retreating = true
			s.retreat_dir = dir
			s.speed *= float(Defs.mil("retreat_speed_mult"))
			s.retreat_wait = float(Defs.mil("retreat_turn_time"))
			s.target = null
	# The enemy sees the line break and goes for the fleeing men.
	for s: BattleSim.Soldier in sim.soldiers:
		if s.alive and s.team != side:
			s.retarget_in = 0.0
	retreating[a.id] = float(Defs.mil("retreat_free_hit_time"))


## Takes the fleeing army's soldiers off the field (end of the free hits).
func withdraw(a: Army) -> void:
	for s: BattleSim.Soldier in soldiers_of(a):
		sim.withdraw(s)
	retreating.erase(a.id)
	sim.check_end()


func deploying() -> bool:
	return deploy_left > 0.0


## Advances the fight by dt seconds of game time.
func step(dt: float) -> void:
	age += dt
	if deploy_left > 0.0:
		var use: float = minf(dt, deploy_left)
		deploy_left -= use
		dt -= use
		if dt <= 0.0:
			return
	sim.advance(dt)
	for aid: int in retreating.keys():
		retreating[aid] = float(retreating[aid]) - dt


## Living soldiers' hp on `side` (tug-of-war bar).
func power(side: int) -> float:
	var hp: float = 0.0
	for s: BattleSim.Soldier in sim.soldiers:
		if s.team == side and s.alive and not s.retreating:
			hp += s.hp
	return hp


## Share of the total power held by side 0 (0..1).
func balance() -> float:
	var a: float = power(0)
	var b: float = power(1)
	return 0.5 if a + b <= 0.0 else a / (a + b)


func winner_side() -> int:
	return sim.winner if sim.finished else -1

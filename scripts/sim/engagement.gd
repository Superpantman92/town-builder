class_name Engagement
extends RefCounted
## A real-time battle on the world map (docs/REDESIGN_ARMIES_UI.md 1.3-1.6).
## Wraps a BattleSim in a local frame: side 0 stands at -y, side 1 at +y, and
## `fwd` points from side 0 to side 1 on the ground. Any number of armies can
## join either side while it runs. Pure logic: `Game` owns the list, steps it
## over game time, and applies the results to the armies.
##
## A SIEGE (`create_siege`) is the wall / garrison assault at a town or fort:
## the local origin is the middle of the gate, the sim's wall line (y = 0)
## lies on the gate segment of the real wall, the archer slots bend round the
## corners onto the wall top, the garrison fights as GARRISON_KEY soldiers,
## and the capture ring sits on the Town Hall.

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
## Wall / garrison assault at `site_id` (docs 1.6).
var siege: bool = false
## Centre of the besieged site on the map.
var site_center: Vector3 = Vector3.ZERO
## Height of the wall top the archer slots stand on.
var wall_height: float = 0.0
## Garrison units that joined the defence (not an army).
const GARRISON_KEY := -2
## Seconds since the gate / wall broke (dust VFX), -1 while it holds.
var breach_age: float = -1.0

## Combat v2 (issue #153): structured hit / casualty feed for callouts, VFX
## and logs. Army ids are Army.id or GARRISON_KEY; world_pos is on the ground.
signal combat_hit(engagement_id: int, attacker_army: int, defender_army: int, unit_type: String, damage: float, was_counter: bool, tag: String, world_pos: Vector3)
signal combat_casualty(engagement_id: int, killer_army: int, victim_army: int, killer_unit: String, victim_unit: String, world_pos: Vector3)
## Combat v3 (issue #161): a unit group routed / a commander fell.
signal combat_rout(engagement_id: int, army_id: int, unit_type: String, world_pos: Vector3)
signal commander_down(engagement_id: int, army_id: int, killed: bool, world_pos: Vector3)

## Combat v3: terrain of the field (Terrain type id).
var terrain: String = "open"
## army id -> commander summary at the moment it joined ({} without one):
## {"name", "level", "traits"} (reports).
var commanders_in: Dictionary = {}
## army id -> veterancy points it brought in (reports).
var veterancy_in: Dictionary = {}
## Lines about commanders after the fight ("Sir Aldric fell at Greywatch").
var commander_notes: Array[String] = []
## army id -> "killed" / "wounded" for commanders hurt in this fight.
var commander_fate: Dictionary = {}


func _wire_sim() -> void:
	sim.hit_landed.connect(_on_sim_hit)
	sim.soldier_fell.connect(_on_sim_fell)
	sim.group_routed.connect(_on_sim_rout)
	sim.commander_fell.connect(_on_sim_commander)
	sim.morale_on = Commander.morale_enabled()


## Issue #170: a loaded engagement re-wires its restored BattleSim.
func _after_load() -> void:
	_wire_sim()


func _on_sim_rout(_team: int, army_id: int, unit_type: String, pos: Vector2) -> void:
	combat_rout.emit(id, army_id, unit_type, to_world(pos))


func _on_sim_commander(_team: int, army_id: int, killed: bool, pos: Vector2) -> void:
	commander_down.emit(id, army_id, killed, to_world(pos))


## Sets the field's terrain (road battles; sieges fight at the wall).
func set_terrain(type_id: String) -> void:
	terrain = type_id if Terrain.valid(type_id) else Terrain.OPEN
	sim.set_terrain(terrain)


func _on_sim_hit(att: int, vic: int, unit_type: String, _victim_unit: String, damage: float, was_counter: bool, tag: String, pos: Vector2) -> void:
	combat_hit.emit(id, att, vic, unit_type, damage, was_counter, tag, to_world(pos))


func _on_sim_fell(killer: int, victim: int, killer_unit: String, victim_unit: String, pos: Vector2) -> void:
	combat_casualty.emit(id, killer, victim, killer_unit, victim_unit, to_world(pos))


## Gate frame of a site on the map (gate faces the map centre, as drawn by
## MapBuilder): {"gate", "inward", "radius", "half_side", "turn"}.
static func site_frame(site_pos: Vector3, is_fort: bool) -> Dictionary:
	var out := Vector3(-site_pos.x, 0.0, -site_pos.z)
	out = out.normalized() if out.length() > 0.1 else Vector3(0, 0, 1)
	var r: float = float(Defs.mil("fort_wall_radius" if is_fort else "town_wall_radius"))
	var turn: float = PI * 0.5 if is_fort else PI * 0.25
	var half: float = r if is_fort else r * tan(PI / 8.0)
	return {"gate": Vector3(site_pos.x, 0.0, site_pos.z) + out * r, "inward": -out, "radius": r,
		"half_side": half, "turn": turn}


## Wall / garrison assault: attacker `a` outside the gate of `site` (at
## `site_pos`), the garrison `garrison` on the walls and behind the gate.
static func create_siege(p_id: int, site: Town, site_pos: Vector3, a: Army, a_town: Town, garrison: Dictionary, seed_value: int) -> Engagement:
	var e := Engagement.new()
	e.id = p_id
	e.siege = true
	e.site_id = site.id
	e.site_center = Vector3(site_pos.x, 0.0, site_pos.z)
	var f: Dictionary = site_frame(site_pos, site.is_fort)
	e.center = f["gate"]
	e.fwd = f["inward"]
	e.right = Vector3(e.fwd.z, 0.0, -e.fwd.x)
	var ctx: BattleSim.Context = BattleSim.context_for(a.mode, site, true)
	e.sim = BattleSim.new(ctx, site.level("wall"), seed_value)
	e._wire_sim()
	e.sim.wall_half_side = float(f["half_side"])
	e.sim.wall_turn = float(f["turn"])
	e.wall_height = (3.2 if site.is_fort else 2.4 + 0.5 * site.level("wall")) if site.level("wall") > 0 else 1.8
	if a.mode == Army.Mode.CAPTURE and ctx != BattleSim.Context.RAID:
		# Town Hall stands 1.5 m behind the town centre (TownVisual); forts: the keep.
		var hall: Vector3 = e.site_center + e.fwd * (0.0 if site.is_fort else 1.5)
		e.sim.enable_capture(e.to_local(hall))
	e.deploy_left = float(Defs.mil("deploy_time"))
	var at: Vector3 = e.center - e.fwd * float(Defs.mil("siege_deploy_distance"))
	e.add_army(a, BattleSim.ATTACKER, at, a_town)
	e.add_garrison(garrison, site)
	return e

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
	e._wire_sim()
	e.deploy_left = float(Defs.mil("deploy_time"))
	e.add_army(a, BattleSim.ATTACKER, pa, a_town)
	e.add_army(b, BattleSim.DEFENDER, pb, b_town)
	return e


func to_local(p: Vector3) -> Vector2:
	var d: Vector3 = p - center
	return Vector2(d.dot(right), d.dot(fwd))


func to_world(l: Vector2) -> Vector3:
	return center + right * l.x + fwd * l.y


## The garrison defends: ranged on the wall top, melee inside the gate.
func add_garrison(p_units: Dictionary, town: Town) -> void:
	_add_units(GARRISON_KEY, p_units, BattleSim.DEFENDER, Vector3.ZERO, town)


## World position of a soldier: wall-top archers stand on the wall.
func soldier_world(s: BattleSim.Soldier) -> Vector3:
	var p: Vector3 = to_world(s.pos)
	if s.on_wall:
		p.y = wall_height
	return p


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
	_add_units(a.id, a.units, side, at, town)
	var cmd: Dictionary = {}
	if a.commander != null and a.commander.is_ready():
		cmd = a.commander.battle_mods()
		commanders_in[a.id] = {"name": a.commander.hero_name(), "level": a.commander.level, "traits": a.commander.traits.duplicate(), "id": a.commander.id}
	veterancy_in[a.id] = a.veterancy
	sim.apply_army_mods(side, a.id, cmd, Commander.vet_bonus(a.veterancy))
	if a.fight_to_last:
		sim.no_rout[a.id] = true
	apply_stance(a)


## Re-applies `a`'s stance to its soldiers (a stance change mid-battle).
func apply_stance(a: Army) -> void:
	for s: BattleSim.Soldier in sim.soldiers:
		if s.army_id == a.id and s.alive:
			sim.set_stance(s, a.stance)


## Stance of an army id in this fight (garrisons fight Balanced).
func stance_of(key: int) -> String:
	for side: Array in sides:
		for a: Army in side:
			if a.id == key:
				return a.stance
	return Combat.BALANCED


func _add_units(key: int, p_units: Dictionary, side: int, at: Vector3, town: Town) -> void:
	joined_units[key] = p_units.duplicate()
	if siege and side == BattleSim.DEFENDER:
		# Defenders man the walls: archer slots first, melee behind the gate.
		var per_d: int = maxi(1, ceili(float(Town.count_units(p_units)) / float(Defs.mil("max_soldiers_per_side"))))
		var made: Dictionary = {}
		var order: Array[String] = []
		for u: String in Defs.unit_order:
			if int(p_units.get(u, 0)) > 0:
				order.append(u)
		order.sort_custom(func(x: String, y: String) -> bool: return BattleSim.rank_of(x) < BattleSim.rank_of(y))
		for u: String in order:
			var n: int = ceili(float(p_units[u]) / float(per_d))
			made[u] = n
			for i: int in n:
				var d: BattleSim.Soldier = sim.place_defender(u, town, key)
				d.unit_value = float(p_units[u]) / float(maxi(n, 1))
		spawned[key] = made
		return
	var a_units: Dictionary = p_units
	var sign_y: float = -1.0 if side == BattleSim.ATTACKER else 1.0
	var l: Vector2 = to_local(at)
	var base: float = maxf(absf(l.y), 6.0)
	var cx: float = clampf(l.x, -20.0, 20.0)
	var total: int = Town.count_units(a_units)
	var per: int = maxi(1, ceili(float(total) / float(Defs.mil("max_soldiers_per_side"))))
	var ids: Array[String] = []
	for u: String in Defs.unit_order:
		if int(a_units.get(u, 0)) > 0:
			ids.append(u)
	ids.sort_custom(func(x: String, y: String) -> bool: return BattleSim.rank_of(x) < BattleSim.rank_of(y))
	var counts: Dictionary = {}
	var ranged_off: float = float(Defs.mil("ranged_line_offset"))
	var row_in_rank: Dictionary = {}
	for u: String in ids:
		var n: int = ceili(float(a_units[u]) / float(per))
		counts[u] = n
		var per_soldier: float = float(a_units[u]) / float(maxi(n, 1))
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
			s.army_id = key
			s.unit_value = per_soldier
	spawned[key] = counts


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
	return survivors_of(a.id)


## Survivors of an army id or GARRISON_KEY.
func survivors_of(key: int) -> Dictionary:
	var standing: Dictionary = {}
	for s: BattleSim.Soldier in sim.soldiers:
		if s.army_id == key and (s.alive or s.left_field):
			standing[s.unit] = int(standing.get(s.unit, 0)) + 1
	var brought: Dictionary = joined_units.get(key, {})
	var made: Dictionary = spawned.get(key, {})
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
	return losses_of(a.id)


func losses_of(key: int) -> Dictionary:
	var out: Dictionary = {}
	var surv: Dictionary = survivors_of(key)
	var brought: Dictionary = joined_units.get(key, {})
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
	if sim.impacts.size() > 96:
		# View hooks the EngagementLayer clears each frame; cap them headless.
		sim.impacts = sim.impacts.slice(sim.impacts.size() - 48)
	if breach_age >= 0.0:
		breach_age += dt
	elif siege and sim.has_wall() and sim.gate_open():
		breach_age = 0.0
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


## Far (off-screen) fights run on the 5 Hz tick with no projectile visuals.
func set_far(on: bool) -> void:
	if sim.far != on:
		sim.set_far(on)


func winner_side() -> int:
	return sim.winner if sim.finished else -1


## Combat v3: strength at which army `a` breaks: the base morale share, its
## stance, its commander's Iron Will (while the commander stands) and the rout shock.
func retreat_threshold(a: Army, base: float) -> float:
	var side: int = side_of(a)
	var t: float = base + Combat.stance_value(a.stance, "morale_delta", 0.0)
	var k: String = BattleSim.army_key(side, a.id)
	if commanders_in.has(a.id) and not sim.commander_fates.has(k) and a.commander != null:
		t += a.commander.effect("morale_threshold", 0.0)
	t += sim.shock_of(side, a.id) * Commander.morale("army_shock_share", 0.5)
	return t

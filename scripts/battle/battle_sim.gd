class_name BattleSim
extends RefCounted
## TABS-style battle simulation (GDD section 4). Pure logic on a 2D plane
## (x = across, y = depth in metres; attackers start at negative y and face
## +y). Deterministic for a seed: the off-screen resolver runs it to the end
## instantly and the battle scene plays the very same sim in real time.
##
## Town contexts put a wall along y = 0 with a gate at x = 0. Defenders are
## at y > 0, ranged defenders stand on the wall.

enum Context { ROAD, TOWN_HOLD, RAID, FORT }

const CONTEXT_NAMES: Array[String] = ["Road", "Town", "Raid", "Fort"]
const ATTACKER := 0
const DEFENDER := 1
const RADIUS := 0.4
const ROW_SPACING := 1.6
const COL_SPACING := 1.4
const ROW_WIDTH := 16
const FIELD_HALF := 70.0
const WALL_Y := 0.6
## Blocked depth band of the wall for walkers (outside edge, inside edge).
const WALL_OUT := -0.9
const WALL_IN := 0.3
const KILL_LOG_MAX := 200


class Soldier:
	extends RefCounted
	var id: int = 0
	var team: int = 0
	var unit: String = ""
	var pos: Vector2 = Vector2.ZERO
	var facing: Vector2 = Vector2.UP
	var hp: float = 1.0
	var max_hp: float = 1.0
	var armour: float = 0.0
	var dmin: float = 1.0
	var dmax: float = 1.0
	var reach: float = 1.2
	var accuracy: float = 1.0
	var interval: float = 1.0
	var speed: float = 5.0
	var cooldown: float = 0.0
	var target: Soldier = null
	## Attacking the gate instead of a soldier.
	var target_gate: bool = false
	var retarget_in: float = 0.0
	var alive: bool = true
	var on_wall: bool = false
	var ranged: bool = false
	var siege: bool = false
	var structures_only: bool = false
	var spear: bool = false
	var vs_siege_mult: float = 1.0
	var armour_pierce: float = 0.0
	var splash: float = 0.0
	var structure_damage: float = 0.0
	var projectile: String = ""
	var in_contact: bool = false
	var moving: bool = false
	## Seconds since the last attack / hit taken / death (for the view).
	var since_attack: float = 99.0
	var since_hit: float = 99.0
	var since_death: float = 0.0
	## Map combat (Engagement): army the soldier belongs to, -1 otherwise.
	var army_id: int = -1
	## Running away (morale retreat): no attacks, enemies get free hits.
	var retreating: bool = false
	var retreat_dir: Vector2 = Vector2.DOWN
	## Seconds spent turning before running (no attacks: free hits).
	var retreat_wait: float = 0.0
	## Left the battle alive (retreated off the field).
	var left_field: bool = false


class Projectile:
	extends RefCounted
	var kind: String = "arrow"
	var team: int = 0
	var shooter_unit: String = ""
	var from: Vector2 = Vector2.ZERO
	var to: Vector2 = Vector2.ZERO
	var target: Soldier = null
	var target_gate: bool = false
	var hit: bool = false
	var t: float = 0.0
	var duration: float = 1.0
	var dmin: float = 1.0
	var dmax: float = 1.0
	var armour_pierce: float = 0.0
	var splash: float = 0.0
	var structure_damage: float = 0.0
	var from_wall: bool = false

	func progress() -> float:
		return clampf(t / duration, 0.0, 1.0)


var context: Context = Context.ROAD
var wall_level: int = 0
var wall_hp: float = 0.0
var wall_max_hp: float = 0.0
var gate_hp: float = 0.0
var gate_max_hp: float = 0.0
var soldiers: Array[Soldier] = []
var projectiles: Array[Projectile] = []
## View hooks, cleared by the consumer: {"pos": Vector2, "kind": String}.
var impacts: Array[Dictionary] = []
var kills: Array[Dictionary] = []
var time: float = 0.0
var finished: bool = false
var winner: int = -1
var note: String = ""
var rng := RandomNumberGenerator.new()
var attacker_units: Dictionary = {}
var defender_units: Dictionary = {}
var wall_damage: float = 0.0
var gate_damage: float = 0.0
var friendly_hits: int = 0
var tick: float = 0.1
var time_limit: float = 180.0
var plunder_time: float = 30.0
var gate_half: float = 2.5
## Soldiers per team, alive counts per team.
var _team: Array[Array] = [[], []]
var _alive: Array[int] = [0, 0]
var _walled: bool = false
var _accum: float = 0.0
var _next_id: int = 1
## Unit id -> soldiers spawned / units each soldier stands for, per team.
var _spawned: Array[Dictionary] = [{}, {}]


func _init(p_context: Context = Context.ROAD, p_wall_level: int = 0, seed_value: int = 1) -> void:
	rng.seed = seed_value
	wall_level = p_wall_level if p_context != Context.ROAD else 0
	context = p_context
	tick = float(Defs.mil("battle_tick"))
	time_limit = float(Defs.mil("battle_time_limit"))
	plunder_time = float(Defs.mil("raid_plunder_time"))
	gate_half = float(Defs.mil("gate_half_width"))
	_walled = has_wall()
	if has_wall():
		var hps: Array = Defs.building("wall")["effects"]["hp"]
		wall_max_hp = float(hps[clampi(wall_level, 0, hps.size() - 1)])
		wall_hp = wall_max_hp
		gate_max_hp = wall_max_hp * float(Defs.mil("gate_hp_share"))
		gate_hp = gate_max_hp


## Context for a battle at a site; a town without a wall is fought in the open.
static func context_for(mode: int, site: Town, hold_at_town: bool = true) -> Context:
	if site == null or not hold_at_town or site.level("wall") <= 0:
		return Context.ROAD
	if mode == Army.Mode.RAID:
		return Context.RAID
	return Context.FORT if site.is_fort else Context.TOWN_HOLD


## Builds a sim with both armies deployed in formation.
static func create(attackers: Dictionary, attacker_town: Town, defenders: Dictionary, defender_town: Town, p_context: Context, seed_value: int, gap: float = 30.0) -> BattleSim:
	var wall: int = defender_town.level("wall") if defender_town != null else 0
	var sim := BattleSim.new(p_context, wall, seed_value)
	sim.deploy(attackers, attacker_town, ATTACKER, gap)
	sim.deploy(defenders, defender_town, DEFENDER, gap)
	return sim


func has_wall() -> bool:
	return context != Context.ROAD and wall_level > 0


func gate_open() -> bool:
	return not _walled or gate_hp <= 0.0 or wall_hp <= 0.0


# --- Deployment -----------------------------------------------------------

## Formation rank: melee front, spears second, ranged behind, siege at the back.
static func rank_of(unit_id: String) -> int:
	var u: Dictionary = Defs.unit(unit_id)
	var flags: Dictionary = u.get("flags", {})
	if String(u.get("class", "")) == "siege":
		return 3
	if String(u.get("class", "")) == "ranged":
		return 2
	return 1 if flags.has("vs_siege_mult") else 0


func deploy(p_units: Dictionary, town: Town, team: int, gap: float = 30.0) -> void:
	var store: Dictionary = attacker_units if team == ATTACKER else defender_units
	var total: int = 0
	for u: String in p_units:
		total += maxi(int(p_units[u]), 0)
		store[u] = int(store.get(u, 0)) + maxi(int(p_units[u]), 0)
	var cap: int = int(Defs.mil("max_soldiers_per_side"))
	var per: int = maxi(1, ceili(float(total) / float(cap)))
	var ids: Array[String] = []
	for u: String in Defs.unit_order:
		if int(p_units.get(u, 0)) > 0:
			ids.append(u)
	ids.sort_custom(func(a: String, b: String) -> bool: return rank_of(a) < rank_of(b))
	var walled: bool = team == DEFENDER and has_wall()
	var wall_slots: int = int(float(Defs.mil("wall_width")) / COL_SPACING) if walled else 0
	var row: int = 0
	var col: int = 0
	var last_rank: int = -1
	var on_wall_count: int = 0
	for u: String in ids:
		var n: int = ceili(float(p_units[u]) / float(per))
		_spawned[team][u] = n
		var rk: int = rank_of(u)
		if rk != last_rank and col > 0:
			row += 1
			col = 0
		last_rank = rk
		for i: int in n:
			var s: Soldier = add_soldier(u, team, Vector2.ZERO, town)
			if walled and s.ranged and wall_slots > 0:
				s.on_wall = true
				s.pos = Vector2(_spread(on_wall_count), WALL_Y)
				on_wall_count += 1
				wall_slots -= 1
				_apply_wall_bonus(s)
				continue
			var depth: float = gap * 0.5 + row * ROW_SPACING
			if walled:
				depth = 5.0 + row * ROW_SPACING
			elif team == ATTACKER and has_wall():
				depth = (12.0 if context == Context.RAID else gap * 0.5) + row * ROW_SPACING
			var x: float = _spread(col) + rng.randf_range(-0.2, 0.2)
			s.pos = Vector2(x, -depth if team == ATTACKER else depth)
			col += 1
			if col >= ROW_WIDTH:
				col = 0
				row += 1


## Column i -> x: 0, +1, -1, +2, -2 ... spacings centred on x = 0.
static func _spread(i: int) -> float:
	var k: int = (i + 1) / 2
	return float(k if i % 2 == 1 else -k) * COL_SPACING


func add_soldier(unit_id: String, team: int, pos: Vector2, town: Town = null, on_wall: bool = false) -> Soldier:
	var st: Dictionary = Military.combatant_stats(unit_id, town)
	var flags: Dictionary = st["flags"]
	var s := Soldier.new()
	s.id = _next_id
	_next_id += 1
	s.team = team
	s.unit = unit_id
	s.pos = pos
	s.facing = Vector2.UP if team == ATTACKER else Vector2.DOWN
	s.hp = float(st["hp"])
	s.max_hp = s.hp
	s.armour = float(st["armour"])
	s.dmin = float(st["damage_min"])
	s.dmax = float(st["damage_max"])
	s.reach = float(st["range"])
	s.accuracy = float(st["accuracy"])
	s.interval = float(st["attack_interval"])
	s.speed = float(st["speed"])
	s.siege = String(st["class"]) == "siege"
	s.ranged = not bool(flags.get("melee", false))
	s.structures_only = bool(flags.get("structures_only", false))
	s.spear = flags.has("vs_siege_mult")
	s.vs_siege_mult = float(flags.get("vs_siege_mult", 1.0))
	s.armour_pierce = float(flags.get("armour_pierce", 0.0))
	s.splash = float(flags.get("splash_radius", 0.0))
	s.structure_damage = float(flags.get("structure_damage", 0.0))
	if s.ranged:
		s.projectile = "stone" if s.siege else ("bolt" if s.interval >= 2.5 else "arrow")
	# Spears are braced; everyone else needs a moment before the first blow.
	s.cooldown = 0.0 if s.spear else rng.randf_range(0.1, 0.4) * s.interval
	s.retarget_in = rng.randf_range(0.0, 0.5)
	if on_wall:
		s.on_wall = true
		_apply_wall_bonus(s)
	soldiers.append(s)
	_team[team].append(s)
	_alive[team] += 1
	return s


func _apply_wall_bonus(s: Soldier) -> void:
	var b: float = float(Defs.building("wall")["effects"]["defender_bonus_per_level"]) * wall_level
	s.reach *= 1.0 + float(Defs.mil("wall_range_bonus"))
	s.armour *= 1.0 + b
	s.accuracy = minf(s.accuracy * (1.0 + b), float(Defs.mil("wall_accuracy_cap")))


# --- Rules ----------------------------------------------------------------

## Uniform roll in [dmin, dmax] x mult minus armour (pierce ignores a share), min 1.
static func damage_roll(r: RandomNumberGenerator, dmin: float, dmax: float, armour: float, pierce: float = 0.0, mult: float = 1.0) -> float:
	var roll: float = r.randf_range(dmin, dmax) * mult
	return maxf(roll - armour * (1.0 - pierce), 1.0)


func alive_count(team: int) -> int:
	return _alive[team]


## Remaining hp share of a team (for the HUD bar).
func health_share(team: int) -> float:
	var hp: float = 0.0
	var mx: float = 0.0
	for s: Soldier in soldiers:
		if s.team == team:
			mx += s.max_hp
			if s.alive:
				hp += s.hp
	return hp / mx if mx > 0.0 else 0.0


func _can_breach(s: Soldier) -> bool:
	if s.structures_only:
		return true
	if wall_level >= int(Defs.unit("catapult")["flags"].get("cannot_breach_wall_level", 3)):
		return false
	return s.siege or not s.ranged


func _any_breacher() -> bool:
	for s: Soldier in soldiers:
		if s.alive and s.team == ATTACKER and _can_breach(s):
			return true
	return false


func _inside(p: Vector2) -> bool:
	return p.y >= -0.3


## Whether `s` may pick enemy `e` as a target right now.
func _valid_target(s: Soldier, e: Soldier) -> bool:
	if not e.alive or e.team == s.team or s.structures_only:
		return false
	if not _walled:
		return true
	if context == Context.RAID:
		# Raiders plunder outside; holding defenders never sally.
		if s.team == DEFENDER:
			return s.ranged and s.on_wall
		return s.ranged and e.on_wall
	if gate_open():
		return true
	if s.team == ATTACKER:
		return s.ranged and (e.on_wall or not _inside(e.pos))
	return s.ranged


func _retarget(s: Soldier) -> void:
	s.target = null
	s.target_gate = false
	var best: float = INF
	var fast: bool = not _walled and not s.structures_only
	for e: Soldier in _team[1 - s.team]:
		if fast:
			if not e.alive:
				continue
		elif not _valid_target(s, e):
			continue
		var d: float = s.pos.distance_squared_to(e.pos)
		if d < best:
			best = d
			s.target = e
	if s.team == ATTACKER and has_wall() and not gate_open() and context != Context.RAID:
		if s.structures_only or (_can_breach(s) and (s.target == null or not s.ranged or s.siege)):
			s.target = null
			s.target_gate = true


func _gate_point(s: Soldier) -> Vector2:
	var h: float = gate_half - 0.5
	return Vector2(clampf(s.pos.x, -h, h), WALL_OUT - RADIUS)


# --- Stepping -------------------------------------------------------------

## Plays `real_dt` seconds in fixed ticks (battle scene).
func advance(real_dt: float) -> void:
	_accum += real_dt
	while _accum >= tick and not finished:
		_accum -= tick
		step()


## Calls to run_to_end since start-up. Tests use it to prove road and
## outskirts fights are stepped live, never resolved instantly.
static var run_to_end_calls: int = 0


## Runs to the end (Skip, off-screen battles).
func run_to_end() -> BattleResult:
	run_to_end_calls += 1
	while not finished:
		step()
	return result()


func step() -> void:
	if finished:
		return
	var dt: float = tick
	time += dt
	for s: Soldier in soldiers:
		if not s.alive:
			s.since_death += dt
			continue
		s.since_attack += dt
		s.since_hit += dt
		s.cooldown = maxf(s.cooldown - dt, 0.0)
		s.retarget_in -= dt
		if s.retarget_in <= 0.0 or (s.target != null and not s.target.alive) or (s.target_gate and gate_open()):
			_retarget(s)
			s.retarget_in = 0.5
		_act(s, dt)
	_separate()
	advance_projectiles(dt)
	_check_end()


func _act(s: Soldier, dt: float) -> void:
	s.moving = false
	if s.retreating:
		if s.retreat_wait > 0.0:
			s.retreat_wait -= dt
			return
		s.moving = true
		s.facing = s.retreat_dir
		s.pos = _clamp_wall(s.pos, s.pos + s.retreat_dir * s.speed * dt)
		return
	if s.target_gate:
		var gp: Vector2 = _gate_point(s)
		if s.pos.distance_to(gp) <= s.reach + RADIUS + 0.3 or (s.ranged and s.pos.distance_to(Vector2(gp.x, 0.0)) <= s.reach):
			_face(s, Vector2(gp.x, 0.0))
			if s.cooldown <= 0.0:
				_attack_gate(s)
		else:
			_move_toward(s, gp, dt)
		return
	if s.target == null:
		if context == Context.RAID and s.team == ATTACKER and not s.ranged:
			# Plundering: drift about the fields.
			if rng.randf() < 0.02:
				_move_toward(s, s.pos + Vector2(rng.randf_range(-3, 3), rng.randf_range(-2, 1)), dt)
		elif s.team == ATTACKER and has_wall() and not s.ranged and not gate_open():
			# Can't breach: wait off to the side of the gate, under the arrows.
			var side: float = 1.0 if s.pos.x >= 0.0 else -1.0
			_move_toward(s, Vector2(side * maxf(absf(s.pos.x), gate_half + 3.0), WALL_OUT - 3.0), dt)
		return
	var e: Soldier = s.target
	var dist: float = s.pos.distance_to(e.pos)
	var reach: float = s.reach + (0.0 if s.ranged else RADIUS * 2.0)
	if dist <= reach:
		_face(s, e.pos)
		if not s.ranged and not s.in_contact:
			s.in_contact = true
			if not s.spear and e.spear:
				s.cooldown = maxf(s.cooldown, 0.3 * s.interval)
		if s.cooldown <= 0.0:
			if s.ranged:
				launch(s, e)
			else:
				strike(s, e)
	else:
		s.in_contact = false
		if not s.on_wall:
			_move_toward(s, e.pos, dt)


func _face(s: Soldier, p: Vector2) -> void:
	var d: Vector2 = p - s.pos
	if d.length_squared() > 0.0001:
		s.facing = d.normalized()


func _move_toward(s: Soldier, dest: Vector2, dt: float) -> void:
	if s.on_wall:
		return
	var goal: Vector2 = dest
	if _walled and _inside(s.pos) != _inside(dest):
		var h: float = gate_half - 0.6
		if gate_open() and absf(s.pos.x) > h:
			goal = Vector2(clampf(s.pos.x, -h, h), 1.5 if _inside(s.pos) else -1.5)
	var d: Vector2 = goal - s.pos
	var step_len: float = minf(s.speed * dt, d.length())
	if step_len <= 0.001:
		return
	s.moving = true
	s.facing = d.normalized()
	s.pos = _clamp_wall(s.pos, s.pos + s.facing * step_len)


func _clamp_wall(old: Vector2, p: Vector2) -> Vector2:
	p.x = clampf(p.x, -FIELD_HALF, FIELD_HALF)
	p.y = clampf(p.y, -FIELD_HALF, FIELD_HALF)
	if not _walled:
		return p
	if gate_open() and absf(p.x) < gate_half - RADIUS:
		return p
	if _inside(old):
		p.y = maxf(p.y, WALL_IN)
	else:
		p.y = minf(p.y, WALL_OUT)
	return p


func _separate() -> void:
	var grid: Dictionary = {}
	for s: Soldier in soldiers:
		if s.alive:
			var c := Vector2i(floori(s.pos.x), floori(s.pos.y))
			if not grid.has(c):
				grid[c] = []
			(grid[c] as Array).append(s)
	var min_d: float = RADIUS * 2.0
	for s: Soldier in soldiers:
		if not s.alive or s.on_wall or s.structures_only:
			continue
		var c := Vector2i(floori(s.pos.x), floori(s.pos.y))
		var push := Vector2.ZERO
		for dx: int in range(-1, 2):
			for dy: int in range(-1, 2):
				var cell: Variant = grid.get(c + Vector2i(dx, dy))
				if cell == null:
					continue
				for o: Soldier in cell:
					if o == s:
						continue
					var d: Vector2 = s.pos - o.pos
					var l: float = d.length()
					if l < min_d:
						push += (d / l if l > 0.001 else Vector2(float(s.id % 3) - 1.0, 0.5)) * (min_d - l) * 0.5
		if push != Vector2.ZERO:
			s.pos = _clamp_wall(s.pos, s.pos + push.limit_length(0.3))


func strike(s: Soldier, e: Soldier) -> void:
	s.cooldown = s.interval
	s.since_attack = 0.0
	var mult: float = s.vs_siege_mult if e.siege else 1.0
	var dmg: float = damage_roll(rng, s.dmin, s.dmax, e.armour, s.armour_pierce, mult)
	_hurt(e, dmg, s.unit, s.team)
	# A little knockback.
	if e.alive and not e.on_wall and not e.siege:
		e.pos = _clamp_wall(e.pos, e.pos + s.facing * 0.25)


func _attack_gate(s: Soldier) -> void:
	s.cooldown = s.interval
	s.since_attack = 0.0
	if s.ranged:
		var p := Projectile.new()
		_fill_projectile(p, s, Vector2(_gate_point(s).x, 0.0))
		p.target_gate = true
		p.hit = rng.randf() < s.accuracy
		if not p.hit:
			p.to += _miss_offset()
		projectiles.append(p)
		return
	var dmg: float = s.structure_damage
	if dmg <= 0.0:
		dmg = rng.randf_range(s.dmin, s.dmax) * float(Defs.mil("gate_hack_damage_mult"))
	_damage_gate(dmg, Vector2(_gate_point(s).x, 0.0))


func _damage_gate(dmg: float, at: Vector2) -> void:
	if gate_open():
		return
	if wall_level >= 3 and not _siege_engine_alive():
		# Only the Siege Engine breaches L3+; catapults just chip the stone.
		var chip: float = minf(dmg, gate_hp - 1.0)
		gate_hp -= maxf(chip, 0.0)
		gate_damage += maxf(chip, 0.0)
	else:
		var real: float = minf(dmg, gate_hp)
		gate_hp -= real
		gate_damage += real
	impacts.append({"pos": at, "kind": "wall_hit"})
	if gate_hp <= 0.0:
		impacts.append({"pos": at, "kind": "gate_broken"})
		for s: Soldier in soldiers:
			s.retarget_in = 0.0


func _damage_wall(dmg: float, at: Vector2) -> void:
	var real: float = minf(dmg, maxf(wall_hp - 1.0, 0.0))
	wall_hp -= real
	wall_damage += real
	impacts.append({"pos": at, "kind": "wall_hit"})


func _siege_engine_alive() -> bool:
	for s: Soldier in soldiers:
		if s.alive and s.team == ATTACKER and s.structures_only:
			return true
	return false


func _hurt(e: Soldier, dmg: float, by_unit: String, by_team: int) -> void:
	if not e.alive:
		return
	e.hp -= dmg
	e.since_hit = 0.0
	if by_team == e.team:
		friendly_hits += 1
	if e.hp <= 0.0:
		e.hp = 0.0
		e.alive = false
		e.since_death = 0.0
		_alive[e.team] -= 1
		if kills.size() < KILL_LOG_MAX:
			kills.append({"time": time, "killer": by_unit, "killer_team": by_team, "victim": e.unit, "victim_team": e.team, "friendly": by_team == e.team})


# --- Projectiles ----------------------------------------------------------

func _miss_offset() -> Vector2:
	var r: float = rng.randf_range(float(Defs.mil("miss_offset_min")), float(Defs.mil("miss_offset_max")))
	return Vector2.from_angle(rng.randf_range(0.0, TAU)) * r


func _fill_projectile(p: Projectile, s: Soldier, to: Vector2) -> void:
	p.kind = s.projectile if s.projectile != "" else "arrow"
	p.team = s.team
	p.shooter_unit = s.unit
	p.from = s.pos
	p.to = to
	p.dmin = s.dmin
	p.dmax = s.dmax
	p.armour_pierce = s.armour_pierce
	p.splash = s.splash
	p.structure_damage = s.structure_damage
	p.from_wall = s.on_wall
	var spd: float = float(Defs.mil("projectile_speed")[p.kind])
	p.duration = maxf(s.pos.distance_to(to) / spd, 0.2)


## Fires one projectile from `s` at `e`. Hit chance = accuracy; a miss lands
## 1-4 m off and may hit whoever stands there.
func launch(s: Soldier, e: Soldier) -> Projectile:
	s.cooldown = s.interval
	s.since_attack = 0.0
	var p := Projectile.new()
	_fill_projectile(p, s, e.pos)
	p.target = e
	p.hit = rng.randf() < s.accuracy
	if not p.hit:
		# Catapult stones stray less (phase 4 friendly-fire fix).
		p.to += _miss_offset() * (float(Defs.mil("splash_miss_scale")) if p.splash > 0.0 else 1.0)
	projectiles.append(p)
	return p


func advance_projectiles(dt: float) -> void:
	var landed: Array[Projectile] = []
	for p: Projectile in projectiles:
		p.t += dt
		if p.hit and p.target != null and p.target.alive:
			p.to = p.target.pos
		if p.t >= p.duration:
			landed.append(p)
	for p: Projectile in landed:
		projectiles.erase(p)
		_land(p)


func _land(p: Projectile) -> void:
	impacts.append({"pos": p.to, "kind": p.kind})
	if p.target_gate and p.hit:
		_damage_gate(p.structure_damage if p.structure_damage > 0.0 else p.dmax, p.to)
		if wall_level >= 3:
			_damage_wall(p.structure_damage * 0.5, p.to)
		return
	if p.splash > 0.0:
		for o: Soldier in soldiers:
			if o.alive and o.pos.distance_to(p.to) <= p.splash:
				# Crews aim away from their own men: friends in the splash are
				# only hit some of the time.
				if o.team == p.team and rng.randf() >= float(Defs.mil("splash_friendly_hit_chance")):
					continue
				_hit_by(p, o)
		return
	var victim: Soldier = null
	if p.hit and p.target != null and p.target.alive:
		victim = p.target
	else:
		var best: float = float(Defs.mil("stray_hit_radius"))
		for o: Soldier in soldiers:
			if not o.alive:
				continue
			var d: float = o.pos.distance_to(p.to)
			if d <= best:
				best = d
				victim = o
	if victim != null:
		_hit_by(p, victim)


func _hit_by(p: Projectile, o: Soldier) -> void:
	var mult: float = 1.0
	if o.on_wall:
		mult = float(Defs.mil("wall_ranged_damage_taken"))
	var dmg: float = maxf(damage_roll(rng, p.dmin, p.dmax, o.armour, p.armour_pierce) * mult, 1.0)
	_hurt(o, dmg, p.shooter_unit, p.team)


## Takes a living soldier off the field without killing it (retreat).
func withdraw(s: Soldier) -> void:
	if not s.alive:
		return
	s.alive = false
	s.left_field = true
	_alive[s.team] -= 1


## Re-checks the end condition now (after withdrawals).
func check_end() -> void:
	if not finished:
		_check_end()


# --- End and result -------------------------------------------------------

func _check_end() -> void:
	var att: int = alive_count(ATTACKER)
	var def: int = alive_count(DEFENDER)
	if att == 0:
		_finish(DEFENDER)
		return
	if context == Context.RAID and has_wall():
		if time >= plunder_time:
			_finish(ATTACKER)
		return
	if def == 0:
		if gate_open():
			_finish(ATTACKER)
		elif not _any_breacher():
			_finish(DEFENDER)
		elif time >= time_limit:
			_finish(DEFENDER)
		return
	if has_wall() and not gate_open() and not _any_breacher():
		var shooters: bool = false
		for s: Soldier in soldiers:
			if s.alive and s.team == DEFENDER and s.ranged:
				shooters = true
				break
		if not shooters:
			_finish(DEFENDER)
			return
	if time >= time_limit:
		_finish(DEFENDER)


func _finish(team: int) -> void:
	finished = true
	winner = team
	projectiles.clear()
	if team == DEFENDER and has_wall() and not gate_open() and context != Context.RAID \
			and wall_level >= 3 and int(attacker_units.get("siege_engine", 0)) <= 0:
		note = "Wall L%d needs a Siege Engine" % wall_level


## Survivors per unit type: alive soldiers scaled back to the real unit counts.
func survivors(team: int) -> Dictionary:
	var store: Dictionary = attacker_units if team == ATTACKER else defender_units
	var alive: Dictionary = {}
	for s: Soldier in soldiers:
		if s.alive and s.team == team:
			alive[s.unit] = int(alive.get(s.unit, 0)) + 1
	var out: Dictionary = {}
	for u: String in store:
		var spawned: int = int(_spawned[team].get(u, 0))
		if spawned <= 0:
			continue
		var n: int = clampi(roundi(float(alive.get(u, 0)) * float(store[u]) / float(spawned)), 0, int(store[u]))
		if alive.get(u, 0) > 0:
			n = maxi(n, 1)
		if n > 0:
			out[u] = n
	return out


func result() -> BattleResult:
	var r := BattleResult.new()
	r.attacker_won = winner == ATTACKER
	r.context = context
	r.duration = time
	r.note = note
	r.attacker_survivors = survivors(ATTACKER)
	r.defender_survivors = survivors(DEFENDER)
	for u: String in attacker_units:
		var lost: int = int(attacker_units[u]) - int(r.attacker_survivors.get(u, 0))
		if lost > 0:
			r.attacker_losses[u] = lost
	for u: String in defender_units:
		var lost: int = int(defender_units[u]) - int(r.defender_survivors.get(u, 0))
		if lost > 0:
			r.defender_losses[u] = lost
	r.wall_damage = wall_damage
	r.gate_damage = gate_damage
	r.gate_breached = has_wall() and gate_open()
	r.kills = kills.duplicate()
	r.attacker_power = health_share(ATTACKER)
	r.defender_power = health_share(DEFENDER)
	return r

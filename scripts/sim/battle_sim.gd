class_name BattleSim
extends RefCounted
## TABS-style battle simulation (GDD section 4). Pure logic on a 2D plane
## (x = across, y = depth in metres; attackers start at negative y and face
## +y). Deterministic for a seed. There is no instant resolver: every fight is
## an `Engagement` on the world map that calls `advance` with game time, near
## fights on the 10 Hz `battle_tick`, far / off-screen ones on the 5 Hz
## `far_tick` (same rules, no projectile visuals; docs 1.7).
##
## Town contexts put a wall along y = 0 with a gate at x = 0. Defenders are
## at y > 0: ranged defenders stand in the wall-top archer slots, melee form
## up `melee_gate_depth` m inside the gate (docs 1.6). With a capture ring
## (`enable_capture`) the attackers must hold the square for `capture_time`
## seconds after the breach; the timer pauses while a defender is in the ring.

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

## Combat v2 (issue #153): every landed blow, for callouts / VFX / reports.
## Army ids are -1 outside map combat (Engagement.GARRISON_KEY for a garrison).
## `tag` is "counter", "shield_wall", "volley", "resisted" or "".
signal hit_landed(attacker_army: int, victim_army: int, unit_type: String, victim_unit: String, damage: float, was_counter: bool, tag: String, pos: Vector2)
## A soldier died.
signal soldier_fell(killer_army: int, victim_army: int, killer_unit: String, victim_unit: String, pos: Vector2)
## Combat v3 (issue #161): a unit group (one unit type of one army) broke and runs.
signal group_routed(team: int, army: int, unit_type: String, pos: Vector2)
## Combat v3: the soldier carrying an army's commander fell (`killed` or wounded).
signal commander_fell(team: int, army: int, killed: bool, pos: Vector2)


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
	## Real units this soldier stands for when an army is scaled down to the
	## soldier cap (1.0 for a 1:1 deployment).
	var unit_value: float = 1.0
	## Running away (morale retreat): no attacks, enemies get free hits.
	var retreating: bool = false
	var retreat_dir: Vector2 = Vector2.DOWN
	## Seconds spent turning before running (no attacks: free hits).
	var retreat_wait: float = 0.0
	## Left the battle alive (retreated off the field).
	var left_field: bool = false
	## Combat v2: role (combat.json) and stance modifiers.
	var role: String = "infantry"
	var stance: String = "balanced"
	var base_speed: float = 5.0
	var dealt: float = 1.0
	var taken_melee: float = 1.0
	var taken_ranged: float = 1.0
	var ranged_interval: float = 1.0
	var pursue: bool = true
	var kite: bool = false
	## Seconds of kiting (Skirmish) left.
	var kite_left: float = 0.0
	## Combat v3: permanent damage x (commander level, terrain) on top of the stance.
	var mod_dealt: float = 1.0
	## Commander battle mods of its army (Commander.battle_mods), {} without one.
	var cmd: Dictionary = {}
	## Gate / wall damage x (Siegewright).
	var structure_mult: float = 1.0
	## Free-volley damage x (Hawkeye).
	var volley_mult: float = 1.0
	## Carries the army's commander (bodyguard).
	var bodyguard: bool = false
	## Seconds left running in a group rout before leaving the field (0 = not routed).
	var rout_left: float = 0.0
	var mods_applied: bool = false
	var terrain_applied: bool = false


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
	var shooter_role: String = ""
	var shooter_army: int = -1
	## Stance dealt x point-blank penalty of the shooter when it loosed.
	var dealt: float = 1.0
	## Loosed at a target still out in the open (free volley).
	var volley: bool = false
	## Gate / wall damage x of the shooter (Siegewright).
	var structure_mult: float = 1.0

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
## Wall-top archer slots taken / melee defenders placed inside the gate.
var _wall_used: int = 0
var _inner_used: int = 0
## Map sieges bend the archer slots around the town's wall (0 = straight):
## half length of the gate segment and the turn at each corner (radians).
var wall_half_side: float = 0.0
var wall_turn: float = 0.0
## The wall itself (not just the gate) was brought down to 0 hp.
var wall_breached: bool = false
## Capture ring (Attack orders on a town or fort, docs 1.6).
var capture_mode: bool = false
var capture_point: Vector2 = Vector2.ZERO
var capture_radius: float = 8.0
var capture_time: float = 60.0
var capture_progress: float = 0.0
var capture_started: bool = false
var capture_paused: bool = false
var captured: bool = false
## Running on the far (5 Hz) tick.
var far: bool = false
## Combat v2 damage tally per team: "attacker_unit>victim_unit" ->
## {"attacker", "victim", "damage", "kills", "mult"} (battle reports).
var tally: Array[Dictionary] = [{}, {}]
## Free-volley hits landed per team.
var volley_hits: Array[int] = [0, 0]
## Combat v3 (issue #161): terrain type (data/terrain.json) of the field.
var terrain: String = "open"
## Ford / bridge: half width of the crossing (0 = open). Only
## `front_cap(team)` melee soldiers per side can be in contact at once: the
## attackers crowd the crossing, the defenders line the far bank (x1.5).
var front_half: float = 0.0
var _contact: Array[int] = [0, 0]
## Morale cascades on (Engagement turns them on; bare sims stay classic).
var morale_on: bool = false
## Group key "team:army:unit" -> {"team", "army", "unit", "n", "routed"}.
var groups: Dictionary = {}
## Army key "team:army" -> morale shock (0..max_shock) from routs / a fallen commander.
var shock: Dictionary = {}
## Army ids that never rout (fight to the last).
var no_rout: Dictionary = {}
## Army key "team:army" -> "killed" / "wounded" once its commander fell.
var commander_fates: Dictionary = {}
## Routs in order: {"team", "army", "unit", "time"}.
var routs: Array[Dictionary] = []
## Army id -> enemy units killed (unit_value), for veterancy and commander XP.
var army_kills: Dictionary = {}
var _morale_check_in: float = 0.0
## Issue #170 Focus target: army id -> true. Its melee rate ranged / siege
## enemies as closer (Tactics.focus_sq_mult) when picking a target.
var focus_armies: Dictionary = {}
## Issue #212: a ram built at the siege camp batters the gate like a Siege Engine.
var ram_engine: bool = false


## Issue #221: soldiers that target each other (and projectiles that target
## soldiers) form RefCounted cycles; break them when the battle is freed so
## every finished battle does not leak its soldiers.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for s: Soldier in soldiers:
			s.target = null
		for p: Projectile in projectiles:
			p.target = null


func _init(p_context: Context = Context.ROAD, p_wall_level: int = 0, seed_value: int = 1) -> void:
	rng.seed = seed_value
	wall_level = p_wall_level if p_context != Context.ROAD else 0
	context = p_context
	tick = float(Defs.mil("battle_tick"))
	capture_time = float(Defs.mil("capture_time"))
	capture_radius = float(Defs.mil("capture_radius"))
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


## Near (10 Hz) or far (5 Hz) tick. Same rules either way.
func set_far(on: bool) -> void:
	far = on
	tick = float(Defs.mil("far_tick" if on else "battle_tick"))


## Attackers must then hold the ring around `point` (the Town Hall) to win.
func enable_capture(point: Vector2) -> void:
	capture_mode = true
	capture_point = point
	time_limit = float(Defs.mil("siege_time_limit"))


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
	var row: int = 0
	var col: int = 0
	var last_rank: int = -1
	for u: String in ids:
		var n: int = ceili(float(p_units[u]) / float(per))
		_spawned[team][u] = n
		var rk: int = rank_of(u)
		if rk != last_rank and col > 0:
			row += 1
			col = 0
		last_rank = rk
		var per_soldier: float = float(p_units[u]) / float(maxi(n, 1))
		for i: int in n:
			if walled:
				var d: Soldier = place_defender(u, town)
				d.unit_value = per_soldier
				continue
			var s: Soldier = add_soldier(u, team, Vector2.ZERO, town)
			s.unit_value = per_soldier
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


## Wall-top archer slots: N per segment over the segments facing the attack.
func wall_slot_count() -> int:
	if not has_wall():
		return 0
	return int(Defs.mil("wall_slots_per_segment")) * int(Defs.mil("wall_front_segments"))


## Where wall slot `i` stands: over the gatehouse, then out along the gate
## segment and round the corners (wall_half_side / wall_turn), so archers on
## the map stand on the real wall top.
func wall_slot_pos(i: int) -> Vector2:
	var x: float = _spread(i) * 0.9
	if wall_half_side <= 0.0 or absf(x) <= wall_half_side:
		return Vector2(x, WALL_Y)
	var d: float = absf(x) - wall_half_side
	return Vector2(signf(x) * (wall_half_side + cos(wall_turn) * d), WALL_Y + sin(wall_turn) * d)


## A defender behind the wall: ranged into a free wall-top slot (+25% range,
## half ranged damage taken), everyone else `melee_gate_depth` m inside the gate.
func place_defender(unit_id: String, town: Town, p_army_id: int = -1) -> Soldier:
	var s: Soldier = add_soldier(unit_id, DEFENDER, Vector2.ZERO, town)
	s.army_id = p_army_id
	if has_wall() and s.ranged and not s.siege and _wall_used < wall_slot_count():
		s.on_wall = true
		s.pos = wall_slot_pos(_wall_used)
		_wall_used += 1
		_apply_wall_bonus(s)
		return s
	var row: int = _inner_used / ROW_WIDTH
	var col: int = _inner_used % ROW_WIDTH
	_inner_used += 1
	var depth: float = float(Defs.mil("melee_gate_depth")) if has_wall() else 3.0
	s.pos = Vector2(_spread(col) * 0.8, depth + float(row) * ROW_SPACING)
	return s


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
	s.role = Combat.role_of(unit_id)
	s.armour_pierce = maxf(float(flags.get("armour_pierce", 0.0)), Combat.role_pierce(s.role))
	s.base_speed = s.speed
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
	set_stance(s, Combat.BALANCED)
	soldiers.append(s)
	_team[team].append(s)
	_alive[team] += 1
	if terrain != Terrain.OPEN:
		_apply_terrain(s)
	return s


## Applies a stance's modifiers (combat.json) to one soldier.
func set_stance(s: Soldier, stance_id: String) -> void:
	var st: Dictionary = Combat.stance(stance_id)
	s.stance = stance_id if Combat.valid_stance(stance_id) else Combat.BALANCED
	s.dealt = float(st.get("dealt", 1.0)) * s.mod_dealt
	s.taken_melee = float(st.get("taken_melee", 1.0))
	s.taken_ranged = float(st.get("taken_ranged", 1.0))
	if not s.cmd.is_empty():
		# Combat v3 commander traits that work through the stance.
		if s.stance == "defensive":
			s.taken_melee *= float(s.cmd.get("shield_wall_taken", 1.0))
			s.taken_ranged *= float(s.cmd.get("shield_wall_taken", 1.0))
		elif s.stance == "aggressive":
			s.dealt *= float(s.cmd.get("aggressive_dealt", 1.0))
			s.taken_melee *= float(s.cmd.get("aggressive_taken", 1.0))
			s.taken_ranged *= float(s.cmd.get("aggressive_taken", 1.0))
	s.ranged_interval = float(st.get("ranged_interval", 1.0))
	s.pursue = bool(st.get("pursue", true))
	s.kite = bool(st.get("kite", false)) and s.ranged and not s.siege and not bool(Terrain.def(terrain).get("no_kite", false))
	s.kite_left = Combat.kite("budget") if s.kite else 0.0
	if not s.retreating:
		s.speed = s.base_speed * float(st.get("battle_speed", 1.0))
	if bool(st.get("first_strike", false)) and time <= 0.0:
		s.cooldown = 0.0


## Every soldier of `team` (or of map army `p_army_id` when >= 0 / garrison).
func set_team_stance(team: int, stance_id: String, p_army_id: int = -99) -> void:
	for s: Soldier in _team[team]:
		if p_army_id == -99 or s.army_id == p_army_id:
			set_stance(s, stance_id)


func _apply_wall_bonus(s: Soldier) -> void:
	var b: float = Military.wall_defence_bonus(wall_level)
	s.reach *= 1.0 + float(Defs.mil("wall_range_bonus"))
	s.armour *= 1.0 + b
	s.dmin *= 1.0 + b
	s.dmax *= 1.0 + b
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
	if e.on_wall and not s.ranged:
		# Melee can't climb the wall.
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
	var focus: bool = not s.ranged and not focus_armies.is_empty() and focus_armies.has(s.army_id)
	var focus_mult: float = Tactics.focus_sq_mult() if focus else 1.0
	for e: Soldier in _team[1 - s.team]:
		if fast:
			if not e.alive:
				continue
		elif not _valid_target(s, e):
			continue
		if e.retreating and not s.pursue:
			# Shield wall holds its line: no chasing the routed.
			continue
		var d: float = s.pos.distance_squared_to(e.pos)
		if focus and Tactics.focus_prefers(e.ranged, e.siege):
			d *= focus_mult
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


func step() -> void:
	if finished:
		return
	var dt: float = tick
	time += dt
	if front_half > 0.0:
		_contact = [melee_in_contact(ATTACKER), melee_in_contact(DEFENDER)]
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
	_step_capture(dt)
	_step_routs(dt)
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
		elif capture_mode and gate_open() and not s.on_wall and not s.siege:
			# Through the breach to the Town Hall square (attackers hold it,
			# defenders contest it).
			var spot: Vector2 = capture_point + Vector2(float(s.id % 7) - 3.0, float((s.id / 7) % 5) - 2.0) * 0.9
			if s.pos.distance_to(spot) > 0.6:
				_move_toward(s, spot, dt)
		return
	var e: Soldier = s.target
	var dist: float = s.pos.distance_to(e.pos)
	var reach: float = s.reach + (0.0 if s.ranged else RADIUS * 2.0)
	if s.kite and s.kite_left > 0.0 and not s.on_wall and not e.ranged and dist < Combat.kite("distance") and s.cooldown > 0.0:
		# Skirmish: step back from closing melee between shots.
		s.kite_left -= dt
		var away: Vector2 = (s.pos - e.pos).normalized() if dist > 0.01 else -s.facing
		s.moving = true
		s.pos = _clamp_wall(s.pos, s.pos + away * s.speed * Combat.kite("speed_mult") * dt)
		return
	if dist <= reach:
		_face(s, e.pos)
		if not s.ranged and not s.in_contact:
			if front_half > 0.0 and _contact[s.team] >= front_cap(s.team):
				# Ford / bridge: no room in the front line; wait for a gap.
				return
			s.in_contact = true
			if front_half > 0.0:
				_contact[s.team] += 1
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
	var base: float = s.vs_siege_mult if e.siege else 1.0
	var cm: float = Combat.counter(s.role, e.role) * base
	var dmg: float = damage_roll(rng, s.dmin, s.dmax, e.armour, s.armour_pierce, cm * s.dealt * e.taken_melee)
	var tag: String = _tag(cm, e.taken_melee, false)
	_hit(s.army_id, s.unit, s.team, e, dmg, cm, tag)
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
	_damage_gate(dmg * Combat.structure_mult(s.role) * s.structure_mult, Vector2(_gate_point(s).x, 0.0))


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


## Stone on the wall segments. Only a Siege Engine brings down an L3+ wall;
## below that the wall can be battered to 0, which opens a BREACH gap.
func _damage_wall(dmg: float, at: Vector2) -> void:
	if wall_hp <= 0.0 or dmg <= 0.0:
		return
	var floor_hp: float = 1.0 if wall_level >= 3 and not _siege_engine_alive() else 0.0
	var real: float = minf(dmg, maxf(wall_hp - floor_hp, 0.0))
	wall_hp -= real
	wall_damage += real
	impacts.append({"pos": at, "kind": "wall_hit"})
	if wall_hp <= 0.0 and not wall_breached:
		wall_breached = true
		impacts.append({"pos": Vector2(at.x, 0.0), "kind": "wall_breach"})
		for s: Soldier in soldiers:
			s.retarget_in = 0.0


func _siege_engine_alive() -> bool:
	if ram_engine:
		return true
	for s: Soldier in soldiers:
		if s.alive and s.team == ATTACKER and s.structures_only:
			return true
	return false


## Callout tag for a blow at counter multiplier `cm` on a target whose
## stance takes `taken` of it.
static func _tag(cm: float, taken: float, volley: bool) -> String:
	if Combat.is_counter(cm):
		return "counter"
	if taken < 0.95:
		return "shield_wall"
	if volley:
		return "volley"
	if Combat.is_resisted(cm):
		return "resisted"
	return ""


## Books a blow (tally, signal) and deals it.
func _hit(by_army: int, by_unit: String, by_team: int, e: Soldier, dmg: float, cm: float, tag: String) -> void:
	if not e.alive:
		return
	if by_team != e.team:
		var key: String = by_unit + ">" + e.unit
		var row: Dictionary = tally[by_team].get(key, {})
		if row.is_empty():
			row = {"attacker": by_unit, "victim": e.unit, "damage": 0.0, "kills": 0, "mult": cm}
			tally[by_team][key] = row
		row["damage"] = float(row["damage"]) + minf(dmg, e.hp) * e.unit_value
		if tag == "volley":
			volley_hits[by_team] += 1
		hit_landed.emit(by_army, e.army_id, by_unit, e.unit, dmg, tag == "counter", tag, e.pos)
		_hurt(e, dmg, by_unit, by_team, by_army)
		if not e.alive:
			row["kills"] = int(row["kills"]) + 1
		return
	hit_landed.emit(by_army, e.army_id, by_unit, e.unit, dmg, false, "", e.pos)
	_hurt(e, dmg, by_unit, by_team, by_army)


func _hurt(e: Soldier, dmg: float, by_unit: String, by_team: int, by_army: int = -1) -> void:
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
		if by_team != e.team:
			army_kills[by_army] = float(army_kills.get(by_army, 0.0)) + e.unit_value
		if e.bodyguard:
			_commander_fell(e)
		if kills.size() < KILL_LOG_MAX:
			kills.append({"time": time, "killer": by_unit, "killer_team": by_team, "victim": e.unit, "victim_team": e.team, "friendly": by_team == e.team})
		soldier_fell.emit(by_army, e.army_id, by_unit, e.unit, e.pos)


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
	p.shooter_role = s.role
	p.shooter_army = s.army_id
	p.dealt = s.dealt
	p.structure_mult = s.structure_mult
	var spd: float = float(Defs.mil("projectile_speed")[p.kind])
	p.duration = maxf(s.pos.distance_to(to) / spd, 0.2)


## Fires one projectile from `s` at `e`. Hit chance = accuracy; a miss lands
## 1-4 m off and may hit whoever stands there.
func launch(s: Soldier, e: Soldier) -> Projectile:
	var dist: float = s.pos.distance_to(e.pos)
	var open: bool = not s.siege and not s.on_wall and not e.on_wall and dist > Combat.volley("distance")
	# Free volleys: an unhindered line looses faster while the enemy closes.
	s.cooldown = s.interval * s.ranged_interval * (Combat.volley("interval_mult") if open else 1.0)
	s.since_attack = 0.0
	var p := Projectile.new()
	_fill_projectile(p, s, e.pos)
	p.volley = open
	if open:
		p.dealt *= Combat.volley("damage_mult") * s.volley_mult
	if not s.on_wall and dist <= Combat.volley("point_blank"):
		# Melee reached the shooter: point-blank shots in the press are weak.
		p.dealt *= Combat.volley("point_blank_mult")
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
	var smult: float = Combat.structure_mult(p.shooter_role) * p.structure_mult
	if p.target_gate and p.hit:
		_damage_gate((p.structure_damage if p.structure_damage > 0.0 else p.dmax) * smult, p.to)
		if wall_level >= 3:
			_damage_wall(p.structure_damage * 0.5 * smult, p.to)
		return
	if p.splash > 0.0:
		if p.team == ATTACKER and has_wall() and absf(p.to.y - WALL_Y) <= p.splash + 1.0 and p.structure_damage > 0.0:
			# Catapult stones on the wall top chip the segment too.
			_damage_wall(p.structure_damage * float(Defs.mil("catapult_segment_share")) * smult, p.to)
		var hits: Array = []
		for o: Soldier in soldiers:
			if o.alive and o.pos.distance_to(p.to) <= p.splash:
				# Crews aim away from their own men: friends in the splash are
				# only hit some of the time.
				if o.team == p.team and rng.randf() >= float(Defs.mil("splash_friendly_hit_chance")):
					continue
				hits.append([o.pos.distance_to(p.to), o])
		# Balance (Phase C-b): nearest few only, damage falls off to the edge,
		# so one stone can't wipe a packed gate defence.
		hits.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		for i: int in mini(hits.size(), int(Defs.mil("splash_max_victims"))):
			_hit_by(p, hits[i][1], splash_falloff(float(hits[i][0]), p.splash))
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


## Splash damage multiplier at `d` m from the impact: 1.0 at the centre,
## `splash_falloff_edge` at the rim (linear).
static func splash_falloff(d: float, radius: float) -> float:
	if radius <= 0.0:
		return 1.0
	var edge: float = float(Defs.mil("splash_falloff_edge"))
	return lerpf(1.0, edge, clampf(d / radius, 0.0, 1.0))


func _hit_by(p: Projectile, o: Soldier, dmg_scale: float = 1.0) -> void:
	var mult: float = dmg_scale
	if o.on_wall:
		mult = float(Defs.mil("wall_ranged_damage_taken"))
	var cm: float = 1.0
	var taken: float = 1.0
	var dealt: float = 1.0
	if o.team != p.team:
		cm = Combat.counter(p.shooter_role, o.role)
		if p.from_wall:
			cm = 1.0 + (cm - 1.0) * float(Combat.cfg().get("wall_counter_share", 1.0))
		taken = o.taken_ranged
		dealt = p.dealt
	var dmg: float = maxf(damage_roll(rng, p.dmin, p.dmax, o.armour, p.armour_pierce, cm * dealt * taken) * mult, 1.0)
	_hit(p.shooter_army, p.shooter_unit, p.team, o, dmg, cm, _tag(cm, taken, p.volley))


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


# --- Capture ring (docs 1.6) ----------------------------------------------

func in_capture_ring(p: Vector2) -> bool:
	return p.distance_to(capture_point) <= capture_radius


## Living defenders inside the walls (wall-top archers don't count).
func defenders_inside() -> int:
	var n: int = 0
	for s: Soldier in _team[DEFENDER]:
		if s.alive and not s.on_wall and not s.retreating and _inside(s.pos):
			n += 1
	return n


## Any living defender (not on the wall) standing in the capture ring.
func defender_in_ring() -> bool:
	for s: Soldier in _team[DEFENDER]:
		if s.alive and not s.on_wall and not s.retreating and in_capture_ring(s.pos):
			return true
	return false


## Real units represented by living, non-retreating attackers in the ring.
func capture_ring_units() -> float:
	var n: float = 0.0
	for s: Soldier in _team[ATTACKER]:
		if s.alive and not s.retreating and in_capture_ring(s.pos):
			n += maxf(s.unit_value, 0.0)
	return n


func _step_capture(dt: float) -> void:
	if not capture_mode or captured or not gate_open():
		return
	var att_units: float = capture_ring_units()
	var min_units: float = float(Defs.mil("capture_min_units"))
	var def_in: bool = defender_in_ring()
	if not capture_started and att_units >= min_units:
		capture_started = true
		impacts.append({"pos": capture_point, "kind": "capture_start"})
	if not capture_started:
		return
	capture_paused = def_in or att_units < min_units
	if capture_paused:
		return
	capture_progress = minf(capture_progress + dt, capture_time)
	if capture_progress >= capture_time:
		captured = true


func capture_share() -> float:
	return clampf(capture_progress / maxf(capture_time, 0.001), 0.0, 1.0)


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
	if capture_mode:
		if captured:
			_finish(ATTACKER)
			return
		if gate_open():
			# Inside: the capture ring ends it, or the siege limit holds the town.
			if time >= time_limit:
				_finish(DEFENDER)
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
			and wall_level >= 3 and int(attacker_units.get("siege_engine", 0)) <= 0 and not ram_engine:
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


# --- Combat v3 (issue #161): commanders, veterancy, terrain, morale ---------

static func army_key(team: int, p_army_id: int) -> String:
	return "%d:%d" % [team, p_army_id]


static func group_key(team: int, p_army_id: int, unit_id: String) -> String:
	return "%d:%d:%s" % [team, p_army_id, unit_id]


## Applies an army's commander mods (`Commander.battle_mods()`, {} for none)
## and veterancy bonus (0.05 = +5% damage and hp) to its soldiers, once.
## `p_army_id` -99 = every soldier of `team` (bare sims in tests). The
## commander rides with a bodyguard: the rearmost melee soldier (any soldier
## without melee), hp x bodyguard_hp.
func apply_army_mods(team: int, p_army_id: int, cmd: Dictionary, vet_bonus: float = 0.0) -> void:
	var mine: Array[Soldier] = []
	for s: Soldier in _team[team]:
		if (p_army_id == -99 or s.army_id == p_army_id) and s.alive and not s.mods_applied:
			mine.append(s)
	var guard: Soldier = null
	for s: Soldier in mine:
		s.mods_applied = true
		var vb: float = 1.0 + maxf(vet_bonus, 0.0)
		var hp_mult: float = vb * float(cmd.get("hp", 1.0))
		s.hp *= hp_mult
		s.max_hp *= hp_mult
		s.dmin *= vb
		s.dmax *= vb
		if not cmd.is_empty():
			s.cmd = cmd
			s.mod_dealt *= float(cmd.get("dealt", 1.0))
			s.structure_mult *= float(cmd.get("structure_damage", 1.0))
			if s.ranged and not s.siege:
				s.reach *= float(cmd.get("ranged_range", 1.0))
				s.accuracy = minf(s.accuracy * float(cmd.get("ranged_accuracy", 1.0)), 0.98)
				s.volley_mult *= float(cmd.get("volley_damage", 1.0))
			if not s.siege and not s.on_wall and (guard == null or (not s.ranged and (guard.ranged or rank_of(s.unit) >= rank_of(guard.unit)))):
				guard = s
		set_stance(s, s.stance)
	if guard != null:
		guard.bodyguard = true
		var bh: float = float(Commander.cfg().get("bodyguard_hp", 1.5))
		guard.hp *= bh
		guard.max_hp *= bh


## Sets the field's terrain (data/terrain.json) for every soldier, present and later.
func set_terrain(type_id: String) -> void:
	terrain = type_id if Terrain.valid(type_id) else Terrain.OPEN
	front_half = Terrain.value(terrain, "front_half_width", 0.0)
	for s: Soldier in soldiers:
		_apply_terrain(s)
		set_stance(s, s.stance)


func _apply_terrain(s: Soldier) -> void:
	if s.terrain_applied or terrain == Terrain.OPEN:
		return
	s.terrain_applied = true
	if s.ranged and not s.on_wall:
		s.accuracy *= Terrain.value(terrain, "ranged_accuracy", 1.0)
	if s.team == DEFENDER:
		s.mod_dealt *= Terrain.value(terrain, "defender_dealt", 1.0)
		if s.ranged and not s.siege:
			s.reach *= Terrain.value(terrain, "defender_ranged_range", 1.0)
	else:
		s.mod_dealt *= Terrain.value(terrain, "attacker_dealt", 1.0)
	s.dealt = Combat.stance_value(s.stance, "dealt", 1.0) * s.mod_dealt


## Melee soldiers of `team` that fit in the front at a ford / bridge: two
## ranks across the crossing; the defenders on the bank get half as many again.
func front_cap(team: int) -> int:
	if front_half <= 0.0:
		return 1 << 20
	var n: int = (int(front_half * 2.0 / COL_SPACING) + 1) * 2
	return n if team == ATTACKER else ceili(float(n) * 1.5)


## Attacking melee soldiers in contact with an enemy right now.
func melee_in_contact(team: int) -> int:
	var n: int = 0
	for s: Soldier in _team[team]:
		if s.alive and not s.ranged and s.in_contact and not s.retreating:
			n += 1
	return n


func shock_of(team: int, p_army_id: int) -> float:
	return float(shock.get(army_key(team, p_army_id), 0.0))


func add_shock(team: int, p_army_id: int, amount: float) -> void:
	var k: String = army_key(team, p_army_id)
	shock[k] = minf(float(shock.get(k, 0.0)) + maxf(amount, 0.0), Commander.morale("max_shock", 0.45))


## Share of a rout shock army `p_army_id` shrugs off: its commander's
## cascade_resist (Iron Will, Shieldbearer; gone once the commander fell)
## and Shield Wall, combined.
func cascade_resist(team: int, p_army_id: int) -> float:
	var keep: float = 1.0
	for s: Soldier in _team[team]:
		if s.army_id != p_army_id or not s.alive:
			continue
		if not commander_fates.has(army_key(team, p_army_id)):
			keep *= 1.0 - float(s.cmd.get("cascade_resist", 0.0))
		if s.stance == "defensive":
			keep *= 1.0 - Commander.morale("shield_wall_resist", 0.35)
		break
	return 1.0 - keep


func _register_groups() -> void:
	for s: Soldier in soldiers:
		var k: String = group_key(s.team, s.army_id, s.unit)
		if not groups.has(k):
			groups[k] = {"team": s.team, "army": s.army_id, "unit": s.unit, "n": 0, "routed": false, "ids": {}}
		var g: Dictionary = groups[k]
		if not (g["ids"] as Dictionary).has(s.id):
			g["ids"][s.id] = true
			g["n"] = int(g["n"]) + 1


func _group_state(k: String) -> Dictionary:
	var g: Dictionary = groups[k]
	var alive: int = 0
	var c := Vector2.ZERO
	for s: Soldier in _team[int(g["team"])]:
		if s.alive and not s.retreating and s.army_id == int(g["army"]) and s.unit == String(g["unit"]):
			alive += 1
			c += s.pos
	return {"alive": alive, "center": c / float(maxi(alive, 1))}


## Morale cascades (every 0.5 s): a group down to group_rout_share + its
## army's shock routs; friendly groups within cascade_radius take a shock.
func _step_routs(dt: float) -> void:
	for s: Soldier in soldiers:
		if s.rout_left > 0.0 and s.alive:
			s.rout_left -= dt
			if s.rout_left <= 0.0:
				withdraw(s)
	if not morale_on:
		return
	_morale_check_in -= dt
	if _morale_check_in > 0.0:
		return
	_morale_check_in = 0.5
	_register_groups()
	var share: float = Commander.morale("group_rout_share", 0.3)
	var min_n: int = int(Commander.morale("min_group_soldiers", 3))
	for k: String in groups.keys():
		var g: Dictionary = groups[k]
		var team: int = int(g["team"])
		if bool(g["routed"]) or int(g["n"]) < min_n or no_rout.has(int(g["army"])):
			continue
		if team == DEFENDER and has_wall():
			# Wall defenders are home: they hold.
			continue
		if _live_groups(team) < 2:
			continue
		var st: Dictionary = _group_state(k)
		var alive: int = int(st["alive"])
		if alive <= 0:
			continue
		if float(alive) / float(g["n"]) <= share + shock_of(team, int(g["army"])):
			rout_group(k)


## Groups of `team` that still stand (some alive, not routed).
func _live_groups(team: int) -> int:
	var n: int = 0
	for k: String in groups:
		var g: Dictionary = groups[k]
		if int(g["team"]) == team and not bool(g["routed"]) and int(_group_state(k)["alive"]) > 0:
			n += 1
	return n


## Routs group `k`: its soldiers turn and run (free hits for rout_time s, then
## they leave the field alive). Nearby friendly armies take the cascade shock.
func rout_group(k: String) -> void:
	if not groups.has(k):
		_register_groups()
	if not groups.has(k) or bool(groups[k]["routed"]):
		return
	var g: Dictionary = groups[k]
	g["routed"] = true
	var team: int = int(g["team"])
	var st: Dictionary = _group_state(k)
	var center: Vector2 = st["center"]
	var dir := Vector2(0, -1.0 if team == ATTACKER else 1.0)
	for s: Soldier in _team[team]:
		if s.alive and not s.retreating and s.army_id == int(g["army"]) and s.unit == String(g["unit"]):
			s.retreating = true
			s.retreat_dir = dir
			s.speed = s.base_speed * float(Defs.mil("retreat_speed_mult"))
			s.retreat_wait = float(Defs.mil("retreat_turn_time"))
			s.rout_left = Commander.morale("rout_time", 3.0) + s.retreat_wait
			s.target = null
	for s: Soldier in _team[1 - team]:
		s.retarget_in = minf(s.retarget_in, 0.1)
	routs.append({"team": team, "army": int(g["army"]), "unit": String(g["unit"]), "time": time})
	group_routed.emit(team, int(g["army"]), String(g["unit"]), center)
	# Cascade: every friendly army with a standing group close by is shaken.
	var radius: float = Commander.morale("cascade_radius", 14.0)
	var hit: Dictionary = {}
	for ok: String in groups:
		var og: Dictionary = groups[ok]
		if ok == k or int(og["team"]) != team or bool(og["routed"]) or hit.has(int(og["army"])):
			continue
		var os: Dictionary = _group_state(ok)
		if int(os["alive"]) <= 0 or (os["center"] as Vector2).distance_to(center) > radius:
			continue
		hit[int(og["army"])] = true
	for aid: int in hit:
		add_shock(team, aid, Commander.morale("cascade_shock", 0.12) * (1.0 - cascade_resist(team, aid)))


func _commander_fell(e: Soldier) -> void:
	e.bodyguard = false
	var k: String = army_key(e.team, e.army_id)
	if commander_fates.has(k):
		return
	var killed: bool = rng.randf() < float(Commander.cfg().get("fall_kill_chance", 0.5))
	commander_fates[k] = "killed" if killed else "wounded"
	add_shock(e.team, e.army_id, Commander.morale("commander_shock", 0.2))
	commander_fell.emit(e.team, e.army_id, killed, e.pos)

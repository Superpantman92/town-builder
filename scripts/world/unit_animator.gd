class_name UnitAnimator
extends RefCounted
## Shader-free poses in figure space, where +Z points towards the enemy.

enum State { MARCH, ROUT, MELEE, SPEAR, BRACE, ARCHER, SLINGER, CATAPULT, RAM }


static func gait(time: float, phase: float, moving: bool) -> Transform3D:
	if moving:
		var stride: float = time * TAU * 1.75 + phase
		var swing: float = sin(stride)
		var bob: float = absf(swing) * 0.17
		return _pose(Vector3(0.10 + cos(stride * 2.0) * 0.08, swing * 0.14, swing * 0.13),
				Vector3(swing * 0.035, bob, 0.0))
	var sway: float = sin(time * 2.1 + phase)
	return _pose(Vector3(sway * 0.025, 0.0, sway * 0.045), Vector3(0.0, 0.02 + sway * 0.02, 0.0))


static func combat(s: BattleSim.Soldier, time: float, tick_offset: float) -> Transform3D:
	var state: State = state_for(s)
	return pose_for(s, time, state, attack_phase(s, state, tick_offset))


static func state_for(s: BattleSim.Soldier) -> State:
	if s.retreating:
		return State.ROUT
	if s.moving:
		return State.MARCH
	if s.siege:
		return State.RAM if s.structures_only else State.CATAPULT
	if s.unit == "slinger" or s.role == "slinger":
		return State.SLINGER
	if s.ranged:
		return State.ARCHER
	if s.spear:
		return State.BRACE if s.stance == "defensive" else State.SPEAR
	return State.MELEE


## x = windup or draw, y = release and follow-through.
static func attack_phase(s: BattleSim.Soldier, state: State, tick_offset: float) -> Vector2:
	if state == State.MARCH or state == State.ROUT:
		return Vector2.ZERO
	var since: float = s.since_attack + tick_offset
	var reach: float = s.reach if s.ranged else s.reach + BattleSim.RADIUS * 2.0
	var ready: bool = s.target_gate or (s.target != null and s.target.alive
			and s.pos.distance_squared_to(s.target.pos) <= reach * reach)
	var draw_time: float = minf(0.78 if state == State.CATAPULT or state == State.SLINGER else 0.52, s.interval * 0.42)
	var draw: float = 0.0
	if ready:
		draw = 1.0 - smoothstep(0.0, draw_time, maxf(0.0, s.cooldown - tick_offset))
	var release: float = 1.0 - smoothstep(0.0, 0.52 if state == State.CATAPULT else 0.34, since)
	return Vector2(draw, release)


static func pose_for(s: BattleSim.Soldier, time: float, state: State, phase: Vector2) -> Transform3D:
	if state == State.ROUT and s.retreat_wait <= 0.0 and s.moving:
		return gait(time * 1.45, s.id * 0.68, true)
	if state == State.MARCH or state == State.ROUT:
		if s.siege:
			return _pose(Vector3(sin(time * 9.0 + s.id) * 0.035, 0.0, 0.0), Vector3.ZERO)
		return gait(time, s.id * 0.68, state == State.MARCH)
	var draw: float = phase.x
	var release: float = phase.y
	if state == State.RAM:
		return _pose(Vector3(0.10 * release, 0.0, 0.0), Vector3(0.0, 0.0, 0.85 * release))
	if state == State.CATAPULT:
		return _pose(Vector3(-0.13 * release, 0.0, 0.0), Vector3(0.0, 0.09 * release, -0.36 * release))
	if state == State.BRACE:
		return _pose(Vector3(0.12 + 0.22 * release, 0.0, -0.10), Vector3(0.0, -0.10, 0.33 * release))
	if draw + release <= 0.0:
		return gait(time, s.id * 0.68, false)
	if state == State.SLINGER:
		return _pose(Vector3(0.35 * release, -0.28 * draw + release * 0.78, -0.16 * draw + 0.3 * release),
				Vector3(0.0, 0.10 * release, 0.35 * release))
	if state == State.ARCHER:
		return _pose(Vector3(-0.13 * draw + 0.12 * release, -0.58 * draw + 0.22 * release, 0.10 * draw),
				Vector3(-0.10 * draw, 0.0, -0.13 * release))
	if state == State.SPEAR:
		return _pose(Vector3(-0.16 * draw + 0.64 * release, 0.12 * draw, 0.13 * release),
				Vector3(0.0, 0.03 * release, 0.70 * release - 0.13 * draw))
	return _pose(Vector3(-0.39 * draw + 0.52 * release, 0.47 * draw - 0.50 * release, 0.26 * release),
			Vector3(0.0, 0.12 * release, 0.50 * release - 0.12 * draw))


static func equipment_motion(unit: String, state: State, phase: Vector2) -> Color:
	match unit:
		"slinger":
			return Color(TAU * phase.x + 0.8 * phase.y, 1.0, 0.0, 0.0)
		"spearman", "trained_spearman":
			return Color(-1.05 if state == State.BRACE else -0.45 * phase.y, 2.0, 0.0, 0.0)
		"catapult":
			return Color(-0.35 * phase.x - 1.50 * phase.y, 3.0, 0.0, 0.0)
		"bowman", "skilled_bowman":
			return Color(0.42 * phase.x, 4.0, 0.0, 0.0)
	return Color(0, 0, 0, 0)


static func facing(s: BattleSim.Soldier, tick_offset: float, animated: bool) -> Vector2:
	if not animated or not s.retreating or s.retreat_wait <= 0.0:
		return s.facing
	var turn_time: float = float(Defs.mil("retreat_turn_time"))
	var turn: float = 1.0 - clampf((s.retreat_wait - tick_offset) / turn_time, 0.0, 1.0)
	return s.facing.rotated(s.facing.angle_to(s.retreat_dir) * smoothstep(0.0, 1.0, turn))


static func _pose(angles: Vector3, offset: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(angles), offset)

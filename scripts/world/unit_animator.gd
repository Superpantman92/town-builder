class_name UnitAnimator
extends RefCounted
## Shader-free poses in figure space, where +Z points towards the enemy.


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
	if s.moving or s.retreating:
		if s.siege:
			return _pose(Vector3(sin(time * 9.0 + s.id) * 0.035, 0.0, 0.0), Vector3.ZERO)
		return gait(time, s.id * 0.68, s.moving)
	var since: float = s.since_attack + tick_offset
	var reach: float = s.reach if s.ranged else s.reach + BattleSim.RADIUS * 2.0
	var ready: bool = s.target_gate or (s.target != null and s.target.alive
			and s.pos.distance_squared_to(s.target.pos) <= reach * reach)
	var draw_time: float = minf(0.52, s.interval * 0.42)
	var draw: float = 0.0
	if ready:
		draw = 1.0 - smoothstep(0.0, draw_time, maxf(0.0, s.cooldown - tick_offset))
	var release: float = 1.0 - smoothstep(0.0, 0.34, since)
	if s.siege:
		if s.structures_only:
			return _pose(Vector3(0.10 * release, 0.0, 0.0), Vector3(0.0, 0.0, 0.85 * release))
		return _pose(Vector3(-0.25 * release, 0.0, 0.0), Vector3(0.0, 0.13 * release, -0.56 * release))
	if draw + release <= 0.0:
		return gait(time, s.id * 0.68, false)
	if s.unit == "slinger":
		var whirl: float = sin(TAU * draw)
		return _pose(Vector3(0.35 * release, whirl * 0.80 + release * 0.78, -0.38 * draw + 0.3 * release),
				Vector3(0.0, 0.10 * release, 0.35 * release))
	if s.ranged:
		return _pose(Vector3(-0.13 * draw + 0.12 * release, -0.58 * draw + 0.22 * release, 0.10 * draw),
				Vector3(-0.10 * draw, 0.0, -0.13 * release))
	if s.spear:
		return _pose(Vector3(-0.16 * draw + 0.64 * release, 0.12 * draw, 0.13 * release),
				Vector3(0.0, 0.03 * release, 0.70 * release - 0.13 * draw))
	return _pose(Vector3(-0.39 * draw + 0.52 * release, 0.47 * draw - 0.50 * release, 0.26 * release),
			Vector3(0.0, 0.12 * release, 0.50 * release - 0.12 * draw))


static func _pose(angles: Vector3, offset: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(angles), offset)

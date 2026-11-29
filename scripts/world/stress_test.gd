extends Node
## Debug FPS test page (docs/REDESIGN_ARMIES_UI.md 1.7): opens a 300-unit
## wall assault on the world map (150 attackers with rams and catapults vs a
## 150-strong garrison on an L3 wall) and logs the frame rate to the console
## once a second. Start it from the menu ("Stress test"), with `?stress=1` on
## the web build, or `-- --stress` on the command line (`--stress-seconds=N`
## quits after N seconds and prints a summary).

const ATTACKERS := {"trained_footman": 95, "spearman": 20, "bowman": 30, "catapult": 2, "siege_engine": 3}
const DEFENDERS := {"footman": 70, "spearman": 30, "bowman": 30, "crossbowman": 20}
const TARGET := "baron"
const Tutorial := preload("res://scripts/ui/tutorial.gd")

var engagement: Engagement
var _t: float = 0.0
var _next_log: float = 1.0
var _frames: int = 0
var _samples: Array[float] = []
var _quit_after: float = -1.0
## --stress-shots=DIR: screenshots of the assault, the breach and the fight in the gap.
var _shot_dir: String = ""
var _shots: Dictionary = {}
var _breach_t: float = -1.0


## Set once the requested stress test has started, so Quit to Menu doesn't
## loop straight back into it.
static var consumed: bool = false


## The URL or command line asks for it and it hasn't run yet this session.
static func should_auto_start() -> bool:
	return not consumed and requested()


## True when the URL (?stress=1) or the command line (--stress) asks for it.
static func requested() -> bool:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--stress" or arg.begins_with("--stress-seconds"):
			return true
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search", true)
		return q is String and String(q).contains("stress=1")
	return false


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--stress-seconds="):
			_quit_after = float(arg.get_slice("=", 1))
		elif arg.begins_with("--stress-shots="):
			_shot_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--stress-speed="):
			Game.set_speed(float(arg.get_slice("=", 1)))
	engagement = spawn()
	_look_at_gate()
	# Again after the first frame, in case the match view re-centred on home.
	_look_at_gate.call_deferred()
	var ui: Node = get_parent().get_node_or_null("UI")
	if ui != null:
		for c: Node in ui.get_children():
			if c.get_script() == Tutorial:
				(c as Control).hide()
	print("[stress] 300-unit wall assault started: %d soldiers on the map" % soldier_count())


## Builds the battle through the normal order API: a player army ordered to
## ATTACK the Baron's L3-walled town, put on its doorstep so it arrives now.
static func spawn() -> Engagement:
	Game.ai_enabled = false
	var dest: Town = Game.town(TARGET)
	dest.set_level("wall", 3)
	dest.units = DEFENDERS.duplicate()
	Game.walls_changed.emit(TARGET)
	var home: Town = Game.player_town()
	Town.add_units(home.units, ATTACKERS)
	Game.player_town().stock["gold"] = 10000
	var a: Army = Game.create_army(Game.PLAYER_TOWN, ATTACKERS.duplicate())
	if a == null or not Game.issue_order(a.id, Army.Order.ATTACK, TARGET):
		push_warning("stress test: could not order the attack")
		return null
	a.fight_to_last = true
	a.travelled = a.path_length - 0.01
	Game.step(0.05)
	return Game.siege_at(TARGET)


static func soldier_count() -> int:
	var n: int = 0
	for e: Engagement in Game.engagements:
		n += e.sim.soldiers.size()
	return n


func _process(delta: float) -> void:
	_t += delta
	_frames += 1
	if _shot_dir != "":
		_take_shots()
	if _t < _next_log:
		return
	var fps: float = Engine.get_frames_per_second()
	_samples.append(fps)
	var alive: int = 0
	for e: Engagement in Game.engagements:
		alive += e.sim.alive_count(0) + e.sim.alive_count(1)
	# Process time per frame: sim + MultiMesh updates (the CPU side of the budget).
	var cpu_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	print("[stress] t=%ds fps=%d soldiers=%d alive=%d process=%.2fms" % [roundi(_t), roundi(fps), soldier_count(), alive, cpu_ms])
	_next_log += 1.0
	if _quit_after > 0.0 and _t >= _quit_after:
		var sum: float = 0.0
		var lo: float = INF
		for f: float in _samples.slice(2):
			sum += f
			lo = minf(lo, f)
		var n: int = maxi(_samples.size() - 2, 1)
		print("[stress] summary: mean fps=%.1f min fps=%.1f over %d s" % [sum / n, lo, n])
		get_tree().quit()


## Camera outside the gate, a little off-axis, looking in at the walls.
func _look_at_gate() -> void:
	var rig: Node = get_parent().get_node_or_null("CameraRig")
	if rig == null or engagement == null:
		return
	var out: Vector3 = -engagement.fwd
	rig.set("yaw_deg", rad_to_deg(atan2(out.x, out.z)) + 35.0)
	rig.set("distance", 80.0)
	rig.call("focus", engagement.center - engagement.fwd * 6.0)


func _take_shots() -> void:
	if engagement == null:
		return
	var rig: Node = get_parent().get_node_or_null("CameraRig")
	if _breach_t < 0.0 and engagement.sim.gate_open():
		_breach_t = _t
	if _t > 10.0:
		_shot("siege_archers_on_walls_ram_at_gate")
	if _breach_t >= 0.0 and _t > _breach_t + 1.0:
		_shot("siege_breach_dust")
	if _breach_t >= 0.0 and _t > _breach_t + 4.0:
		_shot("siege_fight_in_the_gap")
	if _shots.has("siege_fight_in_the_gap") and engagement.sim.capture_started and engagement.sim.capture_progress > 5.0 and not _shots.has("siege_capture_ring"):
		if rig != null:
			rig.call("focus", engagement.to_world(engagement.sim.capture_point))
	if _shots.has("siege_fight_in_the_gap") and engagement.sim.capture_progress > 5.0:
		_shot("siege_capture_ring", 1.0)
func _shot(name: String, delay: float = 0.0) -> void:
	if _shots.has(name):
		if delay > 0.0 and float(_shots[name]) > 0.0 and _t >= float(_shots[name]):
			_save(name)
			_shots[name] = -1.0
		return
	if delay > 0.0:
		_shots[name] = _t + delay
		return
	_shots[name] = -1.0
	_save(name)


func _save(name: String) -> void:
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = "%s/%s.png" % [_shot_dir, name]
	img.save_png(path)
	print("[stress] screenshot %s" % path)

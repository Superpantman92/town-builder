extends Node
## Debug FPS test page (docs/REDESIGN_ARMIES_UI.md 1.7): opens a 300-unit
## wall assault on the world map (150 attackers with rams and catapults vs a
## 150-strong garrison on an L3 wall) and logs the frame rate to the console
## once a second. Start it from the menu ("Stress test"), with `?stress=1` on
## the web build, or `-- --stress` on desktop. Use `?stress=late` or
## `-- --stress-late` for the late-game workload and `--stress-seconds=N`
## (web: `&seconds=N`) to print an aggregate after N seconds. Fixed-workload
## comparisons use `--stress-frames=N` (web: `&frames=N`) after warm-up.

const ATTACKERS := {"trained_footman": 95, "spearman": 20, "bowman": 30, "catapult": 2, "siege_engine": 3}
const DEFENDERS := {"footman": 70, "spearman": 30, "bowman": 30, "crossbowman": 20}
const TARGET := "baron"
const EXTRA_TOWN := "stress_south"
const COMBAT_UNITS := {"footman": 35, "bowman": 15, "spearman": 10}
const MARCH_UNITS := {"footman": 15, "spearman": 8, "bowman": 8, "catapult": 2}
const WARMUP_SECONDS := 2.0
const WARMUP_FRAMES := 30
const BENCHMARK_STEP := 1.0 / 12.0

var engagement: Engagement
var _t: float = 0.0
var _next_log: float = 1.0
var late_game: bool = false
var sampled_frames: int = 0
var rendered_frames: int = 0
var _sample_target: int = 0
var _driving_clock: bool = false
var _game_was_processing: bool = false
var _started_ms: int
var _last_frame_ms: int
var _frame_ms: int = 0
var _draw_calls: int = 0
var _nodes: int = 0
var _objects: int = 0
var _reported: bool = false
var _close_view: bool = false
var _preset_before: int = -1
var _overrides_before: Dictionary = {}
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
		if arg in ["--stress", "--stress-late"] or arg.begins_with("--stress-seconds=") \
			or arg.begins_with("--stress-frames="):
			return true
	return _web_option("stress") in ["1", "late"]


static func _web_option(key: String) -> String:
	if OS.has_feature("web"):
		var value: Variant = JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get(%s)" % JSON.stringify(key), true)
		if value is String:
			return value
	return ""


## An explicit benchmark preset is temporary and bypasses the web sampler.
static func quality_id(label: String) -> int:
	return Settings.GRAPHICS_LABELS.find(label.to_lower().capitalize())


func _ready() -> void:
	late_game = late_game or _web_option("stress") == "late"
	_close_view = _web_option("view") == "close"
	_quit_after = float(_web_option("seconds"))
	_sample_target = int(_web_option("frames"))
	var quality: String = _web_option("quality")
	var scale: String = _web_option("scale")
	var spectacle: String = _web_option("spectacle")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--stress-seconds="):
			_quit_after = float(arg.get_slice("=", 1))
		elif arg.begins_with("--stress-frames="):
			_sample_target = int(arg.get_slice("=", 1))
		elif arg.begins_with("--stress-quality="):
			quality = arg.get_slice("=", 1)
		elif arg.begins_with("--stress-scale="):
			scale = arg.get_slice("=", 1)
		elif arg == "--stress-late":
			late_game = true
		elif arg == "--stress-close":
			_close_view = true
		elif arg.begins_with("--stress-spectacle="):
			spectacle = arg.get_slice("=", 1)
		elif arg.begins_with("--stress-shots="):
			_shot_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--stress-speed="):
			Game.set_speed(float(arg.get_slice("=", 1)))
	var preset: int = quality_id(quality)
	if preset >= 0 or scale.is_valid_float():
		_preset_before = Settings.graphics_quality
		_overrides_before = Settings.graphics_overrides.duplicate()
		if preset >= 0:
			Settings.graphics_quality = preset as Settings.GraphicsQuality
			Settings.graphics_overrides.clear()
		if scale.is_valid_float():
			Settings.graphics_overrides["render_scale"] = clampf(float(scale), Settings.RENDER_SCALE_MIN, 1.0)
		Settings.apply()
	# Issue #191: the stress page drives raw garrisons, not always-assigned troops.
	Game.allow_loose_units = true
	if late_game:
		# The boosted towns already qualify for Crown victory. Keep this
		# fixture running so the score screen can't freeze the workload.
		Game.arc_enabled = false
		Game.rng.seed = 157
		_prepare_towns()
	engagement = spawn()
	if late_game:
		_spawn_late_armies()
		if spectacle in ["invasion", "revolt", "famine", "succession"]:
			_prepare_spectacle(spectacle)
	if late_game and not _close_view:
		_look_at_map()
	else:
		_look_at_gate()
	var tutorial: Control = get_parent().get("tut")
	if tutorial != null:
		tutorial.hide()
	if _sample_target > 0 or preset >= 0:
		# A fixed preset and the automatic sampler are separate comparisons.
		var rig: CameraRig = get_parent().get_node("CameraRig")
		rig.sample_web_quality = preset < 0 and _web_option("auto") == "1"
	if _sample_target > 0:
		# Equal simulated work in every measured frame, independent of the renderer's FPS.
		_game_was_processing = Game.is_processing()
		_driving_clock = true
		Game.set_process(false)
		process_priority = Game.process_priority - 1
	_started_ms = Time.get_ticks_msec()
	_last_frame_ms = _started_ms
	print("[stress] towns=%d armies=%d battles=%d soldiers=%d quality=%s" %
		[Game.town_order.size(), Game.armies.size(), Game.engagements.size(), soldier_count(),
		Settings.GRAPHICS_LABELS[Settings.graphics_quality]])


func _prepare_towns() -> void:
	var home: Town = Game.player_town()
	var extra := Town.create_start(EXTRA_TOWN, "Southwatch", home.owner, home.color, false)
	Game.towns[extra.id] = extra
	Game.town_order.append(extra.id)
	Game.roads.add_node(extra.id, Vector3(0, 0, 117), "town", extra.display_name)
	Game.roads.add_edge("wp_s", extra.id)
	for id: String in Game.town_order:
		var town: Town = Game.town(id)
		town.set_level("town_hall", 3)
		town.set_level("wall", 3)
		town.population = 80
		town.stock["grain"] = 80000
		town.stock["gold"] = 80000
		for building: String in ["farm", "woodcutter", "quarry", "iron_mine", "barracks",
			"archery_range", "market", "storehouse", "blacksmith", "watchtower"]:
			town.set_level(building, 2)
	home.set_level("watchtower", 3)
	home.research["spy_network"] = 1
	home.research["royal_cartographers"] = 1
	for id: String in ["player", "merchant"]:
		var town: Town = Game.town(id)
		town.plots[town.plots_of("farm")[0]]["burned"] = true
		town.queue.append({"target": Town.plot_target(town.plots_of("quarry")[0]),
			"to_level": 3, "time_left": 60.0, "time_total": 90.0})
	var world: Node3D = get_parent().get_node("World")
	world.rebuild()
	var battles: Node3D = get_parent().get_node("EngagementLayer")
	battles._build_borders()


func _prepare_spectacle(kind: String) -> void:
	Game.late_game.built["citadel"] = TARGET
	Game.late_game.built_by["citadel"] = {"owner": TARGET, "t": Game.clock}
	Game.late_game.start("merchant", "market_hall", "merchant", Game.clock)["stages"] = 1
	Game.late_game.start(Game.PLAYER_TOWN, "cathedral", Game.PLAYER_TOWN, Game.clock)["stages"] = 2
	Game.late_game.claim("marshal", TARGET, Game.clock)
	Game.crowns.current[TARGET] = 8
	Game.town(TARGET).population += 1
	Game.late_game_event.emit({"kind": "wonder_built", "owner": TARGET})
	Game.late_game_event.emit({"kind": "title_claimed", "owner": TARGET, "text": "The Baron claims the title of Marshal."})
	Game.late_game_changed.emit()
	Game.start_crisis(kind)


func _spawn_late_armies() -> void:
	# Two road fights and five independent marching columns in addition to the siege.
	_add_road_battle("player", "baron", "wp_w")
	_add_road_battle("merchant", "warlord", "wp_e")
	for route: Array in [["player", "merchant", 20.0], ["merchant", "warlord", 20.0],
		["baron", "warlord", 55.0], ["warlord", "merchant", 20.0], [EXTRA_TOWN, "player", 20.0]]:
		var a: Army = _add_army(route[0], route[1], MARCH_UNITS)
		a.travelled = route[2]


static func _add_army(origin: String, target: String, units: Dictionary) -> Army:
	var town: Town = Game.town(origin)
	var army := Army.create(Game._next_army_id, town.owner, origin, target, Army.Mode.REINFORCE, units, Game.roads)
	Game._next_army_id += 1
	army.name = "Army %d" % army.id
	army.disband_on_return = false
	army.fight_to_last = true
	Town.add_units(town.away, units)
	Game.armies.append(army)
	return army


static func _add_road_battle(left: String, right: String, center_node: String) -> void:
	var a: Army = _add_army(left, center_node, COMBAT_UNITS)
	var b: Army = _add_army(right, center_node, COMBAT_UNITS)
	var center: Vector3 = Game.roads.position_of(center_node)
	Game._start_engagement(a, center - Vector3.RIGHT * 5.0, b, center + Vector3.RIGHT * 5.0)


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
	Treasury.add(Game.player_town(), 10000)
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


func _exit_tree() -> void:
	_restore_clock()
	if _preset_before >= 0:
		Settings.graphics_quality = _preset_before as Settings.GraphicsQuality
		Settings.graphics_overrides = _overrides_before
		if not get_tree().root.is_queued_for_deletion():
			Settings.apply.call_deferred()


func _restore_clock() -> void:
	if _driving_clock:
		Game.set_process(_game_was_processing)
		_driving_clock = false


func _process(_delta: float) -> void:
	rendered_frames += 1
	var now: int = Time.get_ticks_msec()
	var frame_ms: int = now - _last_frame_ms
	_t = (now - _started_ms) / 1000.0
	if _shot_dir != "":
		_take_shots()
	var warmed_up: bool = rendered_frames > WARMUP_FRAMES if _sample_target > 0 else _t >= WARMUP_SECONDS
	if warmed_up and not _reported:
		sampled_frames += 1
		_frame_ms += frame_ms
		_draw_calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		_nodes += int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		_objects += int(Performance.get_monitor(Performance.OBJECT_COUNT))
	_last_frame_ms = now
	if _t >= _next_log:
		print("[stress] t=%.1fs frame=%.2fms draws=%d nodes=%d objects=%d armies=%d battles=%d" % [
			_t, float(frame_ms),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_COUNT)), Game.armies.size(), Game.engagements.size()])
		_next_log = floorf(_t) + 1.0
	var done: bool = sampled_frames >= _sample_target if _sample_target > 0 else _quit_after > 0.0 and _t >= _quit_after
	if done and not _reported:
		_reported = true
		_restore_clock()
		var n: float = maxf(sampled_frames, 1)
		print("[stress] summary frames=%d mean_frame=%.2fms mean_draws=%.1f mean_nodes=%.1f mean_objects=%.1f clock=%.2fs quality=%s" %
			[sampled_frames, _frame_ms / n, _draw_calls / n, _nodes / n, _objects / n, Game.clock,
			Settings.GRAPHICS_LABELS[Settings.graphics_quality]])
		if not OS.has_feature("web"):
			get_tree().quit()
	if _driving_clock and not Game.paused:
		Game.step(BENCHMARK_STEP * Game.speed)


func _look_at_map() -> void:
	var rig: Node3D = get_parent().get_node("CameraRig")
	rig.set("yaw_deg", 0.0)
	rig.set("pitch_deg", 55.0)
	rig.set("distance", 260.0)
	rig.call("focus", Vector3(0, 0, 12))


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

class_name Soundscape
extends Node3D
## Issue #177: positional ambient loops around the camera. Every few frames
## the map's emitters are listed (town bustle scaled by population, forge
## clangs at a Blacksmith / Military, market chatter at a Market and the
## Exchange, wind on hill nodes, the river at fords and bridges, a distant
## rumble at each battle the player can see, birds by day and crickets at
## night), the loudest emitter of each kind near the camera is kept, and the
## top few play on a small pool of AudioStreamPlayer3D voices (3 / 5 / 8 by
## graphics preset). Loops are short procedural bakes (SynthBake) made on
## first use. Headless the mix is still computed (tests) but nothing plays.
## Tuning: data/audio.json "ambient".

## Kinds heard everywhere (no position: they follow the camera).
const BEDS: Array[String] = ["birds", "crickets"]

## The camera rig (position = ground focus, `distance` = zoom).
var camera_rig: Node3D
## Pool voices: AudioStreamPlayer3D, each with the kind it plays ("" free).
var voices: Array[AudioStreamPlayer3D] = []
var voice_kind: Array[String] = []
## Last mix: [{"kind", "pos", "gain"}], loudest first.
var mix: Array[Dictionary] = []
var enabled: bool = true
var _streams: Dictionary = {}
var _bake: SynthBake
var _baking: String = ""
var _timer: float = 0.0


static func cfg() -> Dictionary:
	return MusicDirector.cfg().get("ambient", {}) as Dictionary


static func kind_cfg(kind: String) -> Dictionary:
	return (cfg().get("kinds", {}) as Dictionary).get(kind, {}) as Dictionary


## Voices for the current graphics preset.
static func pool_size(quality: int = -1) -> int:
	var q: int = Settings.graphics_quality if quality < 0 else quality
	var pool: Array = cfg().get("pool", [3, 5, 8])
	return int(pool[clampi(q, 0, pool.size() - 1)])


func _ready() -> void:
	name = "Soundscape"
	enabled = DisplayServer.get_name() != "headless"
	_resize_pool()
	Settings.changed.connect(_resize_pool)


func _exit_tree() -> void:
	if Settings.changed.is_connected(_resize_pool):
		Settings.changed.disconnect(_resize_pool)


func _resize_pool() -> void:
	var want: int = pool_size()
	while voices.size() > want:
		var v: AudioStreamPlayer3D = voices.pop_back()
		voice_kind.pop_back()
		v.queue_free()
	while voices.size() < want:
		var v := AudioStreamPlayer3D.new()
		v.name = "Voice%d" % voices.size()
		v.bus = Settings.AMBIENCE_BUS
		v.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		v.volume_db = -80.0
		v.max_polyphony = 1
		add_child(v)
		voices.append(v)
		voice_kind.append("")


## Every ambient source on the map with its base gain. `night` 0 = noon,
## 1 = midnight (DayNight.night_amount).
static func emitters(game: Node, night: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if game == null or game.roads == null:
		return out
	var bustle: Dictionary = kind_cfg("bustle")
	for id: String in game.town_order:
		var t: Town = game.town(id)
		var p: Vector3 = game.roads.position_of(id)
		var g: float = minf(float(bustle.get("gain", 0.3)) + float(bustle.get("per_pop", 0.02)) * t.population,
			float(bustle.get("max", 0.6))) * lerpf(1.0, 0.45, night)
		out.append({"kind": "bustle", "pos": p, "gain": g})
		if t.level("blacksmith") > 0 or t.level("military") > 0:
			out.append({"kind": "forge", "pos": p, "gain": float(kind_cfg("forge").get("gain", 0.3)) * lerpf(1.0, 0.3, night)})
		if t.level("market") > 0:
			out.append({"kind": "market", "pos": p, "gain": float(kind_cfg("market").get("gain", 0.28)) * lerpf(1.0, 0.2, night)})
	for id: String in game.roads.nodes:
		var kind: String = String(game.roads.nodes[id]["kind"])
		if kind == "exchange":
			out.append({"kind": "market", "pos": game.roads.position_of(id), "gain": float(kind_cfg("market").get("gain", 0.28))})
		match Terrain.of_node(id, game.roads):
			"hill":
				out.append({"kind": "wind", "pos": game.roads.position_of(id), "gain": float(kind_cfg("wind").get("gain", 0.3))})
			"ford", "bridge":
				out.append({"kind": "river", "pos": game.roads.position_of(id), "gain": float(kind_cfg("river").get("gain", 0.3))})
	for e: Engagement in game.engagements:
		if game.engagement_visible(e, game.PLAYER_TOWN):
			out.append({"kind": "battle", "pos": e.center, "gain": float(kind_cfg("battle").get("gain", 0.6))})
	return out


## Day / night beds at the camera.
static func beds(focus: Vector3, night: float) -> Array[Dictionary]:
	return [
		{"kind": "birds", "pos": focus, "gain": float(kind_cfg("birds").get("gain", 0.2)) * clampf(1.0 - night * 1.6, 0.0, 1.0)},
		{"kind": "crickets", "pos": focus, "gain": float(kind_cfg("crickets").get("gain", 0.2)) * clampf(night * 1.6 - 0.6, 0.0, 1.0)},
	]


## Loudness of one emitter heard from the camera focus: linear falloff over
## the kind's radius, quieter when zoomed far out.
static func heard(e: Dictionary, focus: Vector3, zoom: float) -> float:
	var radius: float = float(kind_cfg(String(e["kind"])).get("radius", cfg().get("hear_radius", 70.0)))
	var p: Vector3 = e["pos"]
	var d: float = Vector2(p.x - focus.x, p.z - focus.z).length()
	var fall: float = clampf(1.0 - d / maxf(radius, 1.0), 0.0, 1.0)
	var far: float = float(cfg().get("zoom_far", 230.0))
	var zoom_gain: float = lerpf(1.0, float(cfg().get("zoom_gain_far", 0.35)), clampf((zoom - 40.0) / maxf(far - 40.0, 1.0), 0.0, 1.0))
	return float(e["gain"]) * fall * fall * zoom_gain


## The loudest emitter per kind, loudest first, at most `cap`, silent ones dropped.
static func pick(list: Array[Dictionary], focus: Vector3, zoom: float, cap: int) -> Array[Dictionary]:
	var best: Dictionary = {}
	for e: Dictionary in list:
		var g: float = heard(e, focus, zoom)
		if g <= 0.005:
			continue
		var k: String = String(e["kind"])
		if not best.has(k) or g > float(best[k]["gain"]):
			best[k] = {"kind": k, "pos": e["pos"], "gain": g}
	var out: Array[Dictionary] = []
	for k: String in best:
		out.append(best[k])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["gain"]) > float(b["gain"]))
	if out.size() > cap:
		out.resize(cap)
	return out


## Recomputes the mix for a camera focus / zoom and assigns voices.
func refresh(focus: Vector3, zoom: float, night: float) -> void:
	var list: Array[Dictionary] = emitters(Game, night)
	list.append_array(beds(focus, night))
	mix = pick(list, focus, zoom, voices.size())
	var wanted: Dictionary = {}
	for m: Dictionary in mix:
		wanted[m["kind"]] = m
	# Free voices whose kind left the mix; keep the rest so loops don't restart.
	for i: int in voices.size():
		if voice_kind[i] != "" and not wanted.has(voice_kind[i]):
			voice_kind[i] = ""
	for m: Dictionary in mix:
		var k: String = m["kind"]
		var slot: int = voice_kind.find(k)
		if slot < 0:
			slot = voice_kind.find("")
			if slot < 0:
				continue
			voice_kind[slot] = k
			var v: AudioStreamPlayer3D = voices[slot]
			v.stop()
			v.stream = _streams.get(k, null)
			v.volume_db = -60.0
		var p: Vector3 = m["pos"]
		voices[slot].position = Vector3(p.x, 2.0, p.z) if not BEDS.has(k) else Vector3(focus.x, 2.0, focus.z)
		voices[slot].set_meta("target", float(m["gain"]))


func _process(delta: float) -> void:
	if camera_rig == null:
		return
	_timer += delta
	if _timer >= float(cfg().get("update_every_s", 0.25)):
		_timer = 0.0
		refresh(camera_rig.position, float(camera_rig.get("distance")), DayNight.night_amount(Game.clock))
	if not enabled:
		return
	_bake_next()
	var fade: float = float(cfg().get("fade_per_s", 1.5)) * delta
	for i: int in voices.size():
		var v: AudioStreamPlayer3D = voices[i]
		var target: float = float(v.get_meta("target", 0.0)) if voice_kind[i] != "" else 0.0
		var cur: float = db_to_linear(v.volume_db)
		cur = move_toward(cur, target, fade)
		v.volume_db = linear_to_db(maxf(cur, 0.0001))
		if v.stream == null and voice_kind[i] != "":
			v.stream = _streams.get(voice_kind[i], null)
		if v.stream != null and not v.playing and voice_kind[i] != "":
			v.play(randf() * 2.0)
		elif v.playing and voice_kind[i] == "" and cur <= 0.001:
			v.stop()


## Bakes the loop of the loudest kind still missing, a slice per frame.
func _bake_next() -> void:
	if _bake == null:
		for m: Dictionary in mix:
			if not _streams.has(m["kind"]):
				_baking = m["kind"]
				_bake = compose(_baking)
				break
		if _bake == null:
			return
	if _bake.step(int(MusicDirector.num("bake_samples_per_frame", 3000))):
		_streams[_baking] = _bake.to_stream()
		_bake = null


## One ambient loop (data/audio.json "ambient.loop_s" seconds).
static func compose(kind: String, seconds: float = -1.0) -> SynthBake:
	var length: float = float(cfg().get("loop_s", 4.0)) if seconds <= 0.0 else seconds
	var bake := SynthBake.new(length, int(cfg().get("rate", 11025)), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind) & 0xffff
	match kind:
		"bustle":
			bake.add({"t": 0.0, "d": length, "k": "noise", "lp": 0.05, "g": 0.5, "sw": 1.0 / length})
			for i: int in int(length * 3.0):
				bake.add({"t": rng.randf() * length, "d": rng.randf_range(0.15, 0.4), "k": "noise", "lp": 0.25,
					"hp": 0.08, "g": rng.randf_range(0.12, 0.25)})
		"forge":
			for i: int in int(length / 0.9):
				bake.add({"t": i * 0.9 + rng.randf() * 0.1, "d": 0.6, "k": "clang", "f": rng.randf_range(820.0, 960.0), "g": 0.35})
		"market":
			for i: int in int(length * 6.0):
				bake.add({"t": rng.randf() * length, "d": rng.randf_range(0.08, 0.22), "k": "noise", "lp": 0.45,
					"hp": 0.15, "g": rng.randf_range(0.15, 0.3)})
			bake.add({"t": 0.0, "d": length, "k": "noise", "lp": 0.1, "g": 0.25})
		"wind":
			bake.add({"t": 0.0, "d": length, "k": "noise", "lp": 0.03, "g": 0.9, "sw": 1.0 / length})
			bake.add({"t": length * 0.3, "d": length * 0.5, "k": "noise", "lp": 0.12, "hp": 0.05, "g": 0.2})
		"river":
			bake.add({"t": 0.0, "d": length, "k": "noise", "lp": 0.35, "hp": 0.2, "g": 0.55, "sw": 2.0 / length})
			for i: int in int(length * 4.0):
				bake.add({"t": rng.randf() * length, "d": 0.05, "k": "chirp", "f": rng.randf_range(700.0, 1100.0),
					"f2": rng.randf_range(1200.0, 1700.0), "g": 0.05})
		"battle":
			bake.add({"t": 0.0, "d": length, "k": "noise", "lp": 0.02, "g": 1.1, "sw": 1.5 / length})
			for i: int in int(length * 1.5):
				bake.add({"t": rng.randf() * length, "d": 0.5, "k": "kick", "f": rng.randf_range(60.0, 90.0), "g": 0.3})
			for i: int in int(length * 2.0):
				bake.add({"t": rng.randf() * length, "d": 0.3, "k": "clang", "f": rng.randf_range(600.0, 900.0), "g": 0.05})
		"birds":
			for i: int in int(length * 1.2):
				var t: float = rng.randf() * length
				var f: float = rng.randf_range(2200.0, 3600.0)
				for j: int in rng.randi_range(2, 4):
					bake.add({"t": t + j * 0.11, "d": 0.08, "k": "chirp", "f": f, "f2": f * rng.randf_range(1.1, 1.4), "g": 0.18})
		"crickets":
			bake.add({"t": 0.0, "d": length, "k": "pulse", "f": 4100.0, "rate": 15.0, "g": 0.12})
			bake.add({"t": length * 0.37, "d": length * 0.5, "k": "pulse", "f": 4500.0, "rate": 11.0, "g": 0.08})
	return bake

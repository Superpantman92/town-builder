extends Node
## `Music` autoload (issue #177): a layered, procedural soundtrack generated
## in code like Sfx, no audio assets. Four synced loops of one length (calm
## build theme, its winter variation, a tension layer and battle drums) play
## together on the Music bus; MusicDirector picks the mood from the match and
## this node crossfades the layer volumes. Victory / defeat stingers play when
## the match ends. Loops are baked a few thousand samples per frame so a web
## frame never stalls; nothing is baked or played headless. Mute and the
## Music volume slider act on the Music bus (Settings).

const BUS := &"Music"

var director := MusicDirector.new()
## layer id -> AudioStreamPlayer (all started together so they stay in sync).
var players: Dictionary = {}
## Current linear layer volumes (crossfaded toward director.layer_targets()).
var volumes: Dictionary = {}
var stinger_player: AudioStreamPlayer
var victory_stream: AudioStream
var defeat_stream: AudioStream
## Stingers played, for tests.
var stingers: int = 0
var last_stinger: String = ""
## Layers waiting to bake, in order (calm first so music starts quickly).
var _queue: Array[String] = []
var _bake: SynthBake
var _baking: String = ""
var _streams: Dictionary = {}
var _state_timer: float = 0.0
var _started: bool = false
## Off when headless (tests drive the director directly).
var enabled: bool = true


func _ready() -> void:
	enabled = DisplayServer.get_name() != "headless"
	for l: String in MusicDirector.LAYERS:
		volumes[l] = 0.0
		var p := AudioStreamPlayer.new()
		p.name = "Layer_" + l
		p.bus = BUS
		p.volume_db = -80.0
		add_child(p)
		players[l] = p
	stinger_player = AudioStreamPlayer.new()
	stinger_player.name = "Stinger"
	stinger_player.bus = BUS
	add_child(stinger_player)
	_queue = ["calm", "battle", "tension", "winter"]
	# Licensed tracks present: crossfade whole tracks instead of layering.
	director.exclusive = uses_licensed_tracks()
	Game.match_started.connect(_on_match_started)
	Game.match_ended.connect(_on_match_ended)


func _on_match_started() -> void:
	director.reset()
	stinger_player.stop()


func _on_match_ended(won: bool) -> void:
	play_stinger(won)


## Plays the victory or defeat stinger (the loops fade out under it).
func play_stinger(won: bool) -> void:
	stingers += 1
	last_stinger = "victory" if won else "defeat"
	director.update({"over": true, "won": won}, 0.0)
	if not enabled:
		return
	if victory_stream == null:
		victory_stream = track_stream("victory")
		defeat_stream = track_stream("defeat")
		if victory_stream == null:
			victory_stream = compose_stinger(true).finish().to_stream()
		if defeat_stream == null:
			defeat_stream = compose_stinger(false).finish().to_stream()
	stinger_player.stream = victory_stream if won else defeat_stream
	stinger_player.volume_db = linear_to_db(MusicDirector.num("stinger_gain", 0.75))
	stinger_player.play()


func _process(delta: float) -> void:
	_state_timer += delta
	if _state_timer >= 0.5:
		var in_match: bool = Game.has_view
		var state: Dictionary = MusicDirector.read_state(Game) if in_match else {}
		director.update(state, _state_timer)
		_state_timer = 0.0
	if not enabled:
		return
	_bake_step()
	volumes = MusicDirector.crossfade(volumes, director.layer_targets(), delta,
		MusicDirector.num("crossfade_s", 3.0))
	for l: String in players:
		var p: AudioStreamPlayer = players[l]
		p.volume_db = linear_to_db(maxf(float(volumes[l]), 0.0001))


func _bake_step() -> void:
	if _bake == null:
		if _queue.is_empty():
			return
		_baking = _queue.pop_front()
		var file_stream: AudioStream = track_stream(_baking)
		if file_stream != null:
			# A licensed track sits in its slot: use it instead of baking.
			_streams[_baking] = file_stream
			(players[_baking] as AudioStreamPlayer).stream = file_stream
			_start_ready_layers()
			return
		_bake = compose(_baking)
	if _bake.step(int(MusicDirector.num("bake_samples_per_frame", 3000))):
		_streams[_baking] = _bake.to_stream()
		(players[_baking] as AudioStreamPlayer).stream = _streams[_baking]
		_bake = null
		_start_ready_layers()


## Starts newly baked layers at the playhead of the first one so every loop
## stays on the same beat.
func _start_ready_layers() -> void:
	var lead: AudioStreamPlayer = players["calm"]
	# Licensed tracks differ in length, so they start from the top; the
	# procedural loops share one length and stay on the beat.
	var at: float = lead.get_playback_position() if lead.playing and not director.exclusive else 0.0
	for l: String in players:
		var p: AudioStreamPlayer = players[l]
		if p.stream != null and not p.playing:
			p.play(at)
	_started = true


## Path of the drop-in track for `slot` (calm / winter / tension / battle /
## victory / defeat), from data/audio.json "music_files" (lumbria_music/ names
## from the Artlist brief), or "" when the slot is unknown.
static func track_path(slot: String) -> String:
	var files: Dictionary = MusicDirector.cfg().get("music_files", {}) as Dictionary
	if not files.has(slot):
		return ""
	return String(files.get("dir", "res://assets/music/lumbria_music/")) + String(files[slot])


## The licensed track for `slot` when its file has been dropped in (looping
## for the music layers), else null so the procedural music plays.
static func track_stream(slot: String) -> AudioStream:
	var path: String = track_path(slot)
	if path == "" or not ResourceLoader.exists(path):
		return null
	var stream: AudioStream = load(path) as AudioStream
	if stream == null:
		return null
	if slot != "victory" and slot != "defeat":
		if "loop" in stream:
			stream.set("loop", true)
	return stream


## True when any music layer has a licensed track in its slot.
static func uses_licensed_tracks() -> bool:
	for l: String in MusicDirector.LAYERS:
		var path: String = track_path(l)
		if path != "" and ResourceLoader.exists(path):
			return true
	return false


## Seconds in one loop.
static func loop_seconds() -> float:
	var m: Dictionary = MusicDirector.music_cfg()
	return float(m.get("bars", 8)) * float(m.get("beats_per_bar", 4)) * 60.0 / float(m.get("bpm", 84))


## Frequency of scale degree `deg` (wraps by octaves) from the root.
static func degree_hz(deg: int, octave: int = 0) -> float:
	var m: Dictionary = MusicDirector.music_cfg()
	var scale: Array = m.get("scale", [0, 2, 3, 5, 7, 9, 10])
	var steps: int = 7
	var oct: int = octave + floori(float(deg) / steps)
	var semis: int = int(scale[posmod(deg, steps)]) + 12 * oct
	return float(m.get("root_hz", 146.83)) * pow(2.0, semis / 12.0)


## The note events of one layer as an unbaked SynthBake. `seconds` lets
## tests compose a short loop.
static func compose(layer: String, seconds: float = -1.0) -> SynthBake:
	var m: Dictionary = MusicDirector.music_cfg()
	var length: float = loop_seconds() if seconds <= 0.0 else seconds
	var bake := SynthBake.new(length, int(m.get("rate", 11025)), true)
	var beat: float = 60.0 / float(m.get("bpm", 84))
	var bpb: int = int(m.get("beats_per_bar", 4))
	var bar: float = beat * bpb
	var prog: Array = m.get("progression", [0, 5, 3, 4])
	var bars: int = maxi(1, int(length / bar))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(layer) & 0xffff
	for b: int in bars:
		var root: int = int(prog[b % prog.size()])
		var t0: float = b * bar
		match layer:
			"calm":
				for d: int in [0, 2, 4]:
					bake.add({"t": t0, "d": bar * 1.05, "k": "pad", "f": degree_hz(root + d, 0), "g": 0.09})
				bake.add({"t": t0, "d": beat * 1.8, "k": "bass", "f": degree_hz(root, -1), "g": 0.16})
				bake.add({"t": t0 + beat * 2.0, "d": beat * 1.8, "k": "bass", "f": degree_hz(root + 4, -1), "g": 0.12})
				# A lute-like arpeggio, 8th notes, with a few rests.
				var arp: Array[int] = [0, 2, 4, 7, 4, 2, 4, 5]
				for i: int in bpb * 2:
					if rng.randf() < 0.18:
						continue
					bake.add({"t": t0 + i * beat * 0.5, "d": beat * 1.2, "k": "pluck",
						"f": degree_hz(root + arp[(i + b) % arp.size()], 1), "g": 0.08})
			"winter":
				for d: int in [0, 4]:
					bake.add({"t": t0, "d": bar * 1.05, "k": "pad", "f": degree_hz(root + d, 1), "g": 0.07})
				bake.add({"t": t0, "d": bar, "k": "bass", "f": degree_hz(root, -1), "g": 0.1})
				for i: int in bpb:
					if rng.randf() < 0.45:
						continue
					bake.add({"t": t0 + i * beat + beat * 0.5 * float(rng.randi() % 2), "d": 1.6, "k": "bell",
						"f": degree_hz(root + [0, 2, 4, 6][rng.randi() % 4], 2), "g": 0.06})
			"tension":
				bake.add({"t": t0, "d": bar * 1.02, "k": "pad", "f": degree_hz(0, -1), "g": 0.1})
				bake.add({"t": t0, "d": bar * 1.02, "k": "pad", "f": degree_hz(1, -1), "g": 0.04})
				for i: int in bpb * 2:
					bake.add({"t": t0 + i * beat * 0.5, "d": beat * 0.42, "k": "bass",
						"f": degree_hz(0 if i % 4 != 3 else 1, -1), "g": 0.13 if i % 2 == 0 else 0.08})
				bake.add({"t": t0, "d": 0.6, "k": "tom", "f": 90.0, "g": 0.22})
				bake.add({"t": t0 + beat * 2.0, "d": 0.6, "k": "tom", "f": 90.0, "g": 0.16})
			"battle":
				for i: int in bpb:
					bake.add({"t": t0 + i * beat, "d": 0.4, "k": "kick", "f": 120.0, "g": 0.42 if i % 2 == 0 else 0.3})
					if i % 2 == 1:
						bake.add({"t": t0 + i * beat, "d": 0.25, "k": "snare", "f": 200.0, "g": 0.2})
					bake.add({"t": t0 + i * beat + beat * 0.75, "d": 0.3, "k": "tom", "f": 150.0, "g": 0.12})
				if b % 4 == 3:
					for i: int in 6:
						bake.add({"t": t0 + beat * 2.5 + i * beat * 0.25, "d": 0.35, "k": "tom",
							"f": 180.0 - i * 15.0, "g": 0.2})
				bake.add({"t": t0, "d": beat * 1.5, "k": "brass", "f": degree_hz(root, 0), "g": 0.09})
				bake.add({"t": t0, "d": beat * 1.5, "k": "brass", "f": degree_hz(root + 4, 0), "g": 0.06})
				bake.add({"t": t0 + beat * 2.0, "d": beat * 1.8, "k": "brass", "f": degree_hz(root + 2, 0), "g": 0.07})
	return bake


## A one-shot fanfare (victory: rising major, defeat: falling minor).
static func compose_stinger(won: bool) -> SynthBake:
	var m: Dictionary = MusicDirector.music_cfg()
	var bake := SynthBake.new(4.0, int(m.get("rate", 11025)), false)
	var root: float = float(m.get("root_hz", 146.83))
	var semis: Array = [0, 4, 7, 12] if won else [7, 3, 0, -5]
	for i: int in semis.size():
		var f: float = root * pow(2.0, semis[i] / 12.0)
		bake.add({"t": i * 0.28, "d": 0.9, "k": "brass", "f": f * 2.0, "g": 0.16})
		bake.add({"t": i * 0.28, "d": 0.35, "k": "tom" if won else "kick", "f": 140.0, "g": 0.18})
	var chord: Array = [0, 4, 7] if won else [0, 3, 7]
	var base: float = root if won else root * 0.75
	for s: int in chord:
		bake.add({"t": 1.15, "d": 2.8, "k": "pad", "f": base * 2.0 * pow(2.0, s / 12.0), "g": 0.12})
	bake.add({"t": 1.15, "d": 2.6, "k": "bass", "f": base, "g": 0.2})
	return bake

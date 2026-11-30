extends Node
## Procedural UI sounds, with button feedback and cues for player outcomes.

var click_stream: AudioStreamWAV
var thunk_stream: AudioStreamWAV
var trade_stream: AudioStreamWAV
var coin_stream: AudioStreamWAV
var hover_stream: AudioStreamWAV
var confirm_stream: AudioStreamWAV
var error_stream: AudioStreamWAV
var build_placed_stream: AudioStreamWAV
var unit_trained_stream: AudioStreamWAV
var build_mode_on_stream: AudioStreamWAV
var build_mode_off_stream: AudioStreamWAV
var plot_pick_stream: AudioStreamWAV
## Minimap party launch (#150): a quiet two-note tick for other lords' raids,
## a low, long war horn when the player is the target.
var party_alert_stream: AudioStreamWAV
var party_horn_stream: AudioStreamWAV
var clash_stream: AudioStreamWAV
var arrow_volley_stream: AudioStreamWAV
var sling_whoosh_stream: AudioStreamWAV
var counter_stream: AudioStreamWAV
var shield_stream: AudioStreamWAV
var fall_stream: AudioStreamWAV
var commander_down_stream: AudioStreamWAV
var battle_win_stream: AudioStreamWAV
var battle_lose_stream: AudioStreamWAV
var construction_complete_stream: AudioStreamWAV
var construction_upgrade_stream: AudioStreamWAV
var _crowd_streams: Dictionary[bool, AudioStreamWAV] = {}
var _players: Dictionary[AudioStreamWAV, AudioStreamPlayer] = {}
var _impact_pitch: int = 0
## Counts, for tests.
var clicks: int = 0
var thunks: int = 0
var trades: int = 0
var coins: int = 0
var hovers: int = 0
var confirms: int = 0
var errors: int = 0
var builds_placed: int = 0
var units_trained: int = 0
var build_modes: int = 0
var plot_picks: int = 0
var party_alerts: int = 0
var party_horns: int = 0
var clashes: int = 0
var arrow_volleys: int = 0
var sling_whooshes: int = 0
var battle_wins: int = 0
var battle_losses: int = 0
var construction_completions: int = 0
var construction_upgrades: int = 0

var horn_stream: AudioStreamWAV
var capture_warning_stream: AudioStreamWAV
var raid_launch_stream: AudioStreamWAV
var capture_launch_stream: AudioStreamWAV
var horns: int = 0
var capture_warnings: int = 0
var raids_launched: int = 0
var captures_launched: int = 0


func _ready() -> void:
	click_stream = tone(1800.0, 0.035, 0.35, 60.0)
	thunk_stream = tone(140.0, 0.12, 0.6, 25.0)
	trade_stream = chord([880.0, 1318.5], 0.16, 0.28, 16.0)
	coin_stream = chord([1468.0, 2217.0, 3136.0], 0.13, 0.3, 33.0)
	hover_stream = tone(1046.5, 0.045, 0.12, 65.0)
	confirm_stream = chord([523.25, 659.25, 783.99], 0.14, 0.32, 22.0)
	error_stream = chord([196.0, 233.08], 0.15, 0.40, 19.0)
	build_placed_stream = chord([110.0, 330.0, 660.0], 0.10, 0.42, 36.0)
	unit_trained_stream = chord([392.0, 587.33, 784.0], 0.20, 0.38, 14.0)
	# Build mode: a rising open fifth in, a falling one out; a wooden tock
	# when a plot is picked.
	build_mode_on_stream = chord([293.66, 440.0, 587.33], 0.18, 0.30, 18.0)
	build_mode_off_stream = chord([440.0, 293.66], 0.14, 0.26, 24.0)
	plot_pick_stream = chord([220.0, 660.0], 0.08, 0.38, 40.0)
	party_alert_stream = chord([659.25, 987.77], 0.16, 0.16, 18.0)
	party_horn_stream = chord([110.0, 164.81, 220.0, 329.63], 0.9, 0.95, 2.6)
	clash_stream = _combat_burst(0.13, 1010.0, 830.0, 0.33, true)
	arrow_volley_stream = _combat_burst(0.20, 2750.0, 1280.0, 0.18, false)
	sling_whoosh_stream = _combat_burst(0.25, 440.0, 180.0, 0.26, false)
	counter_stream = _combat_burst(0.18, 1730.0, 1020.0, 0.30, true)
	shield_stream = _combat_burst(0.16, 530.0, 235.0, 0.30, true)
	fall_stream = _combat_burst(0.15, 150.0, 70.0, 0.28, false)
	commander_down_stream = _make_horn(98.0, 0.52)
	battle_win_stream = _battle_sting([392.0, 523.25, 659.25, 783.99])
	battle_lose_stream = _battle_sting([349.23, 293.66, 233.08, 174.61])
	construction_complete_stream = chord([98.0, 147.0, 392.0], 0.24, 0.45, 19.0)
	construction_upgrade_stream = chord([196.0, 392.0, 587.33, 1174.66], 0.39, 0.37, 10.0)
	horn_stream = _make_horn()
	capture_warning_stream = chord([146.83, 220.0], 0.30, 0.24, 10.0)
	raid_launch_stream = chord([329.63, 493.88], 0.18, 0.18, 22.0)
	capture_launch_stream = chord([392.0, 493.88, 587.33], 0.21, 0.20, 18.0)
	# Independent voices let a mechanical click and an outcome cue overlap.
	for stream: AudioStreamWAV in [click_stream, thunk_stream, trade_stream, coin_stream, hover_stream,
			confirm_stream, error_stream, build_placed_stream, unit_trained_stream,
			build_mode_on_stream, build_mode_off_stream, plot_pick_stream,
			party_alert_stream, party_horn_stream,
			clash_stream, arrow_volley_stream, sling_whoosh_stream, battle_win_stream, battle_lose_stream,
			counter_stream, shield_stream, fall_stream, commander_down_stream,
			construction_complete_stream, construction_upgrade_stream,
			horn_stream, capture_warning_stream, raid_launch_stream, capture_launch_stream]:
		var player := AudioStreamPlayer.new()
		player.bus = Settings.SFX_BUS
		player.stream = stream
		add_child(player)
		_players[stream] = player
	get_tree().node_added.connect(_on_node_added)
	Game.build_started.connect(func(town_id: String, _target: String) -> void:
		if _player_owns(town_id):
			build_placed())
	Game.build_finished.connect(_on_job_finished)
	Game.research_finished.connect(_on_job_finished)
	Game.training_finished.connect(func(town_id: String, _unit: String, _count: int) -> void:
		if _player_owns(town_id):
			unit_trained())
	Game.trade_completed.connect(_on_trade_completed)


## A short decaying sine (16-bit mono, 22.05 kHz).
static func tone(freq: float, seconds: float, gain: float, decay: float) -> AudioStreamWAV:
	return chord([freq], seconds, gain, decay)


## A soft chord of decaying sines (16-bit mono, 22.05 kHz), e.g. the trade
## chime's A5 + E6 fifth.
static func chord(freqs: Array[float], seconds: float, gain: float, decay: float) -> AudioStreamWAV:
	var rate: int = 22050
	var n: int = int(rate * seconds)
	var data := PackedByteArray()
	data.resize(n * 2)
	var amp: float = gain / maxf(float(freqs.size()), 1.0)
	for i: int in n:
		var t: float = float(i) / rate
		var v: float = 0.0
		for f: float in freqs:
			v += sin(TAU * f * t)
		v = v * amp * exp(-t * decay)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


func click() -> void:
	clicks += 1
	_play(click_stream)


func thunk() -> void:
	thunks += 1
	_play(thunk_stream)


func trade() -> void:
	trades += 1
	_play(trade_stream)


func coin() -> void:
	coins += 1
	_play(coin_stream)


func hover() -> void:
	hovers += 1
	_play(hover_stream)


func confirm() -> void:
	confirms += 1
	_play(confirm_stream)


func error() -> void:
	errors += 1
	_play(error_stream)


func build_placed() -> void:
	builds_placed += 1
	_play(build_placed_stream)


func unit_trained() -> void:
	units_trained += 1
	_play(unit_trained_stream)


func build_mode(on: bool) -> void:
	build_modes += 1
	_play(build_mode_on_stream if on else build_mode_off_stream)


func plot_pick() -> void:
	plot_picks += 1
	_play(plot_pick_stream)


## A raid / capture party launched (minimap alert): the horn when the player
## is the target, else the quieter cue.
func party_alert(about_player: bool) -> void:
	if about_player:
		party_horns += 1
		_play(party_horn_stream)
	else:
		party_alerts += 1
		_play(party_alert_stream)


func clash() -> void:
	clashes += 1
	_play(clash_stream)


func arrow_volley() -> void:
	arrow_volleys += 1
	_play(arrow_volley_stream)


func sling_whoosh() -> void:
	sling_whooshes += 1
	_play(sling_whoosh_stream)


func combat_impact(stream: AudioStreamWAV) -> void:
	const PITCHES: Array[float] = [1.0, 0.94, 1.06]
	_players[stream].pitch_scale = PITCHES[_impact_pitch]
	_impact_pitch = (_impact_pitch + 1) % PITCHES.size()
	_play(stream)


func battle_win() -> void:
	battle_wins += 1
	_play(battle_win_stream)


func battle_lose() -> void:
	battle_losses += 1
	_play(battle_lose_stream)


static func _combat_burst(seconds: float, start_hz: float, end_hz: float,
		gain: float, metallic: bool) -> AudioStreamWAV:
	const RATE := 22050.0
	var frames: int = int(seconds * RATE)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = int(RATE)
	var samples := PackedByteArray()
	samples.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 149
	var phase: float = 0.0
	var air: float = 0.0
	for i: int in frames:
		var k: float = float(i) / frames
		phase += TAU * lerpf(start_hz, end_hz, k) / RATE
		air = lerpf(air, rng.randf_range(-1.0, 1.0), 0.70 if start_hz > 800.0 else 0.16)
		var sample: float
		if metallic:
			var ring: float = sin(phase) + 0.45 * sin(phase * 2.67) + 0.25 * sin(phase * 4.18)
			sample = (0.48 * ring + 0.52 * air) * minf(k * 60.0, 1.0) * exp(-k * 6.5)
		else:
			sample = (0.35 * sin(phase) + 0.65 * air) * sin(PI * k) * (1.0 - k)
		samples.encode_s16(i * 2, int(sample * gain * 32767.0))
	stream.data = samples
	return stream


static func _battle_sting(notes: Array[float]) -> AudioStreamWAV:
	const RATE := 22050.0
	const SPACING := 0.115
	var frames: int = int((SPACING * (notes.size() - 1) + 0.44) * RATE)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = int(RATE)
	var samples := PackedByteArray()
	samples.resize(frames * 2)
	for i: int in frames:
		var t: float = float(i) / RATE
		var sample: float = 0.0
		for n: int in notes.size():
			var age: float = t - SPACING * n
			if age >= 0.0:
				var phase: float = TAU * notes[n] * age
				var envelope: float = minf(age * 55.0, 1.0) * exp(-age * 9.5)
				sample += (sin(phase) + 0.25 * sin(phase * 2.0)) * envelope * 0.14
		var tail: float = minf(float(frames - i) / (0.06 * RATE), 1.0)
		samples.encode_s16(i * 2, int(sample * tail * 32767.0))
	stream.data = samples
	return stream


func construction_finished(upgraded: bool) -> void:
	if upgraded:
		construction_upgrades += 1
		_play(construction_upgrade_stream)
	else:
		construction_completions += 1
		_play(construction_complete_stream)


## A short, layered crowd reaction cached on first use.
func crowd(cheer: bool) -> void:
	if DisplayServer.get_name() == "headless" or AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")):
		return
	if not _crowd_streams.has(cheer):
		var stream: AudioStreamWAV = _make_crowd(cheer)
		var player := AudioStreamPlayer.new()
		player.bus = Settings.SFX_BUS
		player.stream = stream
		add_child(player)
		_players[stream] = player
		_crowd_streams[cheer] = stream
	_play(_crowd_streams[cheer])


static func _make_crowd(cheer: bool) -> AudioStreamWAV:
	const RATE := 22050
	const VOICES := 8
	var frames: int = int(1.65 * RATE)
	var samples := PackedByteArray()
	samples.resize(frames * 2)
	var mix := PackedFloat32Array()
	mix.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = 691 if cheer else 725
	for voice: int in VOICES:
		var from: int = rng.randi_range(0, RATE / 2)
		var length: int = rng.randi_range(RATE / 3, RATE)
		var pitch: float = rng.randf_range(142.0, 285.0) if cheer else rng.randf_range(84.0, 176.0)
		var phase: float = 0.0
		for i: int in length:
			var t: float = float(i) / length
			var envelope: float = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.38, 1.0, t))
			phase += TAU * pitch * (1.0 + (0.34 if cheer else -0.25) * t + 0.08 * sin(TAU * t)) / RATE
			var vowel: float = 0.32 * sin(phase) + 0.25 * sin(phase * 2.0) + 0.26 * sin(phase * 3.0) + 0.17 * sin(phase * 5.0)
			var chant: float = 1.0 if cheer else 0.65 + 0.35 * sin(TAU * t * 2.0 + voice)
			mix[from + i] += envelope * (vowel * chant + rng.randf_range(-0.24, 0.24))
	for i: int in frames:
		samples.encode_s16(i * 2, roundi(clampf(mix[i] * 0.13, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = samples
	return stream


func _play(stream: AudioStreamWAV) -> void:
	if AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")) or DisplayServer.get_name() == "headless":
		return
	_players[stream].play()


func _player_owns(town_id: String) -> bool:
	var town: Town = Game.town(town_id)
	return town != null and town.owner == Game.PLAYER_TOWN


func _on_job_finished(town_id: String, _target: String, _level: int) -> void:
	if _player_owns(town_id):
		confirm()


func _on_trade_completed(_offer_id: int, seller_town_id: String, taker_town_id: String,
		_seller_bonus: int, _taker_bonus: int) -> void:
	var player: Town = Game.player_town()
	if player != null and (seller_town_id == player.id or taker_town_id == player.id):
		trade()


func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("sfx"):
		var b := n as BaseButton
		b.set_meta("sfx", true)
		UiJuice.bind(b)


func horn() -> void:
	horns += 1
	_play(horn_stream)


func capture_warning() -> void:
	capture_warnings += 1
	_play(capture_warning_stream)


func raid_launch() -> void:
	raids_launched += 1
	_play(raid_launch_stream)


func capture_launch() -> void:
	captures_launched += 1
	_play(capture_launch_stream)


static func _make_horn(root_hz: float = 146.83, seconds: float = 0.9) -> AudioStreamWAV:
	# Harmonics with a breath-like attack and release.
	var stream: AudioStreamWAV = chord([root_hz, root_hz * 2.0, root_hz * 3.0, root_hz * 4.0], seconds, 0.70, 1.0)
	var samples: PackedByteArray = stream.data
	for i: int in samples.size() / 2:
		var t: float = float(i) / stream.mix_rate
		var envelope: float = minf(t / 0.09, clampf((seconds - t) / 0.3, 0.0, 1.0))
		samples.encode_s16(i * 2, roundi(samples.decode_s16(i * 2) * envelope))
	stream.data = samples
	return stream

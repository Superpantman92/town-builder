extends Node
## Procedural UI sounds, with button feedback and cues for player outcomes.

var click_stream: AudioStreamWAV
var thunk_stream: AudioStreamWAV
var trade_stream: AudioStreamWAV
var hover_stream: AudioStreamWAV
var confirm_stream: AudioStreamWAV
var error_stream: AudioStreamWAV
var build_placed_stream: AudioStreamWAV
var unit_trained_stream: AudioStreamWAV
var build_mode_on_stream: AudioStreamWAV
var build_mode_off_stream: AudioStreamWAV
var plot_pick_stream: AudioStreamWAV
var _players: Dictionary[AudioStreamWAV, AudioStreamPlayer] = {}
## Counts, for tests.
var clicks: int = 0
var thunks: int = 0
var trades: int = 0
var hovers: int = 0
var confirms: int = 0
var errors: int = 0
var builds_placed: int = 0
var units_trained: int = 0
var build_modes: int = 0
var plot_picks: int = 0


func _ready() -> void:
	click_stream = tone(1800.0, 0.035, 0.35, 60.0)
	thunk_stream = tone(140.0, 0.12, 0.6, 25.0)
	trade_stream = chord([880.0, 1318.5], 0.16, 0.28, 16.0)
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
	# Independent voices let a mechanical click and an outcome cue overlap.
	for stream: AudioStreamWAV in [click_stream, thunk_stream, trade_stream, hover_stream,
			confirm_stream, error_stream, build_placed_stream, unit_trained_stream,
			build_mode_on_stream, build_mode_off_stream, plot_pick_stream]:
		var player := AudioStreamPlayer.new()
		player.bus = &"Master"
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
	Game.trade_lot_taken.connect(_on_trade_lot_taken)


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


func _on_trade_lot_taken(offer: Dictionary, buyer_owner: String, _give: String,
		_give_amount: float, _want: String, _want_amount: float) -> void:
	if buyer_owner == Game.PLAYER_TOWN or String(offer["owner"]) == Game.PLAYER_TOWN:
		trade()


func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("sfx"):
		var b := n as BaseButton
		b.set_meta("sfx", true)
		b.pressed.connect(click)
		b.mouse_entered.connect(func() -> void:
			if not b.disabled:
				hover())
		b.gui_input.connect(func(e: InputEvent) -> void:
			if b.disabled and e is InputEventMouseButton and (e as InputEventMouseButton).pressed \
					and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				thunk())

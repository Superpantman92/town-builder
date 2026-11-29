extends Node
## `Sfx` autoload: procedural UI sounds (no external assets). A soft click
## on every button press and a dull thunk when a disabled button is clicked
## (C4). Hooks every BaseButton that enters the tree.

var click_stream: AudioStreamWAV
var thunk_stream: AudioStreamWAV
## Pleasant two-note chime when a trade-board lot is taken.
var trade_stream: AudioStreamWAV
var _player: AudioStreamPlayer
## Counts, for tests.
var clicks: int = 0
var thunks: int = 0
var trades: int = 0


func _ready() -> void:
	click_stream = tone(1800.0, 0.035, 0.35, 60.0)
	thunk_stream = tone(140.0, 0.12, 0.6, 25.0)
	trade_stream = chord([880.0, 1318.5], 0.16, 0.28, 16.0)
	_player = AudioStreamPlayer.new()
	_player.max_polyphony = 4
	add_child(_player)
	get_tree().node_added.connect(_on_node_added)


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


func _play(s: AudioStream) -> void:
	if _player == null or DisplayServer.get_name() == "headless":
		return
	_player.stream = s
	_player.play()


func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("sfx"):
		var b := n as BaseButton
		b.set_meta("sfx", true)
		b.pressed.connect(click)
		b.gui_input.connect(func(e: InputEvent) -> void:
			if b.disabled and e is InputEventMouseButton and (e as InputEventMouseButton).pressed \
					and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				thunk())

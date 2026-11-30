class_name SynthBake
extends RefCounted
## Issue #177: an incremental, loop-safe procedural audio renderer. A bake is
## a list of note events rendered into one mono float buffer a little at a
## time (step() takes a sample budget, so a web frame never stalls), then
## turned into a looping 16-bit AudioStreamWAV. Notes that run past the end
## wrap to the start, so loops have no seam. Used by the Music autoload
## (layers, stingers) and the Soundscape (ambient loops).
##
## Event: {"t": start s, "d": length s, "k": kind, "f": Hz, "g": gain, ...}
## Kinds: pad, pluck, bell, bass, brass, kick, snare, tom, noise (one-pole
## low-pass "lp" 0-1, optional band "hp" 0-1, swell "sw" Hz), chirp (f -> "f2"),
## pulse (sine gated at "rate" Hz), clang (metal partials).

var rate: int = 11025
var frames: int = 0
var loop: bool = true
var buf: PackedFloat32Array = PackedFloat32Array()
var events: Array[Dictionary] = []
var seed_value: int = 177
## Index of the event being rendered and the sample inside it.
var _event: int = 0
var _sample: int = 0
var _lp: float = 0.0
var _lp2: float = 0.0
var _rng := RandomNumberGenerator.new()


func _init(p_seconds: float = 1.0, p_rate: int = 11025, p_loop: bool = true) -> void:
	rate = p_rate
	loop = p_loop
	frames = maxi(1, int(p_seconds * rate))
	buf.resize(frames)
	buf.fill(0.0)
	_rng.seed = seed_value


func add(e: Dictionary) -> void:
	events.append(e)


func done() -> bool:
	return _event >= events.size()


## Total sample evaluations the whole bake needs (for progress / tests).
func cost() -> int:
	var n: int = 0
	for e: Dictionary in events:
		n += int(float(e.get("d", 0.1)) * rate)
	return n


## Renders up to `budget` samples of events. True when the bake is finished.
func step(budget: int) -> bool:
	while budget > 0 and _event < events.size():
		var e: Dictionary = events[_event]
		var n: int = maxi(1, int(float(e.get("d", 0.1)) * rate))
		var start: int = int(float(e.get("t", 0.0)) * rate)
		var upto: int = mini(n, _sample + budget)
		if _sample == 0:
			_lp = 0.0
			_lp2 = 0.0
		_render(e, start, n, _sample, upto)
		budget -= upto - _sample
		_sample = upto
		if _sample >= n:
			_event += 1
			_sample = 0
	return done()


## Renders everything now (tests, short stingers).
func finish() -> SynthBake:
	while not step(1 << 20):
		pass
	return self


func _render(e: Dictionary, start: int, n: int, from: int, upto: int) -> void:
	var kind: String = String(e.get("k", "pad"))
	var f: float = float(e.get("f", 220.0))
	var g: float = float(e.get("g", 0.2))
	var inv: float = 1.0 / rate
	var w: float = TAU * f * inv
	var dur: float = n * inv
	var lp: float = float(e.get("lp", 0.2))
	var hp: float = float(e.get("hp", 0.0))
	var sw: float = float(e.get("sw", 0.0))
	var f2: float = float(e.get("f2", f))
	var gate: float = float(e.get("rate", 12.0))
	for i: int in range(from, upto):
		var t: float = i * inv
		var v: float = 0.0
		match kind:
			"pad":
				var env: float = minf(t / minf(0.6, dur * 0.4), 1.0) * minf((dur - t) / minf(0.8, dur * 0.5), 1.0)
				var ph: float = w * i
				v = (sin(ph) + 0.35 * sin(ph * 2.0 + 0.3) + 0.18 * sin(ph * 1.003 * 3.0)) * env * 0.65
			"pluck":
				var ph2: float = w * i
				v = (sin(ph2) + 0.4 * sin(ph2 * 2.0) + 0.15 * sin(ph2 * 3.0)) * minf(t * 300.0, 1.0) * exp(-t * 5.5)
			"bell":
				var ph3: float = w * i
				v = (sin(ph3) + 0.5 * sin(ph3 * 2.76) + 0.25 * sin(ph3 * 5.4)) * minf(t * 200.0, 1.0) * exp(-t * 2.2)
			"bass":
				var ph4: float = w * i
				v = (sin(ph4) + 0.3 * sin(ph4 * 2.0)) * minf(t * 80.0, 1.0) * minf((dur - t) * 12.0, 1.0)
			"brass":
				var ph5: float = w * i
				var bright: float = minf(t * 6.0, 1.0)
				v = (sin(ph5) + 0.5 * bright * sin(ph5 * 2.0) + 0.33 * bright * sin(ph5 * 3.0) + 0.2 * bright * sin(ph5 * 4.0)) \
					* minf(t * 14.0, 1.0) * minf((dur - t) * 6.0, 1.0) * 0.6
			"kick":
				var fk: float = lerpf(f, f * 0.4, minf(t * 9.0, 1.0))
				_lp += TAU * fk * inv
				v = sin(_lp) * exp(-t * 9.0)
			"tom":
				var ft: float = lerpf(f, f * 0.7, minf(t * 6.0, 1.0))
				_lp += TAU * ft * inv
				v = (sin(_lp) * 0.8 + _rng.randf_range(-0.2, 0.2)) * exp(-t * 7.0)
			"snare":
				_lp = lerpf(_lp, _rng.randf_range(-1.0, 1.0), 0.6)
				v = (_lp * 0.8 + 0.3 * sin(w * i)) * exp(-t * 16.0)
			"noise":
				var raw: float = _rng.randf_range(-1.0, 1.0)
				_lp = lerpf(_lp, raw, lp)
				var band: float = _lp
				if hp > 0.0:
					_lp2 = lerpf(_lp2, _lp, hp)
					band = _lp - _lp2
				var swell: float = 1.0 if sw <= 0.0 else 0.6 + 0.4 * sin(TAU * sw * t)
				var edge: float = minf(t / 0.05, 1.0) * minf((dur - t) / 0.05, 1.0)
				v = band * swell * edge * 2.0
			"chirp":
				var fc: float = lerpf(f, f2, t / maxf(dur, 0.001))
				_lp += TAU * fc * inv
				v = sin(_lp) * sin(PI * t / maxf(dur, 0.001))
			"pulse":
				var on: float = 1.0 if fmod(t * gate, 1.0) < 0.45 else 0.0
				_lp = lerpf(_lp, on, 0.08)
				v = sin(w * i) * _lp * minf(t / 0.05, 1.0) * minf((dur - t) / 0.05, 1.0)
			"clang":
				var ph6: float = w * i
				v = (sin(ph6) + 0.6 * sin(ph6 * 2.41) + 0.4 * sin(ph6 * 3.87) + 0.25 * sin(ph6 * 5.93)) \
					* minf(t * 400.0, 1.0) * exp(-t * 7.0) * 0.5
		var idx: int = start + i
		if loop:
			idx = idx % frames
		elif idx >= frames:
			break
		buf[idx] += v * g


## Peak level of the rendered buffer.
func peak() -> float:
	var p: float = 0.0
	for s: float in buf:
		p = maxf(p, absf(s))
	return p


## The bake as a 16-bit mono stream, soft-clipped; looping when `loop`.
func to_stream() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i: int in frames:
		var s: float = buf[i]
		# Gentle soft clip keeps stacked notes from wrapping.
		s = s / (1.0 + absf(s) * 0.35)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = frames
	return w

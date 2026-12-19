class_name Sfx
extends Node
## Sound effects synthesised at start-up (no audio files): bat on ball, the bounce, stumps, and the crowd.

const RATE := 22050

var _players: Array[AudioStreamPlayer] = []
var _ambience: AudioStreamPlayer
var _streams := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7
	_streams["bat"] = _bat(false)
	_streams["edge"] = _bat(true)
	_streams["bounce"] = _bounce()
	_streams["stumps"] = _stumps()
	_streams["roar"] = _roar(3.2)
	_streams["ooh"] = _ooh()
	_streams["applause"] = _applause(2.8)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_ambience = AudioStreamPlayer.new()
	_ambience.stream = _crowd_loop(4.0)
	_ambience.volume_db = -14.0
	add_child(_ambience)
	_ambience.play()


func play(key: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _streams.has(key):
		return
	for p in _players:
		if not p.playing:
			p.stream = _streams[key]
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return


## quality 0..1: a sweet strike is deep and loud, a mistimed one thin and quiet.
func bat(quality: float, edge: bool) -> void:
	if edge:
		play("edge", -6.0, _rng.randf_range(1.0, 1.2))
	else:
		play("bat", lerpf(-8.0, 0.0, quality), lerpf(1.15, 0.92, quality))


func crowd_level(db: float) -> void:
	_ambience.volume_db = db


# ---------------------------------------------------------------- synthesis

static func _to_wav(s: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


## Willow on leather: a click of noise then a few quickly decaying wooden partials.
func _bat(edge: bool) -> AudioStreamWAV:
	var n := int(RATE * (0.12 if edge else 0.2))
	var s := PackedFloat32Array()
	s.resize(n)
	var parts := [[1180.0, 1.0], [2250.0, 0.55], [3400.0, 0.35], [5100.0, 0.18]]
	if edge:
		parts = [[2600.0, 0.8], [4300.0, 0.5], [6100.0, 0.3]]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for p in parts:
			v += float(p[1]) * sin(TAU * float(p[0]) * t) * exp(-t * (60.0 if edge else 38.0))
		if t < 0.004:
			v += _rng.randf_range(-1.0, 1.0) * (1.0 - t / 0.004)
		s[i] = v * 0.45
	return _to_wav(s)


func _bounce() -> AudioStreamWAV:
	var n := int(RATE * 0.12)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.2 * (_rng.randf_range(-1.0, 1.0) - lp)
		s[i] = (sin(TAU * 140.0 * t) * 0.6 + lp * 0.8) * exp(-t * 45.0) * 0.5
	return _to_wav(s)


## Stumps and bails rattling: several wooden knocks.
func _stumps() -> AudioStreamWAV:
	var n := int(RATE * 0.45)
	var s := PackedFloat32Array()
	s.resize(n)
	var hits := [0.0, 0.03, 0.07, 0.16, 0.27]
	for h in hits:
		var f := _rng.randf_range(900.0, 1700.0)
		var start := int(float(h) * RATE)
		for i in range(start, n):
			var t := float(i - start) / RATE
			s[i] += sin(TAU * f * t) * exp(-t * 55.0) * (0.5 if h == 0.0 else 0.25)
	return _to_wav(s)


## Background murmur of a big crowd: filtered noise with slow swells, plus a mid-range babble.
func _crowd_loop(seconds: float) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var bp := _Resonator.new(650.0, 0.9)
	for i in n:
		var t := float(i) / RATE
		var x := _rng.randf_range(-1.0, 1.0)
		lp += 0.06 * (x - lp)
		var swell := 0.75 + 0.25 * sin(TAU * t / seconds) * sin(TAU * 3.0 * t / seconds)
		s[i] = (lp * 1.6 + bp.step(x) * 0.08) * swell * 0.6
	# Cross-fade the ends so the loop is seamless.
	var fade := int(RATE * 0.25)
	for i in fade:
		var k := float(i) / fade
		s[i] = s[i] * k + s[n - fade + i] * (1.0 - k)
	return _to_wav(s.slice(0, n - fade), true)


## A roar: the murmur swells quickly and dies away, brighter at the peak.
func _roar(seconds: float) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := clampf(t / 0.25, 0.0, 1.0) * exp(-maxf(0.0, t - 0.6) * 1.4)
		var x := _rng.randf_range(-1.0, 1.0)
		lp += 0.12 * (x - lp)
		lp2 += 0.35 * (x - lp2)
		s[i] = (lp * 1.4 + lp2 * 0.35 * env) * env * 0.8
	return _to_wav(s)


## The crowd's "ooh" at a play-and-miss: a vowel-like resonance that rises and falls.
func _ooh() -> AudioStreamWAV:
	var n := int(RATE * 1.4)
	var s := PackedFloat32Array()
	s.resize(n)
	var r1 := _Resonator.new(420.0, 0.995)
	var r2 := _Resonator.new(820.0, 0.99)
	for i in n:
		var t := float(i) / RATE
		var env := sin(PI * clampf(t / 1.4, 0.0, 1.0))
		var x := _rng.randf_range(-1.0, 1.0)
		s[i] = (r1.step(x) * 0.04 + r2.step(x) * 0.02) * env * env
	return _to_wav(s)


## Applause: thousands of random hand-claps.
func _applause(seconds: float) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var s := PackedFloat32Array()
	s.resize(n)
	var claps := int(seconds * 900)
	for c in claps:
		var start := _rng.randi_range(0, n - 200)
		var amp := _rng.randf_range(0.05, 0.15) * (1.0 - float(start) / n * 0.7)
		for k in 120:
			s[start + k] += _rng.randf_range(-1.0, 1.0) * amp * exp(-k / 25.0)
	return _to_wav(s)


## Two-pole band-pass resonator.
class _Resonator:
	var a1: float
	var a2: float
	var y1 := 0.0
	var y2 := 0.0

	func _init(freq: float, r: float) -> void:
		a1 = -2.0 * r * cos(TAU * freq / Sfx.RATE)
		a2 = r * r

	func step(x: float) -> float:
		var y := x - a1 * y1 - a2 * y2
		y2 = y1
		y1 = y
		return y

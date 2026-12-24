extends Node
## Audio.gd — every effect is synthesised into an AudioStreamWAV at boot.
## No audio assets ship with the project.

const RATE := 22050
const VOICES := 16

var muted := false
var _music: AudioStreamPlayer = null
var _bank: Dictionary = {}
var _voices: Array = []
var _next := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 424242
	for i in VOICES:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 1700.0
		p.attenuation = 0.6
		p.panning_strength = 0.8
		add_child(p)
		_voices.append(p)


func warm() -> void:
	for id in ["rifle", "mg", "cannon", "missile", "explode", "explode_big", "incoming",
			"dig", "build", "capture", "click", "order", "select", "alarm", "drone", "train"]:
		_stream(id)


func set_muted(v: bool) -> void:
	muted = v
	if muted:
		for p in _voices:
			p.stop()
		if _music != null:
			_music.stop()
	elif _music != null and _music.stream != null:
		_music.play()


func start_music() -> void:
	if _music == null:
		_music = AudioStreamPlayer.new()
		_music.stream = _make_music()
		_music.volume_db = -17.0
		add_child(_music)
	if not muted and not _music.playing:
		_music.play()


func _make_music() -> AudioStreamWAV:
	var n: int = RATE * 6
	var data := PackedByteArray()
	data.resize(n * 2)
	var roots: Array = [55.0, 82.41, 65.41, 98.0]
	for i in n:
		var t: float = float(i) / float(RATE)
		var bar: int = int(t / 1.5) % 4
		var bt: float = fmod(t, 1.5)
		var benv: float = clampf(bt / 0.25, 0.0, 1.0) * clampf((1.5 - bt) / 0.5, 0.0, 1.0) * exp(-bt * 1.2)
		var v: float = 0.0
		v += sin(TAU * float(roots[bar]) * t) * 0.30 * benv
		v += sin(TAU * float(roots[bar]) * 1.5 * t + 0.7) * 0.10 * benv
		v += sin(TAU * 55.0 * t) * 0.16
		v += sin(TAU * 82.5 * t + 0.4) * 0.07
		data.encode_s16(i * 2, int(clampf(v * 0.55, -1.0, 1.0) * 32000.0))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.data = data
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = n
	return st


func play(id: String, at: Vector2 = Vector2.ZERO, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if muted:
		return
	var stream: AudioStreamWAV = _stream(id)
	if stream == null:
		return
	var p: AudioStreamPlayer2D = _voices[_next]
	_next = (_next + 1) % _voices.size()
	p.stream = stream
	p.global_position = _world(at)
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()


func _world(at: Vector2) -> Vector2:
	if at == Vector2.ZERO:
		var par = get_parent()
		if par != null and par.get("camera") != null:
			return par.camera.position
	return at


# ------------------------------------------------------------------ bank

func _stream(id: String) -> AudioStreamWAV:
	if _bank.has(id):
		return _bank[id]
	var data: PackedFloat32Array
	match id:
		"rifle":
			data = _mix(_noise(0.07, 2800.0, 900.0, 0.50, 2.8), _tone("square", 240.0, 80.0, 0.06, 0.22, 2.6))
		"mg":
			data = _mix(_noise(0.06, 1900.0, 600.0, 0.42, 3.0), _tone("square", 170.0, 70.0, 0.05, 0.20, 2.8))
		"cannon":
			data = _mix(_noise(0.42, 1200.0, 90.0, 0.85, 1.9), _tone("sine", 110.0, 32.0, 0.40, 0.70, 1.6))
		"missile":
			data = _mix(_tone("saw", 160.0, 720.0, 0.34, 0.28, 1.4), _noise(0.36, 700.0, 2400.0, 0.26, 1.6))
		"explode":
			data = _mix(_noise(0.45, 700.0, 70.0, 0.80, 1.8), _tone("sine", 95.0, 30.0, 0.40, 0.60, 1.5))
		"explode_big":
			data = _mix(_noise(0.85, 520.0, 40.0, 0.95, 1.4), _tone("sine", 80.0, 22.0, 0.70, 0.75, 1.3))
		"incoming":
			data = _tone("sine", 1300.0, 380.0, 0.55, 0.20, 0.6)
		"dig":
			data = _mix(_noise(0.18, 900.0, 240.0, 0.40, 2.2), _tone("saw", 150.0, 60.0, 0.14, 0.22, 2.0))
		"build":
			data = _mix(_noise(0.10, 1700.0, 500.0, 0.40, 3.0), _tone("square", 420.0, 180.0, 0.09, 0.20, 2.4))
		"capture":
			data = _arp([392.0, 523.0, 659.0, 784.0], 0.10, 0.28, "square")
		"click":
			data = _tone("square", 1300.0, 900.0, 0.03, 0.16, 3.0)
		"order":
			data = _arp([520.0, 700.0], 0.06, 0.20, "square")
		"select":
			data = _tone("sine", 880.0, 990.0, 0.04, 0.16, 2.6)
		"alarm":
			data = _arp([330.0, 247.0, 330.0, 247.0], 0.16, 0.30, "square")
		"drone":
			data = _tone("saw", 190.0, 205.0, 0.5, 0.10, 0.2, 60.0)
		"train":
			data = _mix(_tone("saw", 70.0, 66.0, 0.9, 0.22, 0.5, 40.0), _noise(0.9, 300.0, 800.0, 0.10, 0.8))
		_:
			return null
	_bank[id] = _wav(data)
	return _bank[id]


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	return s


# --------------------------------------------------------------- synthesis

func _noise(dur: float, f0: float, f1: float, vol: float, decay: float) -> PackedFloat32Array:
	var n: int = maxi(1, int(dur * RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var band := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f: float = lerpf(f0, f1, t)
		var fc: float = 2.0 * sin(PI * minf(f, float(RATE) * 0.45) / float(RATE))
		var white: float = _rng.randf_range(-1.0, 1.0)
		low += fc * band
		var high: float = white - low - 0.75 * band
		band += fc * high
		out[i] = band * vol * pow(1.0 - t, decay)
	return out


func _tone(kind: String, f0: float, f1: float, dur: float, vol: float, decay: float, vib: float = 0.0) -> PackedFloat32Array:
	var n: int = maxi(1, int(dur * RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f: float = lerpf(f0, f1, t)
		if vib > 0.0:
			f *= 1.0 + sin(t * vib) * 0.08
		phase += TAU * f / float(RATE)
		var s := 0.0
		match kind:
			"sine":
				s = sin(phase)
			"square":
				s = 1.0 if sin(phase) >= 0.0 else -1.0
			"saw":
				s = 2.0 * (phase / TAU - floor(phase / TAU + 0.5))
		out[i] = s * vol * pow(1.0 - t, decay)
	return out


func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n: int = maxi(a.size(), b.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var x: float = a[i] if i < a.size() else 0.0
		var y: float = b[i] if i < b.size() else 0.0
		out[i] = clampf(x + y, -1.0, 1.0)
	return out


func _arp(notes: Array, step: float, vol: float, kind: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for nt in notes:
		var part := _tone(kind, float(nt), float(nt), step, vol, 1.2)
		out.append_array(part)
	return out
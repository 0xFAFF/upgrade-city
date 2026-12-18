extends Node

## Lightweight procedural WebAudio-style synth using Godot AudioStreamGenerator.
## Generates engine purr, tire drift hiss, and crisp arcade chimes with zero external files.

var _mix_rate: float = 22050.0
var muted: bool = false

var _engine_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _engine_phase: float = 0.0
var _engine_sub_phase: float = 0.0
var _target_rpm: float = 0.15
var _target_throttle: float = 0.0
var _target_speed_kmh: float = 0.0
var _target_drift: bool = false
var _target_grounded: bool = true

var _voices: Array[Dictionary] = [] # {freq, end_freq, time, dur, vol, wave, phase}
var _rng := RandomNumberGenerator.new()
var _eng_buf := PackedVector2Array()
var _sfx_buf := PackedVector2Array()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_mix_rate = 11025.0 if OS.has_feature("web") else 22050.0

	_engine_player = AudioStreamPlayer.new()
	var eng_gen := AudioStreamGenerator.new()
	eng_gen.mix_rate = _mix_rate
	eng_gen.buffer_length = 0.10
	_engine_player.stream = eng_gen
	_engine_player.volume_db = -14.0
	add_child(_engine_player)
	_engine_player.play()

	_sfx_player = AudioStreamPlayer.new()
	var sfx_gen := AudioStreamGenerator.new()
	sfx_gen.mix_rate = _mix_rate
	sfx_gen.buffer_length = 0.10
	_sfx_player.stream = sfx_gen
	_sfx_player.volume_db = -6.0
	add_child(_sfx_player)
	_sfx_player.play()


func update_engine(rpm: float, throttle: float, speed_kmh: float, drifting: bool, grounded: bool) -> void:
	_target_rpm = rpm
	_target_throttle = throttle
	_target_speed_kmh = speed_kmh
	_target_drift = drifting
	_target_grounded = grounded


func play_blip(freq: float = 520.0, dur: float = 0.09) -> void:
	_add_voice(freq, freq * 1.18, dur, 0.24, "tri")


func play_pickup(count: int) -> void:
	var n: int = mini(count, 4)
	for i in range(n):
		var base_f: float = 420.0 + float(i) * 95.0
		_add_voice(base_f, base_f * 1.15, 0.09, 0.22, "tri", float(i) * 0.038)


func play_delivery(streak: int, is_express: bool) -> void:
	var semi: float = minf(float(streak - 1), 10.0)
	var pitch_mul: float = pow(1.059463, semi)
	var f1: float = 523.25 * pitch_mul
	var f2: float = 659.25 * pitch_mul
	var f3: float = 783.99 * pitch_mul
	_add_voice(f1, f1, 0.11, 0.28, "tri", 0.0)
	_add_voice(f2, f2, 0.13, 0.28, "tri", 0.055)
	if is_express or streak >= 3:
		_add_voice(f3 * (1.25 if is_express else 1.0), f3 * (1.25 if is_express else 1.0), 0.18, 0.26, "sine", 0.11)


func play_upgrade() -> void:
	var notes: Array[float] = [440.0, 554.37, 659.25, 880.0]
	for i in range(notes.size()):
		_add_voice(notes[i], notes[i], 0.16, 0.26, "tri", float(i) * 0.055)


func play_city_upgrade() -> void:
	var notes: Array[float] = [392.0, 493.88, 587.33, 783.99, 987.77]
	for i in range(notes.size()):
		_add_voice(notes[i], notes[i], 0.24, 0.30, "tri", float(i) * 0.065)


func play_boost() -> void:
	_add_voice(260.0, 920.0, 0.26, 0.26, "saw", 0.0)
	_add_voice(520.0, 1180.0, 0.20, 0.18, "noise", 0.0)


func play_gear_shift(gear: int) -> void:
	var f: float = 170.0 + float(gear) * 28.0
	_add_voice(f, f * 0.78, 0.06, 0.12, "tri", 0.0)


func play_denied() -> void:
	_add_voice(190.0, 145.0, 0.12, 0.20, "saw", 0.0)


func _add_voice(
	freq: float,
	end_freq: float,
	dur: float,
	vol: float,
	wave: String,
	delay: float = 0.0
) -> void:
	if _voices.size() > 24:
		_voices.pop_front()
	_voices.append({
		"freq": freq,
		"end_freq": end_freq,
		"time": -delay,
		"dur": dur,
		"vol": vol,
		"wave": wave,
		"phase": 0.0,
	})


func _process(_delta: float) -> void:
	_fill_engine_buffer()
	_fill_sfx_buffer()


func _fill_engine_buffer() -> void:
	var pb := _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames: int = mini(pb.get_frames_available(), 512)
	if frames <= 0:
		return

	if _eng_buf.size() != frames:
		_eng_buf.resize(frames)

	var is_idle: bool = _target_throttle < 0.05 and _target_speed_kmh < 1.5 and not _target_drift
	var silent: bool = muted or get_tree().paused or is_idle
	if silent:
		_eng_buf.fill(Vector2.ZERO)
		pb.push_buffer(_eng_buf)
		return

	var base_freq: float = lerpf(46.0, 168.0, _target_rpm) + clampf(_target_speed_kmh * 0.22, 0.0, 38.0)
	var eng_gain: float = lerpf(0.14, 0.28, _target_throttle) * (0.75 if not _target_grounded else 1.0)
	var drift_gain: float = 0.0 if not _target_drift else 0.12

	var dt: float = 1.0 / _mix_rate
	var step1: float = base_freq * dt
	var step2: float = step1 * 2.0
	for i in range(frames):
		_engine_phase = fmod(_engine_phase + step1, 1.0)
		_engine_sub_phase = fmod(_engine_sub_phase + step2, 1.0)
		var tri: float = 1.0 - 4.0 * absf(_engine_phase - 0.5)
		var sub: float = sin(_engine_sub_phase * TAU) * 0.35
		var s: float = (tri * 0.72 + sub) * eng_gain
		if drift_gain > 0.0:
			s += _rng.randf_range(-1.0, 1.0) * drift_gain
		s = clampf(s, -0.8, 0.8)
		_eng_buf[i] = Vector2(s, s)
	pb.push_buffer(_eng_buf)


func _fill_sfx_buffer() -> void:
	var pb := _sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames: int = mini(pb.get_frames_available(), 512)
	if frames <= 0:
		return

	if _sfx_buf.size() != frames:
		_sfx_buf.resize(frames)

	if muted or _voices.is_empty():
		_sfx_buf.fill(Vector2.ZERO)
		pb.push_buffer(_sfx_buf)
		return

	var dt: float = 1.0 / _mix_rate
	for i in range(frames):
		var mix: float = 0.0
		for idx in range(_voices.size() - 1, -1, -1):
			var v: Dictionary = _voices[idx]
			var t: float = float(v["time"])
			v["time"] = t + dt
			if t < 0.0:
				continue
			var dur: float = float(v["dur"])
			if t >= dur:
				_voices.remove_at(idx)
				continue
			var u: float = t / maxf(0.001, dur)
			var f: float = lerpf(float(v["freq"]), float(v["end_freq"]), u)
			var ph: float = fmod(float(v["phase"]) + f * dt, 1.0)
			v["phase"] = ph
			var env: float = (1.0 - u) * minf(1.0, u * 18.0)
			var w: float = 0.0
			match str(v["wave"]):
				"sine":
					w = sin(ph * TAU)
				"tri":
					w = 1.0 - 4.0 * absf(ph - 0.5)
				"saw":
					w = ph * 2.0 - 1.0
				"noise":
					w = _rng.randf_range(-1.0, 1.0)
			mix += w * env * float(v["vol"])
		mix = clampf(mix, -0.9, 0.9)
		_sfx_buf[i] = Vector2(mix, mix)
	pb.push_buffer(_sfx_buf)

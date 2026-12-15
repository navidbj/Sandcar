class_name DesertAudio
extends Node

const SAMPLE_RATE := 22050.0

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _muted: bool = false
var _active: bool = false

var _rpm: float = 850.0
var _speed_kmh: float = 0.0
var _throttle: float = 0.0
var _storm_intensity: float = 0.0

var _phase1: float = 0.0
var _phase2: float = 0.0
var _lp_state: float = 0.0
var _bp_low: float = 0.0
var _bp_band: float = 0.0
var _master_gain: float = 0.35
var _engine_gain: float = 0.0
var _wind_gain: float = 0.0
var _rng := RandomNumberGenerator.new()

# Active one-shot synth voices: {type, freq_start, freq_end, dur, elapsed, delay, amp, wave, phase}
var _voices: Array[Dictionary] = []


func _ready() -> void:
	_rng.randomize()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_RATE
	gen.buffer_length = 0.08
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	_player.volume_db = 0.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback


func set_muted(muted: bool) -> void:
	_muted = muted


func update_continuous(
	active: bool,
	rpm: float,
	speed_kmh: float,
	throttle: float,
	storm_intensity: float
) -> void:
	_active = active
	_rpm = rpm
	_speed_kmh = speed_kmh
	_throttle = throttle
	_storm_intensity = storm_intensity


func play_impact(strength: float) -> void:
	if _muted:
		return
	var start_freq := 110.0 + _rng.randf() * 25.0
	var vol := minf(0.55, 0.18 + strength * 0.35)
	_voices.append({
		"freq_start": start_freq,
		"freq_end": 32.0,
		"dur": 0.22,
		"elapsed": 0.0,
		"delay": 0.0,
		"amp": vol,
		"wave": "triangle",
		"phase": 0.0,
	})


func play_pickup(kind: String) -> void:
	if _muted:
		return
	var notes: Array[float] = [330.0, 493.88, 659.25, 783.99]
	if kind == "fuel":
		notes = [392.0, 523.25, 659.25]
	elif kind == "oasis":
		notes = [440.0, 587.33, 880.0]

	for i in range(notes.size()):
		_voices.append({
			"freq_start": notes[i],
			"freq_end": notes[i],
			"dur": 0.26,
			"elapsed": 0.0,
			"delay": float(i) * 0.065,
			"amp": 0.22,
			"wave": "sine",
			"phase": 0.0,
		})


func play_victory() -> void:
	if _muted:
		return
	var chord: Array[float] = [261.63, 329.63, 392.0, 523.25, 659.25]
	for i in range(chord.size()):
		_voices.append({
			"freq_start": chord[i],
			"freq_end": chord[i],
			"dur": 0.65,
			"elapsed": 0.0,
			"delay": float(i) * 0.08,
			"amp": 0.2,
			"wave": "triangle",
			"phase": 0.0,
		})


func _process(_delta: float) -> void:
	if _playback == null:
		return
	var frames := _playback.get_frames_available()
	if frames <= 0:
		return

	var inv_sr := 1.0 / SAMPLE_RATE
	var target_master := 0.0 if _muted else 0.35
	var target_eng_gain := (0.11 + _throttle * 0.1) if (_active and not _muted) else 0.0
	var target_wind_gain := minf(0.24, 0.02 + (_speed_kmh / 90.0) * 0.09 + _storm_intensity * 0.14) if (_active and not _muted) else 0.0

	var base_freq := 34.0 + (_rpm / 5600.0) * 98.0
	var eng_cutoff := 150.0 + _throttle * 240.0 + (_rpm / 5600.0) * 180.0
	var lp_alpha := clampf(TAU * eng_cutoff * inv_sr, 0.01, 0.85)

	var wind_freq := 340.0 + _speed_kmh * 6.0 + _storm_intensity * 420.0
	var bp_f := clampf(2.0 * sin(PI * wind_freq * inv_sr), 0.01, 0.8)
	var bp_q := 0.85

	for _i in range(frames):
		_master_gain += (target_master - _master_gain) * 0.002
		_engine_gain += (target_eng_gain - _engine_gain) * 0.0015
		_wind_gain += (target_wind_gain - _wind_gain) * 0.001

		# Engine twin-oscillator
		_phase1 = fmod(_phase1 + base_freq * inv_sr, 1.0)
		_phase2 = fmod(_phase2 + (base_freq * 1.98) * inv_sr, 1.0)
		var saw := _phase1 * 2.0 - 1.0
		var tri := 1.0 - 4.0 * absf(_phase2 - 0.5)
		var eng_raw := (saw + tri) * 0.5
		_lp_state += (eng_raw - _lp_state) * lp_alpha

		# Wind bandpass noise
		var noise := _rng.randf() * 2.0 - 1.0
		var hp := noise - _bp_low - bp_q * _bp_band
		_bp_band += bp_f * hp
		_bp_low += bp_f * _bp_band

		var sample := _lp_state * _engine_gain + _bp_band * _wind_gain

		# Mix one-shot SFX voices
		if _voices.size() > 0:
			for v_idx in range(_voices.size() - 1, -1, -1):
				var v: Dictionary = _voices[v_idx]
				var delay: float = v["delay"]
				if delay > 0.0:
					v["delay"] = delay - inv_sr
					continue
				var elapsed: float = v["elapsed"]
				var dur: float = v["dur"]
				if elapsed >= dur:
					_voices.remove_at(v_idx)
					continue
				var t := elapsed / dur
				var freq := lerpf(float(v["freq_start"]), float(v["freq_end"]), t)
				var ph := fmod(float(v["phase"]) + freq * inv_sr, 1.0)
				v["phase"] = ph
				v["elapsed"] = elapsed + inv_sr

				var env := minf(1.0, elapsed / 0.02) * pow(1.0 - t, 2.2)
				var sig := 0.0
				if v["wave"] == "sine":
					sig = sin(ph * TAU)
				else:
					sig = 1.0 - 4.0 * absf(ph - 0.5)
				sample += sig * float(v["amp"]) * env

		sample = clampf(sample * _master_gain, -0.95, 0.95)
		_playback.push_frame(Vector2(sample, sample))

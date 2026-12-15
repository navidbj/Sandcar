class_name InputController
extends RefCounted

## Standalone WASD/digital racing input controller implementing:
## - Tap vs. Hold exponential steering curve
## - Speed-sensitive steering limit
## - Damped auto-centering on release
## - Progressive throttle, brake, and reverse pedal attack/decay smoothing
## - Reverse safety gate (0.22s standstill hold required before engaging reverse)
## - Smart TCS & ABS modulation when assists_enabled is true
##
## Interface with VehicleSim:
##   `update(...)` returns `ProcessedControlInput` (a subclass of `GameTypes.ControlInput`)
##   which exposes `reverse: float` and `reverse_intent: bool` in addition to
##   `throttle`, `brake`, `steer`, and `handbrake`.
##   - While braking forward or during the 0.22s standstill gate:
##     `brake > 0.0`, `reverse == 0.0`, `reverse_intent == false`.
##     `VehicleSim.step_simulation` treats `brake` strictly as stopping power (clamped at 0).
##   - Once stopped (`absf(forward_speed) <= 0.35`) and brake held > 0.22s:
##     `brake == 0.0`, `reverse > 0.0`, `reverse_intent == true`.
##     `VehicleSim.step_simulation` applies reverse drive acceleration from `reverse`.

const TAP_THRESHOLD_SEC := 0.11
const HOLD_RAMP_SEC := 0.26
const TAP_MAX_STEER := 0.24
const HOLD_EXPO := 1.55
const SPEED_STEER_REDUCTION := 0.58

const STEER_TRACK_RATE := 15.0
const STEER_CENTER_RATE := 26.0
const STEER_DEADZONE := 0.005

const THROTTLE_ATTACK_RATE := 10.5
const THROTTLE_DECAY_RATE := 23.0
const BRAKE_ATTACK_RATE := 16.5
const BRAKE_DECAY_RATE := 26.0
const REVERSE_ATTACK_RATE := 9.8
const REVERSE_DECAY_RATE := 21.4
const PEDAL_DEADZONE := 0.005

const STOP_SPEED_THRESHOLD := 0.35
const REVERSE_HOLD_DELAY_SEC := 0.22


class ProcessedControlInput extends GameTypes.ControlInput:
	var reverse: float = 0.0
	var reverse_intent: bool = false


var _steer_axis: float = 0.0
var _throttle_axis: float = 0.0
var _brake_axis: float = 0.0
var _reverse_axis: float = 0.0

var _modulated_throttle: float = 0.0
var _modulated_brake: float = 0.0

var _steer_hold_time: float = 0.0
var _prev_steer_dir: float = 0.0

var _standstill_hold_time: float = 0.0
var _reversing: bool = false


func reset() -> void:
	_steer_axis = 0.0
	_throttle_axis = 0.0
	_brake_axis = 0.0
	_reverse_axis = 0.0
	_modulated_throttle = 0.0
	_modulated_brake = 0.0
	_steer_hold_time = 0.0
	_prev_steer_dir = 0.0
	_standstill_hold_time = 0.0
	_reversing = false


func is_reversing() -> bool:
	return _reversing


func get_throttle() -> float:
	return _modulated_throttle


func get_brake() -> float:
	return _modulated_brake


func get_reverse() -> float:
	return _reverse_axis


func get_steer() -> float:
	return _steer_axis


func update(
	dt: float,
	raw_throttle: bool,
	raw_brake: bool,
	raw_left: bool,
	raw_right: bool,
	raw_handbrake: bool,
	forward_speed: float,
	max_speed: float,
	surface_grip: float,
	lateral_speed: float,
	assists_enabled: bool = true
) -> GameTypes.ControlInput:
	var safe_dt := clampf(dt, 0.0001, 0.1)
	var safe_max_speed := maxf(1.0, max_speed)
	var grip := clampf(surface_grip, 0.1, 1.0)

	# 1. Steering: Tap vs. Hold exponential curve + speed-sensitive limiter + damped centering
	# Sandcar convention: left = -1.0, right = +1.0
	var raw_steer_dir := (1.0 if raw_right else 0.0) - (1.0 if raw_left else 0.0)
	var speed_ratio := clampf(absf(forward_speed) / safe_max_speed, 0.0, 1.0)
	var speed_limit_factor := 1.0 - speed_ratio * SPEED_STEER_REDUCTION

	if raw_steer_dir != 0.0:
		if raw_steer_dir != _prev_steer_dir:
			_steer_hold_time = 0.0
		_prev_steer_dir = raw_steer_dir
		_steer_hold_time += safe_dt

		var steer_magnitude := 0.0
		if _steer_hold_time <= TAP_THRESHOLD_SEC:
			var tap_progress := clampf(_steer_hold_time / TAP_THRESHOLD_SEC, 0.0, 1.0)
			steer_magnitude = TAP_MAX_STEER * sin(tap_progress * PI * 0.5)
		else:
			var hold_progress := clampf((_steer_hold_time - TAP_THRESHOLD_SEC) / HOLD_RAMP_SEC, 0.0, 1.0)
			steer_magnitude = TAP_MAX_STEER + (1.0 - TAP_MAX_STEER) * pow(hold_progress, HOLD_EXPO)

		var target_steer := raw_steer_dir * steer_magnitude * speed_limit_factor
		var track_alpha := 1.0 - exp(-STEER_TRACK_RATE * safe_dt)
		_steer_axis += (target_steer - _steer_axis) * track_alpha
	else:
		_prev_steer_dir = 0.0
		_steer_hold_time = 0.0
		var center_alpha := 1.0 - exp(-STEER_CENTER_RATE * safe_dt)
		_steer_axis += (0.0 - _steer_axis) * center_alpha
		if absf(_steer_axis) < STEER_DEADZONE:
			_steer_axis = 0.0

	# 2. Brake & Reverse Safety Gate
	var is_stationary := absf(forward_speed) <= STOP_SPEED_THRESHOLD
	if raw_brake:
		if forward_speed > STOP_SPEED_THRESHOLD:
			# Moving forward: strictly brake to zero, never engage reverse
			_reversing = false
			_reverse_axis = 0.0
			_standstill_hold_time = 0.0
			var brake_alpha := 1.0 - exp(-BRAKE_ATTACK_RATE * safe_dt)
			_brake_axis += (1.0 - _brake_axis) * brake_alpha
		elif _reversing:
			# Already reversing: keep driving reverse smoothly
			_brake_axis = 0.0
			var rev_alpha := 1.0 - exp(-REVERSE_ATTACK_RATE * safe_dt)
			_reverse_axis += (1.0 - _reverse_axis) * rev_alpha
		elif is_stationary:
			# Standstill gate: hold brake at 1.0 until held > 0.22s
			_standstill_hold_time += safe_dt
			if _standstill_hold_time > REVERSE_HOLD_DELAY_SEC:
				_reversing = true
				_brake_axis = 0.0
				var rev_alpha := 1.0 - exp(-REVERSE_ATTACK_RATE * safe_dt)
				_reverse_axis += (1.0 - _reverse_axis) * rev_alpha
			else:
				_reversing = false
				_brake_axis = 1.0
				_reverse_axis = 0.0
		else:
			# Rolling backward without reverse engaged: brake to standstill first
			_reversing = false
			_reverse_axis = 0.0
			_standstill_hold_time = 0.0
			var brake_alpha := 1.0 - exp(-BRAKE_ATTACK_RATE * safe_dt)
			_brake_axis += (1.0 - _brake_axis) * brake_alpha
	else:
		_standstill_hold_time = 0.0
		_reversing = false
		var brake_decay := 1.0 - exp(-BRAKE_DECAY_RATE * safe_dt)
		_brake_axis += (0.0 - _brake_axis) * brake_decay
		if _brake_axis < PEDAL_DEADZONE:
			_brake_axis = 0.0
		var rev_decay := 1.0 - exp(-REVERSE_DECAY_RATE * safe_dt)
		_reverse_axis += (0.0 - _reverse_axis) * rev_decay
		if _reverse_axis < PEDAL_DEADZONE:
			_reverse_axis = 0.0

	# 3. Progressive Throttle Pedal (Attack / Decay)
	if raw_throttle and not _reversing:
		var thr_attack := 1.0 - exp(-THROTTLE_ATTACK_RATE * safe_dt)
		_throttle_axis += (1.0 - _throttle_axis) * thr_attack
	else:
		var thr_decay := 1.0 - exp(-THROTTLE_DECAY_RATE * safe_dt)
		_throttle_axis += (0.0 - _throttle_axis) * thr_decay
		if _throttle_axis < PEDAL_DEADZONE:
			_throttle_axis = 0.0

	# 4. Smart Electronic Assists: TCS & ABS modulation
	_modulated_throttle = _throttle_axis
	_modulated_brake = _brake_axis

	if assists_enabled and not raw_handbrake:
		var lateral_demand := clampf(absf(_steer_axis) / maxf(0.42, speed_limit_factor), 0.0, 1.0)
		var slip_demand := minf(0.5, absf(lateral_speed) / 3.0)

		# TCS: prevent wheelspin in tight turns / deep lateral slide while preserving dune climb torque
		var tcs_cap := clampf(grip + 0.45 - 0.45 * lateral_demand - slip_demand, 0.35, 1.0)
		if _throttle_axis > tcs_cap:
			_modulated_throttle = lerpf(_throttle_axis, tcs_cap, 0.8)

		# ABS: modulate brake pressure under hard braking while steering so front wheels keep bite
		if forward_speed > STOP_SPEED_THRESHOLD:
			var abs_threshold := maxf(0.42, grip * (1.0 - 0.38 * lateral_demand))
			if _brake_axis > abs_threshold:
				_modulated_brake = abs_threshold + (_brake_axis - abs_threshold) * 0.25

	var out := ProcessedControlInput.new()
	out.throttle = _modulated_throttle
	out.brake = _modulated_brake
	out.steer = _steer_axis
	out.handbrake = raw_handbrake
	out.reverse = _reverse_axis
	out.reverse_intent = _reversing
	return out

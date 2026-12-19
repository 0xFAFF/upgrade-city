class_name DriftAIDriver
extends RefCounted

## Programmed in-game AI drift driver + telemetry evaluator.
## Uses only observable vehicle state and drives CarController through the exact same
## throttle / brake / steer / handbrake inputs as a human player.

var scenario: String = "skidpad_r24"
var phase: String = "idle"
var elapsed: float = 0.0
var phase_time: float = 0.0
var finished: bool = false

# Scenario geometry
var center: Vector3 = Vector3.ZERO
var target_radius: float = 24.0
var turn_sign: float = 1.0 # +1 = left (CCW), -1 = right (CW)
var target_slip_deg: float = 28.0
var target_drift_speed: float = 20.0
var entry_speed: float = 22.0
var sustain_duration: float = 8.0
var recover_duration: float = 2.5
var allow_handbrake: bool = true

# Telemetry accumulators
var metrics: Dictionary = {}
var _slip_samples: Array[float] = []
var _radius_err_samples: Array[float] = []
var _speed_samples: Array[float] = []
var _yaw_rate_samples: Array[float] = []
var _steer_samples: Array[float] = []
var _throttle_samples: Array[float] = []
var _countersteer_time: float = 0.0
var _max_radius_err: float = 0.0
var _min_dist: float = 999.0
var _max_dist: float = 0.0
var _rear_dyn_time: float = 0.0
var _front_dyn_time: float = 0.0
var _clean_drift_time: float = 0.0
var _sustain_time: float = 0.0
var _max_slip_deg: float = 0.0
var _spun_out: bool = false
var _spinout_time: float = -1.0
var _initiated: bool = false
var _init_time: float = -1.0
var _hb_retriggers: int = 0
var _hb_cooldown: float = 0.0
var _recovered: bool = false
var _recover_time: float = -1.0
var _recover_overshoot_deg: float = 0.0
var _entry_speed_actual: float = 0.0
var _exit_speed_actual: float = 0.0
var _chicane_left_drift_time: float = 0.0
var _chicane_right_drift_time: float = 0.0
var _chicane_transition_time: float = -1.0
var _chicane_switch_start: float = -1.0
var _weave_max_slip_deg: float = 0.0
var _weave_rear_break: bool = false
var _prev_slip_rad: float = 0.0
var _start_angle: float = 0.0
var _accum_arc_rad: float = 0.0
var _prev_circle_angle: float = 0.0


func start_scenario(car: CarController, scen: String, origin: Vector3 = Vector3.ZERO) -> void:
	scenario = scen
	elapsed = 0.0
	phase_time = 0.0
	finished = false
	_slip_samples.clear()
	_radius_err_samples.clear()
	_speed_samples.clear()
	_yaw_rate_samples.clear()
	_steer_samples.clear()
	_throttle_samples.clear()
	_countersteer_time = 0.0
	_max_radius_err = 0.0
	_min_dist = 999.0
	_max_dist = 0.0
	_rear_dyn_time = 0.0
	_front_dyn_time = 0.0
	_clean_drift_time = 0.0
	_sustain_time = 0.0
	_max_slip_deg = 0.0
	_spun_out = false
	_spinout_time = -1.0
	_initiated = false
	_init_time = -1.0
	_hb_retriggers = 0
	_hb_cooldown = 0.0
	_recovered = false
	_recover_time = -1.0
	_recover_overshoot_deg = 0.0
	_entry_speed_actual = 0.0
	_exit_speed_actual = 0.0
	_chicane_left_drift_time = 0.0
	_chicane_right_drift_time = 0.0
	_chicane_transition_time = -1.0
	_chicane_switch_start = -1.0
	_weave_max_slip_deg = 0.0
	_weave_rear_break = false
	_prev_slip_rad = 0.0
	_accum_arc_rad = 0.0

	car.ai_control_enabled = true
	car.ai_throttle = 0.0
	car.ai_brake = 0.0
	car.ai_steer = 0.0
	car.ai_handbrake = false

	match scenario:
		"skidpad_r24":
			target_radius = 24.0
			turn_sign = 1.0
			target_slip_deg = 26.0
			target_drift_speed = 18.0
			entry_speed = 20.0
			sustain_duration = 11.0
			recover_duration = 2.5
			allow_handbrake = true
			center = origin
			# Start on east edge of circle (+X = R) heading North (-Z, yaw = 0) so left turn orbits CCW around center
			var start_pos := center + Vector3(target_radius, 0.72, 0.0)
			car.teleport_to(start_pos, 0.0, Vector3(0.0, 0.0, -16.0))
			_prev_circle_angle = 0.0
			phase = "approach"

		"power_slide":
			target_radius = 24.0
			turn_sign = 1.0
			target_slip_deg = 26.0
			target_drift_speed = 20.5
			entry_speed = 22.0
			sustain_duration = 9.0
			recover_duration = 2.0
			allow_handbrake = false
			center = origin
			var start_pos := center + Vector3(target_radius, 0.72, 0.0)
			car.teleport_to(start_pos, 0.0, Vector3(0.0, 0.0, -18.0))
			_prev_circle_angle = 0.0
			phase = "approach"

		"corner_90":
			target_radius = 24.0
			turn_sign = 1.0
			target_slip_deg = 28.0
			target_drift_speed = 19.5
			entry_speed = 24.0
			sustain_duration = 5.0
			recover_duration = 2.5
			allow_handbrake = true
			# Approach along X=+24 from Z=+55 heading North (-Z) into a 90 deg left arc centered at origin
			center = origin
			var start_pos := center + Vector3(target_radius, 0.72, 52.0)
			car.teleport_to(start_pos, 0.0, Vector3(0.0, 0.0, -18.0))
			_prev_circle_angle = 0.0
			phase = "approach"

		"chicane_lr":
			target_radius = 22.0
			turn_sign = 1.0
			target_slip_deg = 27.0
			target_drift_speed = 19.0
			entry_speed = 22.0
			sustain_duration = 3.2
			recover_duration = 2.0
			allow_handbrake = true
			center = origin
			var start_pos := center + Vector3(target_radius, 0.72, 35.0)
			car.teleport_to(start_pos, 0.0, Vector3(0.0, 0.0, -18.0))
			_prev_circle_angle = 0.0
			phase = "approach"

		"high_speed_weave":
			target_radius = 0.0
			turn_sign = 1.0
			entry_speed = 27.0
			allow_handbrake = false
			center = origin
			var start_pos := center + Vector3(0.0, 0.72, 60.0)
			car.teleport_to(start_pos, 0.0, Vector3(0.0, 0.0, -24.0))
			phase = "approach"


func step(car: CarController, delta: float) -> void:
	if finished:
		car.ai_throttle = 0.0
		car.ai_brake = 0.0
		car.ai_steer = 0.0
		car.ai_handbrake = false
		return

	elapsed += delta
	phase_time += delta
	_hb_cooldown = maxf(0.0, _hb_cooldown - delta)

	var fwd: Vector3 = -car.global_transform.basis.z
	var right: Vector3 = car.global_transform.basis.x
	var vel: Vector3 = car.linear_velocity
	var horiz_vel := Vector3(vel.x, 0.0, vel.z)
	var speed: float = horiz_vel.length()
	var v_fwd: float = vel.dot(fwd)
	var v_right: float = vel.dot(right)
	# Positive signed_slip = car nose left of velocity (drifting LEFT)
	var signed_slip: float = atan2(v_right, maxf(1.5, absf(v_fwd)))
	var abs_slip_deg: float = absf(rad_to_deg(signed_slip))
	var yaw_rate: float = car.angular_velocity.y
	var rear_sliding: bool = car.wheel_sliding_state[2] or car.wheel_sliding_state[3]
	var front_sliding: bool = car.wheel_sliding_state[0] or car.wheel_sliding_state[1]

	if elapsed > 0.35:
		_max_slip_deg = maxf(_max_slip_deg, abs_slip_deg)

	match scenario:
		"skidpad_r24", "power_slide":
			_step_skidpad(car, delta, speed, signed_slip, abs_slip_deg, yaw_rate, rear_sliding, front_sliding)
		"corner_90":
			_step_corner_90(car, delta, speed, signed_slip, abs_slip_deg, yaw_rate, rear_sliding, front_sliding)
		"chicane_lr":
			_step_chicane(car, delta, speed, signed_slip, abs_slip_deg, yaw_rate, rear_sliding, front_sliding)
		"high_speed_weave":
			_step_weave(car, delta, speed, signed_slip, abs_slip_deg, yaw_rate, rear_sliding)

	_prev_slip_rad = signed_slip


func _step_skidpad(
	car: CarController,
	delta: float,
	speed: float,
	signed_slip: float,
	abs_slip_deg: float,
	yaw_rate: float,
	rear_sliding: bool,
	front_sliding: bool
) -> void:
	var rel: Vector3 = car.global_position - center
	rel.y = 0.0
	var dist: float = maxf(1.0, rel.length())
	var radial_err: float = dist - target_radius
	var tangent: Vector3 = Vector3(rel.z, 0.0, -rel.x).normalized() * turn_sign # CCW when turn_sign=+1
	var fwd: Vector3 = -car.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()

	if phase == "approach":
		# Follow circle gently until up to entry speed
		var heading_err: float = _signed_angle_xz(fwd, tangent)
		var rad_corr: float = clampf(radial_err * 0.035, -0.35, 0.35) * turn_sign
		car.ai_steer = clampf((heading_err + rad_corr) * 1.8 - yaw_rate * 0.25, -1.0, 1.0)
		car.ai_throttle = 1.0
		car.ai_brake = 0.0
		car.ai_handbrake = false
		if speed >= entry_speed or phase_time >= 2.2:
			_entry_speed_actual = speed
			phase = "initiate"
			phase_time = 0.0
		return

	if phase == "initiate":
		# Pitch the car into the drift
		car.ai_steer = turn_sign * 1.0
		car.ai_throttle = 1.0 if not allow_handbrake else 0.75
		car.ai_brake = 0.0
		car.ai_handbrake = allow_handbrake and phase_time < 0.32
		if rear_sliding and abs_slip_deg >= 14.0:
			_initiated = true
			_init_time = phase_time
			_prev_circle_angle = atan2(-rel.z, rel.x)
			phase = "sustain"
			phase_time = 0.0
		elif phase_time >= (1.6 if not allow_handbrake else 0.85):
			# Proceed to sustain anyway so we measure what happened
			_initiated = rear_sliding
			_init_time = phase_time if rear_sliding else -1.0
			_prev_circle_angle = atan2(-rel.z, rel.x)
			phase = "sustain"
			phase_time = 0.0
		return

	if phase == "sustain":
		_sustain_time += delta
		if rear_sliding:
			_rear_dyn_time += delta
		if front_sliding:
			_front_dyn_time += delta

		# Track cumulative orbit angle around the red cube (+CCW when turn_sign = +1)
		var cur_circle_angle: float = atan2(-rel.z, rel.x)
		var d_ang: float = wrapf(cur_circle_angle - _prev_circle_angle, -PI, PI)
		_accum_arc_rad += d_ang * turn_sign
		_prev_circle_angle = cur_circle_angle

		var is_clean: bool = rear_sliding and abs_slip_deg >= 12.0 and abs_slip_deg <= 52.0 and speed >= 9.0
		if is_clean:
			_clean_drift_time += delta
			_slip_samples.append(abs_slip_deg)
		var abs_rad_err: float = absf(radial_err)
		_radius_err_samples.append(abs_rad_err)
		_max_radius_err = maxf(_max_radius_err, abs_rad_err)
		_min_dist = minf(_min_dist, dist)
		_max_dist = maxf(_max_dist, dist)
		_speed_samples.append(speed)
		_yaw_rate_samples.append(absf(yaw_rate))

		if (abs_slip_deg > 78.0 or speed < 4.0) and not _spun_out:
			_spun_out = true
			_spinout_time = _sustain_time

		# True circle-orbit drift controller (coupled steering + throttle):
		# vel_heading_err > 0 means velocity points outward from the circle; < 0 means inward toward cube.
		var horiz_vel := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
		var vel_dir: Vector3 = horiz_vel.normalized() if horiz_vel.length_squared() > 0.25 else fwd
		var vel_heading_err: float = _signed_angle_xz(vel_dir, tangent) * turn_sign
		# If radial_err > 0 (too far from cube), aim velocity slightly inward (negative vel_heading_err).
		var desired_vel_err: float = clampf(-radial_err * 0.075, -0.40, 0.40)
		# curve_need > 0 => drifting too wide / pointing outward -> tighten turn (ease throttle, slightly deeper angle)
		# curve_need < 0 => spiraling too close to cube -> widen arc (more throttle + more countersteer out of turn)
		var curve_need: float = clampf((vel_heading_err - desired_vel_err) * 1.9, -1.0, 1.0)

		var desired_slip_deg: float = clampf(target_slip_deg + curve_need * 8.0, 15.0, 37.0)
		var target_slip: float = deg_to_rad(desired_slip_deg) * turn_sign
		var target_yaw: float = (speed / maxf(10.0, target_radius)) * turn_sign

		# Steering: countersteer out of the turn to continue the drift;
		# critically damped PD on slip angle & yaw rate prevents wobble.
		var ff_steer: float = -signed_slip * 0.85
		var slip_err: float = target_slip - signed_slip
		var steer_cmd: float = ff_steer + slip_err * 2.4 - (yaw_rate - target_yaw) * 0.65
		car.ai_steer = clampf(steer_cmd, -1.0, 1.0)

		# Throttle: increasing throttle pushes car forward & lowers rear friction slightly to widen/sustain drift;
		# easing throttle tightens the arc and prevents spinout.
		var base_spd: float = clampf(GameState.get_effective_top_speed() * 0.62, 18.0, 24.5)
		var desired_speed: float = clampf(base_spd - curve_need * 6.5, 11.5, GameState.get_effective_top_speed() * 0.92)
		var over_angle: float = maxf(0.0, abs_slip_deg - 36.0) / 22.0
		var speed_err: float = desired_speed - speed
		var base_throt: float = clampf(0.66 + speed_err * 0.14, 0.15, 1.0)
		car.ai_throttle = clampf(base_throt * (1.0 - over_angle * 0.70), 0.12, 1.0)
		car.ai_brake = 0.0

		_steer_samples.append(car.ai_steer * turn_sign)
		_throttle_samples.append(car.ai_throttle)
		if car.ai_steer * turn_sign < -0.05:
			_countersteer_time += delta

		# Only tap handbrake if rear completely dropped out of slide in handbrake-allowed mode
		var need_retrigger: bool = allow_handbrake and (not rear_sliding) and abs_slip_deg < 10.0 and _hb_cooldown <= 0.0 and phase_time > 0.4
		if need_retrigger:
			car.ai_handbrake = true
			_hb_retriggers += 1
			_hb_cooldown = 0.9
		else:
			car.ai_handbrake = false

		if phase_time >= sustain_duration or _spun_out:
			_exit_speed_actual = speed
			phase = "recover"
			phase_time = 0.0
		return

	if phase == "recover":
		# Smoothly straighten along tangent and regain static grip
		var heading_err: float = _signed_angle_xz(fwd, tangent)
		var steer_cmd: float = heading_err * 1.5 - signed_slip * 1.4 - yaw_rate * 0.45
		car.ai_steer = clampf(steer_cmd, -1.0, 1.0)
		car.ai_throttle = 0.42
		car.ai_brake = 0.0
		car.ai_handbrake = false

		# Track snap-oversteer in the opposite direction
		if signed_slip * turn_sign < 0.0:
			_recover_overshoot_deg = maxf(_recover_overshoot_deg, abs_slip_deg)

		if not _recovered and (not rear_sliding) and abs_slip_deg < 8.0 and absf(yaw_rate) < 1.2:
			_recovered = true
			_recover_time = phase_time

		if phase_time >= recover_duration:
			_finalize_metrics()
			finished = true


func _step_corner_90(
	car: CarController,
	delta: float,
	speed: float,
	signed_slip: float,
	abs_slip_deg: float,
	yaw_rate: float,
	rear_sliding: bool,
	front_sliding: bool
) -> void:
	var fwd: Vector3 = -car.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var pos: Vector3 = car.global_position

	if phase == "approach":
		# Drive straight North along X = +24 until Z <= 4.0
		var lat_err: float = pos.x - target_radius
		var heading_err: float = _signed_angle_xz(fwd, Vector3(0.0, 0.0, -1.0))
		car.ai_steer = clampf(heading_err * 2.0 + lat_err * 0.08 - yaw_rate * 0.25, -1.0, 1.0)
		car.ai_throttle = 1.0
		car.ai_brake = 0.0
		car.ai_handbrake = false
		if pos.z <= 4.0:
			_entry_speed_actual = speed
			phase = "initiate"
			phase_time = 0.0
		return

	if phase == "initiate":
		car.ai_steer = 1.0
		car.ai_throttle = 0.80
		car.ai_brake = 0.0
		car.ai_handbrake = phase_time < 0.28
		if rear_sliding and abs_slip_deg >= 14.0:
			_initiated = true
			_init_time = phase_time
			phase = "sustain"
			phase_time = 0.0
		elif phase_time >= 0.75:
			_initiated = rear_sliding
			_init_time = phase_time if rear_sliding else -1.0
			phase = "sustain"
			phase_time = 0.0
		return

	if phase == "sustain":
		_sustain_time += delta
		if rear_sliding:
			_rear_dyn_time += delta
		if front_sliding:
			_front_dyn_time += delta

		var rel: Vector3 = pos - center
		rel.y = 0.0
		var dist: float = maxf(1.0, rel.length())
		var radial_err: float = dist - target_radius
		var is_clean: bool = rear_sliding and abs_slip_deg >= 12.0 and abs_slip_deg <= 52.0 and speed >= 9.0
		if is_clean:
			_clean_drift_time += delta
			_slip_samples.append(abs_slip_deg)
		_radius_err_samples.append(absf(radial_err))
		_speed_samples.append(speed)

		if (abs_slip_deg > 78.0 or speed < 4.0) and not _spun_out:
			_spun_out = true
			_spinout_time = _sustain_time

		var desired_slip_deg: float = clampf(target_slip_deg + radial_err * 0.65, 18.0, 38.0)
		var target_slip: float = deg_to_rad(desired_slip_deg)
		var target_yaw: float = speed / target_radius
		car.ai_steer = clampf((target_slip - signed_slip) * 2.4 - (yaw_rate - target_yaw) * 0.55, -1.0, 1.0)
		var over_angle: float = maxf(0.0, abs_slip_deg - 36.0) / 24.0
		car.ai_throttle = clampf(0.88 * (1.0 - over_angle * 0.75), 0.20, 1.0)
		car.ai_brake = 0.0
		car.ai_handbrake = false

		# Exit corner once we've rotated ~85° (X <= 2.0 and Z < 0) or spun out
		if pos.x <= 2.0 or phase_time >= sustain_duration or _spun_out:
			phase = "recover"
			phase_time = 0.0
		return

	if phase == "recover":
		# Power out West (-X) along Z = -24
		var lat_err: float = pos.z - (-target_radius)
		var heading_err: float = _signed_angle_xz(fwd, Vector3(-1.0, 0.0, 0.0))
		car.ai_steer = clampf(heading_err * 1.6 - lat_err * 0.05 - signed_slip * 1.2 - yaw_rate * 0.40, -1.0, 1.0)
		car.ai_throttle = 0.90 if abs_slip_deg < 22.0 else 0.45
		car.ai_brake = 0.0
		car.ai_handbrake = false

		if signed_slip < 0.0:
			_recover_overshoot_deg = maxf(_recover_overshoot_deg, abs_slip_deg)
		if not _recovered and (not rear_sliding) and abs_slip_deg < 8.0:
			_recovered = true
			_recover_time = phase_time

		if phase_time >= recover_duration:
			_exit_speed_actual = speed
			_finalize_metrics()
			finished = true


func _step_chicane(
	car: CarController,
	delta: float,
	speed: float,
	signed_slip: float,
	abs_slip_deg: float,
	yaw_rate: float,
	rear_sliding: bool,
	front_sliding: bool
) -> void:
	var fwd: Vector3 = -car.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()

	if phase == "approach":
		car.ai_steer = clampf(_signed_angle_xz(fwd, Vector3(0.0, 0.0, -1.0)) * 2.0 - yaw_rate * 0.25, -1.0, 1.0)
		car.ai_throttle = 1.0
		car.ai_brake = 0.0
		car.ai_handbrake = false
		if speed >= entry_speed or phase_time >= 1.2:
			_entry_speed_actual = speed
			phase = "left_init"
			phase_time = 0.0
		return

	if phase == "left_init":
		car.ai_steer = 1.0
		car.ai_throttle = 0.78
		car.ai_handbrake = phase_time < 0.28
		if rear_sliding and abs_slip_deg >= 14.0:
			_initiated = true
			_init_time = phase_time
			phase = "left_drift"
			phase_time = 0.0
		elif phase_time >= 0.75:
			_initiated = rear_sliding
			phase = "left_drift"
			phase_time = 0.0
		return

	if phase == "left_drift":
		_sustain_time += delta
		if rear_sliding:
			_rear_dyn_time += delta
		if front_sliding:
			_front_dyn_time += delta
		if rear_sliding and signed_slip > deg_to_rad(12.0) and abs_slip_deg <= 52.0 and speed >= 9.0:
			_chicane_left_drift_time += delta
			_clean_drift_time += delta
			_slip_samples.append(abs_slip_deg)
		_speed_samples.append(speed)

		if (abs_slip_deg > 78.0 or speed < 4.0) and not _spun_out:
			_spun_out = true
			_spinout_time = _sustain_time

		var target_slip: float = deg_to_rad(target_slip_deg)
		var target_yaw: float = speed / target_radius
		car.ai_steer = clampf((target_slip - signed_slip) * 2.4 - (yaw_rate - target_yaw) * 0.55, -1.0, 1.0)
		car.ai_throttle = clampf(0.85 * (1.0 - maxf(0.0, abs_slip_deg - 36.0) / 24.0 * 0.7), 0.20, 1.0)
		car.ai_handbrake = false

		if phase_time >= 2.6 or _spun_out:
			_chicane_switch_start = elapsed
			phase = "right_drift"
			phase_time = 0.0
		return

	if phase == "right_drift":
		_sustain_time += delta
		if rear_sliding:
			_rear_dyn_time += delta
		if front_sliding:
			_front_dyn_time += delta
		if rear_sliding and signed_slip < -deg_to_rad(12.0) and abs_slip_deg <= 52.0 and speed >= 9.0:
			if _chicane_transition_time < 0.0:
				_chicane_transition_time = elapsed - _chicane_switch_start
			_chicane_right_drift_time += delta
			_clean_drift_time += delta
			_slip_samples.append(abs_slip_deg)
		_speed_samples.append(speed)

		if (abs_slip_deg > 78.0 or speed < 4.0) and not _spun_out:
			_spun_out = true
			_spinout_time = _sustain_time

		var target_slip: float = -deg_to_rad(target_slip_deg)
		var target_yaw: float = -speed / target_radius
		car.ai_steer = clampf((target_slip - signed_slip) * 2.4 - (yaw_rate - target_yaw) * 0.55, -1.0, 1.0)
		car.ai_throttle = clampf(0.88 * (1.0 - maxf(0.0, abs_slip_deg - 36.0) / 24.0 * 0.7), 0.20, 1.0)
		car.ai_handbrake = (phase_time < 0.22 and signed_slip > -deg_to_rad(8.0))

		if phase_time >= 3.2 or _spun_out:
			_exit_speed_actual = speed
			phase = "recover"
			phase_time = 0.0
		return

	if phase == "recover":
		car.ai_steer = clampf(-signed_slip * 1.5 - yaw_rate * 0.45, -1.0, 1.0)
		car.ai_throttle = 0.50
		car.ai_handbrake = false
		if not _recovered and (not rear_sliding) and abs_slip_deg < 8.0:
			_recovered = true
			_recover_time = phase_time
		if phase_time >= recover_duration:
			_finalize_metrics()
			finished = true


func _step_weave(
	car: CarController,
	delta: float,
	speed: float,
	signed_slip: float,
	abs_slip_deg: float,
	yaw_rate: float,
	rear_sliding: bool
) -> void:
	var fwd: Vector3 = -car.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()

	if phase == "approach":
		var heading_err: float = _signed_angle_xz(fwd, Vector3(0.0, 0.0, -1.0))
		car.ai_steer = clampf(heading_err * 1.8 - yaw_rate * 0.3, -1.0, 1.0)
		car.ai_throttle = 1.0
		car.ai_brake = 0.0
		car.ai_handbrake = false
		if speed >= entry_speed or phase_time >= 1.5:
			_entry_speed_actual = speed
			phase = "weave"
			phase_time = 0.0
		return

	if phase == "weave":
		_sustain_time += delta
		# Smooth +/-4.5m lane-change sine wave at high speed
		var target_x: float = sin(phase_time * 1.8) * 4.5
		var target_dx: float = cos(phase_time * 1.8) * 4.5 * 1.8
		var desired_dir := Vector3(target_dx, 0.0, -maxf(10.0, speed)).normalized()
		var lat_err: float = car.global_position.x - target_x
		var heading_err: float = _signed_angle_xz(fwd, desired_dir)
		car.ai_steer = clampf(heading_err * 2.0 + lat_err * 0.07 - yaw_rate * 0.35, -1.0, 1.0)
		car.ai_throttle = 0.90
		car.ai_brake = 0.0
		car.ai_handbrake = false

		_weave_max_slip_deg = maxf(_weave_max_slip_deg, abs_slip_deg)
		if rear_sliding:
			_weave_rear_break = true
		if abs_slip_deg > 50.0 and not _spun_out:
			_spun_out = true

		if phase_time >= 4.5 or _spun_out:
			_exit_speed_actual = speed
			_finalize_metrics()
			finished = true


func _finalize_metrics() -> void:
	var avg_slip: float = _mean(_slip_samples)
	var std_slip: float = _stddev(_slip_samples, avg_slip)
	var avg_rad_err: float = _mean(_radius_err_samples)
	var avg_spd: float = _mean(_speed_samples)
	var avg_steer: float = _mean(_steer_samples)
	var avg_throttle: float = _mean(_throttle_samples)
	var std_throttle: float = _stddev(_throttle_samples, avg_throttle)
	var orbit_deg: float = rad_to_deg(_accum_arc_rad)
	var countersteer_ratio: float = _countersteer_time / maxf(0.01, _sustain_time)
	var sustain_ratio: float = _clean_drift_time / maxf(0.01, _sustain_time)
	var front_dyn_ratio: float = _front_dyn_time / maxf(0.01, _sustain_time)
	var rear_dyn_ratio: float = _rear_dyn_time / maxf(0.01, _sustain_time)

	# Compute composite 0..100 score per scenario
	var score: float = 0.0
	if scenario == "high_speed_weave":
		score = 100.0
		if _spun_out:
			score = 0.0
		else:
			score -= maxf(0.0, _weave_max_slip_deg - 10.0) * 3.0
			if _weave_rear_break:
				score -= 25.0
		score = clampf(score, 0.0, 100.0)
	elif scenario in ["skidpad_r24", "power_slide"]:
		# Fixed-radius orbit drift score:
		# Heavily rewards completing a full 360° circle around the red cube while holding
		# a tight fixed distance (radErr < 2m), sustaining clean rear-sliding drift, and clean recovery.
		var target_orbit: float = 360.0 if scenario == "skidpad_r24" else 270.0
		var s_orbit: float = clampf(orbit_deg / target_orbit, 0.0, 1.0) * 24.0
		var s_rad_avg: float = clampf(1.0 - avg_rad_err / 6.0, 0.0, 1.0) * 22.0
		var s_rad_max: float = clampf(1.0 - _max_radius_err / 10.0, 0.0, 1.0) * 8.0
		var s_sustain: float = clampf(sustain_ratio, 0.0, 1.0) * 22.0
		var s_angle: float = clampf(1.0 - absf(avg_slip - target_slip_deg) / 16.0, 0.0, 1.0) * 8.0 if not _slip_samples.is_empty() else 0.0
		var s_smooth: float = clampf(1.0 - std_slip / 12.0, 0.0, 1.0) * 6.0 if not _slip_samples.is_empty() else 0.0
		var s_front: float = clampf(1.0 - front_dyn_ratio * 1.4, 0.0, 1.0) * 5.0
		var s_recover: float = (5.0 * clampf(1.0 - _recover_time / 2.2, 0.2, 1.0)) if _recovered else 0.0
		score = s_orbit + s_rad_avg + s_rad_max + s_sustain + s_angle + s_smooth + s_front + s_recover
		if _spun_out:
			score *= 0.25
		if _hb_retriggers > 0:
			score -= float(_hb_retriggers) * 5.0
		if _recover_overshoot_deg > 18.0:
			score -= (_recover_overshoot_deg - 18.0) * 0.5
		score = clampf(score, 0.0, 100.0)
	else:
		# Corner / chicane drift scenarios
		var s_sustain: float = clampf(sustain_ratio, 0.0, 1.0) * 35.0
		var s_angle: float = clampf(1.0 - absf(avg_slip - target_slip_deg) / 18.0, 0.0, 1.0) * 18.0 if not _slip_samples.is_empty() else 0.0
		var s_smooth: float = clampf(1.0 - std_slip / 14.0, 0.0, 1.0) * 14.0 if not _slip_samples.is_empty() else 0.0
		var s_track: float = clampf(1.0 - avg_rad_err / 14.0, 0.0, 1.0) * 13.0 if not _radius_err_samples.is_empty() else 10.0
		var s_recover: float = (12.0 * clampf(1.0 - _recover_time / 2.2, 0.2, 1.0)) if _recovered else 0.0
		var s_front_grip: float = clampf(1.0 - front_dyn_ratio * 1.4, 0.0, 1.0) * 8.0
		score = s_sustain + s_angle + s_smooth + s_track + s_recover + s_front_grip
		if _spun_out:
			score *= 0.30
		if _hb_retriggers > 0:
			score -= float(_hb_retriggers) * 5.0
		if _recover_overshoot_deg > 18.0:
			score -= (_recover_overshoot_deg - 18.0) * 0.5
		if scenario == "chicane_lr":
			if _chicane_left_drift_time < 0.8 or _chicane_right_drift_time < 0.8:
				score *= 0.55
		score = clampf(score, 0.0, 100.0)

	metrics = {
		"scenario": scenario,
		"score": score,
		"initiated": _initiated,
		"init_time": _init_time,
		"sustain_time": _sustain_time,
		"clean_drift_time": _clean_drift_time,
		"sustain_ratio": sustain_ratio,
		"rear_dyn_ratio": rear_dyn_ratio,
		"front_dyn_ratio": front_dyn_ratio,
		"avg_slip_deg": avg_slip,
		"slip_std_deg": std_slip,
		"max_slip_deg": _max_slip_deg,
		"avg_radius_err_m": avg_rad_err,
		"max_radius_err_m": _max_radius_err,
		"min_dist_m": _min_dist if _min_dist < 900.0 else 0.0,
		"max_dist_m": _max_dist,
		"orbit_deg": orbit_deg,
		"avg_steer": avg_steer,
		"countersteer_ratio": countersteer_ratio,
		"avg_throttle": avg_throttle,
		"throttle_std": std_throttle,
		"avg_speed_mps": avg_spd,
		"entry_speed_mps": _entry_speed_actual,
		"exit_speed_mps": _exit_speed_actual,
		"spun_out": _spun_out,
		"spinout_time": _spinout_time,
		"hb_retriggers": _hb_retriggers,
		"recovered": _recovered,
		"recover_time": _recover_time,
		"recover_overshoot_deg": _recover_overshoot_deg,
		"chicane_left_s": _chicane_left_drift_time,
		"chicane_right_s": _chicane_right_drift_time,
		"chicane_trans_s": _chicane_transition_time,
		"weave_max_slip_deg": _weave_max_slip_deg,
		"weave_rear_break": _weave_rear_break,
	}


static func _signed_angle_xz(a: Vector3, b: Vector3) -> float:
	# Positive if b is CCW (left) from a around +Y
	var cross_y: float = a.z * b.x - a.x * b.z
	var dot_xz: float = a.x * b.x + a.z * b.z
	return atan2(cross_y, dot_xz)


static func _mean(arr: Array[float]) -> float:
	if arr.is_empty():
		return 0.0
	var s: float = 0.0
	for v in arr:
		s += v
	return s / float(arr.size())


static func _stddev(arr: Array[float], mu: float) -> float:
	if arr.size() < 2:
		return 0.0
	var s: float = 0.0
	for v in arr:
		var d: float = v - mu
		s += d * d
	return sqrt(s / float(arr.size()))

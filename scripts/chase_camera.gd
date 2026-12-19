class_name ChaseCamera
extends Camera3D

## Smooth Trackmania-style third-person chase camera with dynamic FOV,
## camera distance presets (C), and instant look-back (Q).

@export var target: CarController

const PRESETS: Array[Dictionary] = [
	{"name": "Arcade", "dist": 8.4, "height": 3.5, "look_ahead": 4.2, "base_fov": 68.0},
	{"name": "Close",  "dist": 6.2, "height": 2.6, "look_ahead": 4.8, "base_fov": 72.0},
	{"name": "High",   "dist": 12.0, "height": 6.4, "look_ahead": 3.2, "base_fov": 64.0},
]

var preset_index: int = 0
var _smoothed_forward: Vector3 = Vector3.FORWARD
var _initialized: bool = false
var _shake_amount: float = 0.0


func _ready() -> void:
	far = 560.0
	fov = 68.0


func cycle_preset() -> String:
	preset_index = (preset_index + 1) % PRESETS.size()
	return str(PRESETS[preset_index]["name"])


func add_shake(amount: float) -> void:
	_shake_amount = minf(0.45, _shake_amount + amount)


func _physics_process(delta: float) -> void:
	if target == null:
		return

	var p: Dictionary = PRESETS[preset_index]
	var car_pos: Vector3 = target.global_position
	var car_fwd: Vector3 = -target.global_transform.basis.z
	car_fwd.y = 0.0
	if car_fwd.length_squared() < 0.001:
		car_fwd = _smoothed_forward
	else:
		car_fwd = car_fwd.normalized()

	# Blend car facing with horizontal velocity at speed for buttery Trackmania drift framing
	var vel_flat := Vector3(target.linear_velocity.x, 0.0, target.linear_velocity.z)
	var desired_dir: Vector3 = car_fwd
	if vel_flat.length() > 7.0 and target.forward_speed > 2.0:
		desired_dir = car_fwd.lerp(vel_flat.normalized(), 0.35).normalized()

	if not _initialized:
		_smoothed_forward = desired_dir
		_initialized = true
	else:
		var turn_follow: float = 1.0 - exp(-7.5 * delta)
		_smoothed_forward = _smoothed_forward.slerp(desired_dir, turn_follow).normalized()

	var look_back: bool = Input.is_action_pressed("look_back")
	var view_dir: Vector3 = -_smoothed_forward if look_back else _smoothed_forward

	var speed_norm: float = clampf(target.speed_kmh / 145.0, 0.0, 1.35)
	var dist: float = float(p["dist"]) + speed_norm * 1.15
	var height: float = float(p["height"]) + speed_norm * 0.35

	var desired_pos: Vector3 = car_pos - view_dir * dist + Vector3(0.0, height, 0.0)
	var pos_follow: float = 1.0 - exp(-11.0 * delta)
	global_position = global_position.lerp(desired_pos, pos_follow)

	# Keep camera above ground
	if global_position.y < 1.2:
		global_position.y = 1.2

	if _shake_amount > 0.001:
		global_position += Vector3(
			randf_range(-_shake_amount, _shake_amount),
			randf_range(-_shake_amount, _shake_amount),
			randf_range(-_shake_amount, _shake_amount)
		)
		_shake_amount = maxf(0.0, _shake_amount - delta * 1.4)

	var look_point: Vector3 = car_pos + view_dir * float(p["look_ahead"]) + Vector3(0.0, 1.35, 0.0)
	look_at(look_point, Vector3.UP)

	var boost_fov: float = 9.0 if target.boost_timer > 0.0 else 0.0
	var target_fov: float = float(p["base_fov"]) + speed_norm * 14.0 + boost_fov
	fov = lerpf(fov, target_fov, 1.0 - exp(-8.0 * delta))

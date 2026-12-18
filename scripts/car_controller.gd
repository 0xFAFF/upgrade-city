class_name CarController
extends RigidBody3D

## Trackmania-inspired 4-wheel raycast physics vehicle.
## Features suspension compression, drift handbrake, automatic gears, dynamic cargo weight & CoM
## (so tall trucks genuinely lean and flip when cornering too hot), and procedural low-poly meshes.

signal boosted(strength: float)
signal flipped_state_changed(is_flipped: bool)

var speed_mps: float = 0.0
var speed_kmh: float = 0.0
var forward_speed: float = 0.0
var current_gear: int = 1
var rpm_norm: float = 0.15
var is_drifting: bool = false
var is_grounded: bool = true
var grounded_wheels: int = 4
var is_flipped: bool = false
var boost_timer: float = 0.0
var steer_input_smoothed: float = 0.0

var spawn_position: Vector3 = Vector3(0.0, 1.2, 0.0)
var spawn_yaw: float = 0.0

var _cfg: Dictionary = {}
var _wheel_offsets: Array[Vector3] = []
var _wheel_visuals: Array[Node3D] = []
var _wheel_spin: float = 0.0
var _visual_root: Node3D
var _collider: CollisionShape3D
var _cargo_visual_root: Node3D
var _taillight_mat: StandardMaterial3D
var _waypoint_arrow: Node3D
var _waypoint_arrow_mat: StandardMaterial3D
var _prev_flipped: bool = false
var _shift_cooldown: float = 0.0
var _shift_recovery: float = 1.0
var _pending_reset: String = ""
var _rear_grip_scale: float = 1.0

# Trail / skid visual particles (CPUParticles3D for hitch-free WebGL2 compatibility)
var _boost_particles: CPUParticles3D
var _drift_particles: CPUParticles3D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	continuous_cd = true
	linear_damp = 0.06
	angular_damp = 0.35
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM

	_collider = CollisionShape3D.new()
	add_child(_collider)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_cargo_visual_root = Node3D.new()
	_cargo_visual_root.name = "CargoVisuals"
	add_child(_cargo_visual_root)

	_build_waypoint_arrow()
	_build_particles()

	GameState.vehicle_changed.connect(_on_vehicle_changed)
	GameState.cargo_changed.connect(_on_cargo_changed)
	GameState.tuning_changed.connect(_on_tuning_changed)

	apply_vehicle_config(GameState.active_vehicle_id, false)


func _on_tuning_changed() -> void:
	_cfg = GameState.get_vehicle_cfg()
	_update_mass_and_com()


func _on_vehicle_changed(vehicle_id: String) -> void:
	apply_vehicle_config(vehicle_id, true)


func _on_cargo_changed(_cur: int, _max: int) -> void:
	_update_mass_and_com()
	_rebuild_cargo_visuals()


func apply_vehicle_config(vehicle_id: String, keep_motion: bool) -> void:
	_cfg = GameState.get_vehicle_cfg(vehicle_id)
	var wx: float = float(_cfg["wheel_x"])
	var zf: float = float(_cfg["wheel_z_front"])
	var zr: float = float(_cfg["wheel_z_rear"])
	_wheel_offsets = [
		Vector3(-wx, 0.0, zf), # FL
		Vector3(wx, 0.0, zf),  # FR
		Vector3(-wx, 0.0, zr), # RL
		Vector3(wx, 0.0, zr),  # RR
	]

	var csize: Vector3 = _cfg["chassis_size"]
	var cab_size: Vector3 = _cfg["cabin_size"]
	var cab_off: Vector3 = _cfg["cabin_offset"]

	# Combined box collision covering chassis + cabin height so upside-down tumbles feel solid
	var total_h: float = maxf(csize.y, cab_off.y + cab_size.y * 0.5)
	var box := BoxShape3D.new()
	box.size = Vector3(csize.x * 0.96, total_h, csize.z * 0.96)
	_collider.shape = box
	_collider.position = Vector3(0.0, total_h * 0.5 - 0.10, 0.0)

	_update_mass_and_com()
	_rebuild_car_mesh()
	_rebuild_cargo_visuals()

	if keep_motion:
		# Pop slightly upward so larger truck wheels never clip ground on swap
		global_position.y += 0.45
		linear_velocity *= 0.65
		angular_velocity = Vector3.ZERO
		var yaw: float = rotation.y
		rotation = Vector3(0.0, yaw, 0.0)


func _update_mass_and_com() -> void:
	if _cfg.is_empty():
		return
	var base_mass: float = float(_cfg["mass"])
	var cargo_weight: float = float(GameState.cargo) * 42.0
	mass = base_mass + cargo_weight
	var com_y: float = float(_cfg["com_height"]) + float(GameState.cargo) * float(_cfg["cargo_com_rise"])
	center_of_mass = Vector3(0.0, com_y, 0.08)


func _rebuild_car_mesh() -> void:
	for child in _visual_root.get_children():
		child.queue_free()
	_wheel_visuals.clear()

	var body_color: Color = _cfg["color"]
	var accent_color: Color = _cfg["accent"]
	var csize: Vector3 = _cfg["chassis_size"]
	var cab_size: Vector3 = _cfg["cabin_size"]
	var cab_off: Vector3 = _cfg["cabin_offset"]
	var is_truck: bool = bool(_cfg.get("is_box_truck", false))
	var has_spoiler: bool = bool(_cfg.get("has_spoiler", false))

	var body_mat := _make_mat(body_color, 0.35, 0.15)
	var accent_mat := _make_mat(accent_color, 0.30, 0.20)
	var dark_mat := _make_mat(Color(0.12, 0.14, 0.18), 0.75, 0.05)
	var glass_mat := _make_mat(Color(0.18, 0.30, 0.44), 0.12, 0.35)
	var headlight_mat := _make_mat(Color(1.0, 0.98, 0.85), 0.2, 0.0, Color(1.0, 0.96, 0.75), 2.0)
	_taillight_mat = _make_mat(Color(0.75, 0.08, 0.08), 0.2, 0.0, Color(0.95, 0.10, 0.08), 0.7)

	# Main lower chassis
	_add_box(_visual_root, csize, Vector3(0.0, csize.y * 0.5, 0.0), body_mat)

	# Bumpers
	_add_box(_visual_root, Vector3(csize.x * 1.02, 0.24, 0.22), Vector3(0.0, 0.20, -csize.z * 0.5), dark_mat)
	_add_box(_visual_root, Vector3(csize.x * 1.02, 0.24, 0.22), Vector3(0.0, 0.20, csize.z * 0.5), dark_mat)

	if is_truck:
		# Front truck cab
		var cab_mat := _make_mat(accent_color, 0.35, 0.15)
		_add_box(_visual_root, Vector3(2.05, 1.32, 1.55), Vector3(0.0, 1.05, -1.65), cab_mat)
		# Windshield
		_add_box(_visual_root, Vector3(1.88, 0.56, 0.08), Vector3(0.0, 1.30, -2.41), glass_mat)
		# Tall cargo box
		_add_box(_visual_root, cab_size, cab_off, body_mat)
		# Postal stripe along cargo box sides
		_add_box(_visual_root, Vector3(cab_size.x + 0.04, 0.28, cab_size.z * 0.92), cab_off + Vector3(0.0, -0.10, 0.0), accent_mat)
		# Rear roll door recess
		_add_box(_visual_root, Vector3(cab_size.x * 0.78, cab_size.y * 0.76, 0.06), cab_off + Vector3(0.0, -0.05, cab_size.z * 0.5), dark_mat)
	else:
		# Cabin
		_add_box(_visual_root, cab_size, cab_off, body_mat)
		# Racing / postal accent stripe over hood & roof
		_add_box(_visual_root, Vector3(0.42, 0.04, csize.z * 0.94), Vector3(0.0, csize.y + 0.01, 0.0), accent_mat)
		_add_box(_visual_root, Vector3(0.42, 0.04, cab_size.z * 0.94), cab_off + Vector3(0.0, cab_size.y * 0.5 + 0.01, 0.0), accent_mat)
		# Front & rear glass
		_add_box(_visual_root, Vector3(cab_size.x * 0.88, cab_size.y * 0.62, 0.06), cab_off + Vector3(0.0, 0.04, -cab_size.z * 0.5), glass_mat)
		_add_box(_visual_root, Vector3(cab_size.x * 0.84, cab_size.y * 0.56, 0.06), cab_off + Vector3(0.0, 0.04, cab_size.z * 0.5), glass_mat)
		# Side windows
		_add_box(_visual_root, Vector3(cab_size.x + 0.04, cab_size.y * 0.52, cab_size.z * 0.74), cab_off + Vector3(0.0, 0.06, 0.0), glass_mat)

	if has_spoiler:
		var wing_y: float = csize.y + 0.36
		var wing_z: float = csize.z * 0.44
		_add_box(_visual_root, Vector3(0.10, 0.36, 0.16), Vector3(-0.68, csize.y + 0.18, wing_z), dark_mat)
		_add_box(_visual_root, Vector3(0.10, 0.36, 0.16), Vector3(0.68, csize.y + 0.18, wing_z), dark_mat)
		_add_box(_visual_root, Vector3(csize.x * 1.04, 0.08, 0.34), Vector3(0.0, wing_y, wing_z + 0.04), accent_mat)

	# Headlights & taillights
	var light_x: float = csize.x * 0.34
	var light_y: float = csize.y * 0.62
	_add_box(_visual_root, Vector3(0.34, 0.18, 0.08), Vector3(-light_x, light_y, -csize.z * 0.5), headlight_mat)
	_add_box(_visual_root, Vector3(0.34, 0.18, 0.08), Vector3(light_x, light_y, -csize.z * 0.5), headlight_mat)
	_add_box(_visual_root, Vector3(0.38, 0.16, 0.08), Vector3(-light_x, light_y, csize.z * 0.5), _taillight_mat)
	_add_box(_visual_root, Vector3(0.38, 0.16, 0.08), Vector3(light_x, light_y, csize.z * 0.5), _taillight_mat)

	# Wheels
	var wr: float = float(_cfg["wheel_radius"])
	var tire_mat := _make_mat(Color(0.10, 0.10, 0.12), 0.85, 0.0)
	var rim_mat := _make_mat(Color(0.84, 0.86, 0.90), 0.25, 0.6)
	for i in range(4):
		var pivot := Node3D.new()
		pivot.position = _wheel_offsets[i]
		_visual_root.add_child(pivot)

		var spin_node := Node3D.new()
		spin_node.name = "Spin"
		pivot.add_child(spin_node)

		var tire := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = wr
		cyl.bottom_radius = wr
		cyl.height = 0.28
		cyl.radial_segments = 14
		tire.mesh = cyl
		tire.rotation.z = PI * 0.5
		tire.material_override = tire_mat
		spin_node.add_child(tire)

		var rim := MeshInstance3D.new()
		var rcyl := CylinderMesh.new()
		rcyl.top_radius = wr * 0.54
		rcyl.bottom_radius = wr * 0.54
		rcyl.height = 0.30
		rcyl.radial_segments = 10
		rim.mesh = rcyl
		rim.rotation.z = PI * 0.5
		rim.material_override = rim_mat
		spin_node.add_child(rim)

		# Spoke bar so wheel spin is visibly readable
		_add_box(spin_node, Vector3(0.31, wr * 0.95, 0.08), Vector3.ZERO, dark_mat)
		_wheel_visuals.append(pivot)


func _rebuild_cargo_visuals() -> void:
	for child in _cargo_visual_root.get_children():
		child.queue_free()
	if _cfg.is_empty() or GameState.cargo <= 0:
		return

	var cab_size: Vector3 = _cfg["cabin_size"]
	var cab_off: Vector3 = _cfg["cabin_offset"]
	var roof_y: float = cab_off.y + cab_size.y * 0.5 + 0.14
	var box_mat := _make_mat(Color(0.82, 0.64, 0.42), 0.78, 0.0)
	var tape_mat := _make_mat(Color(0.96, 0.82, 0.20), 0.5, 0.0)

	var visible_boxes: int = mini(GameState.cargo, 18)
	var cols: int = 3 if bool(_cfg.get("is_box_truck", false)) else 2
	for i in range(visible_boxes):
		var layer: int = i / (cols * 2)
		var rem: int = i % (cols * 2)
		var col: int = rem % cols
		var row: int = rem / cols
		var px: float = (float(col) - float(cols - 1) * 0.5) * 0.44
		var pz: float = cab_off.z + (float(row) - 0.5) * 0.44
		var py: float = roof_y + float(layer) * 0.30
		var pkg := _add_box(_cargo_visual_root, Vector3(0.36, 0.26, 0.36), Vector3(px, py, pz), box_mat)
		pkg.rotation.y = float((i * 37) % 11 - 5) * 0.04
		_add_box(pkg, Vector3(0.37, 0.06, 0.10), Vector3(0.0, 0.11, 0.0), tape_mat)


func _build_waypoint_arrow() -> void:
	_waypoint_arrow = Node3D.new()
	_waypoint_arrow.name = "WaypointArrow"
	add_child(_waypoint_arrow)

	_waypoint_arrow_mat = _make_mat(Color(0.2, 0.95, 0.45), 0.25, 0.1, Color(0.2, 0.95, 0.45), 1.4)

	# Sleek floating chevron arrow above the car pointing toward active objective
	var shaft := _add_box(_waypoint_arrow, Vector3(0.26, 0.12, 0.95), Vector3(0.0, 0.0, 0.18), _waypoint_arrow_mat)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var head := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.75, 0.72, 0.16)
	head.mesh = prism
	head.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	head.position = Vector3(0.0, 0.0, -0.58)
	head.material_override = _waypoint_arrow_mat
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_waypoint_arrow.add_child(head)


func _build_particles() -> void:
	# Turbo flame / boost trail
	_boost_particles = CPUParticles3D.new()
	_boost_particles.amount = 14
	_boost_particles.lifetime = 0.26
	_boost_particles.emitting = false
	_boost_particles.direction = Vector3(0.0, 0.15, 1.0)
	_boost_particles.spread = 18.0
	_boost_particles.initial_velocity_min = 6.0
	_boost_particles.initial_velocity_max = 10.0
	_boost_particles.gravity = Vector3.ZERO
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.38, 0.38, 0.38)
	bmesh.material = _make_mat(Color(1.0, 0.80, 0.2), 0.3, 0.0, Color(1.0, 0.65, 0.1), 1.6)
	_boost_particles.mesh = bmesh
	_boost_particles.position = Vector3(0.0, 0.35, 2.2)
	add_child(_boost_particles)

	# Drift tire smoke
	_drift_particles = CPUParticles3D.new()
	_drift_particles.amount = 14
	_drift_particles.lifetime = 0.34
	_drift_particles.emitting = false
	_drift_particles.direction = Vector3(0.0, 0.5, 0.6)
	_drift_particles.spread = 32.0
	_drift_particles.initial_velocity_min = 1.5
	_drift_particles.initial_velocity_max = 3.2
	_drift_particles.gravity = Vector3.ZERO
	var dmesh := BoxMesh.new()
	dmesh.size = Vector3(0.32, 0.32, 0.32)
	dmesh.material = _make_mat(Color(0.88, 0.90, 0.92), 0.9, 0.0)
	_drift_particles.mesh = dmesh
	_drift_particles.position = Vector3(0.0, 0.12, 1.5)
	add_child(_drift_particles)


func update_waypoint_indicator(target_pos: Vector3, color: Color, visible_flag: bool) -> void:
	_waypoint_arrow.visible = visible_flag
	if not visible_flag:
		return
	var hover_h: float = 3.2 if bool(_cfg.get("is_box_truck", false)) else 2.25
	var bob: float = sin(Time.get_ticks_msec() * 0.006) * 0.14
	var world_anchor: Vector3 = global_position + Vector3(0.0, hover_h + bob, 0.0)
	_waypoint_arrow.global_position = world_anchor

	var flat_target := Vector3(target_pos.x, world_anchor.y, target_pos.z)
	if world_anchor.distance_squared_to(flat_target) > 0.5:
		_waypoint_arrow.look_at(flat_target, Vector3.UP)

	_waypoint_arrow_mat.albedo_color = color
	_waypoint_arrow_mat.emission = color


func apply_boost(boost_dir: Vector3, strength: float = 18.0) -> void:
	var dir: Vector3 = boost_dir.normalized()
	if dir.length_squared() < 0.01:
		dir = -global_transform.basis.z
	linear_velocity += dir * strength
	var cap: float = GameState.get_effective_top_speed() * 1.55
	if linear_velocity.length() > cap:
		linear_velocity = linear_velocity.normalized() * cap
	boost_timer = maxf(boost_timer, 0.85)
	boosted.emit(strength)
	AudioSynth.play_boost()


func flip_upright() -> void:
	_pending_reset = "flip"
	sleeping = false
	AudioSynth.play_blip(420.0, 0.08)


func respawn_at_spawn() -> void:
	_pending_reset = "respawn"
	sleeping = false
	AudioSynth.play_blip(320.0, 0.12)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _pending_reset.is_empty():
		return
	if _pending_reset == "respawn":
		state.transform = Transform3D(Basis(Vector3.UP, spawn_yaw), spawn_position)
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
	else:
		var fwd: Vector3 = -state.transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() < 0.001:
			fwd = Vector3.FORWARD
		else:
			fwd = fwd.normalized()
		var yaw: float = atan2(-fwd.x, -fwd.z)
		var pos: Vector3 = state.transform.origin + Vector3(0.0, 1.35, 0.0)
		state.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
		state.linear_velocity = Vector3(state.linear_velocity.x * 0.25, 0.0, state.linear_velocity.z * 0.25)
		state.angular_velocity = Vector3.ZERO
	_pending_reset = ""


func _physics_process(delta: float) -> void:
	if _cfg.is_empty():
		return

	var throttle_in: float = Input.get_action_strength("accelerate")
	var brake_in: float = Input.get_action_strength("brake")
	var steer_raw: float = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	var handbrake_in: bool = Input.is_action_pressed("handbrake")

	var basis_x: Vector3 = global_transform.basis.x
	var basis_y: Vector3 = global_transform.basis.y
	var basis_z: Vector3 = global_transform.basis.z
	var forward_dir: Vector3 = -basis_z

	forward_speed = linear_velocity.dot(forward_dir)
	speed_mps = linear_velocity.length()
	speed_kmh = speed_mps * 3.6

	var eff_top_speed: float = GameState.get_effective_top_speed() * GameState.get_cargo_speed_factor()
	var eff_accel: float = GameState.get_effective_acceleration() * (0.5 + 0.5 * GameState.get_cargo_speed_factor())
	var eff_handling: float = GameState.get_effective_handling()
	var eff_grip: float = GameState.get_effective_grip()

	var max_gears: int = GameState.get_effective_max_gears()
	var speed_ratio: float = clampf(absf(forward_speed) / maxf(16.0, eff_top_speed), 0.0, 1.0)
	var gear_ratio: float = clampf(float(maxi(current_gear, 1) - 1) / maxf(1.0, float(max_gears - 1)), 0.0, 1.0)
	var high_gear_damp: float = maxf(speed_ratio, gear_ratio * 0.85)

	# Steering becomes progressively calmer & less touchy as gears/speed climb
	var steer_rate_lo: float = float(_cfg["steer_rate_low"])
	var steer_rate_hi: float = float(_cfg["steer_rate_high"])
	var max_steer_lo: float = float(_cfg["max_steer_low"])
	var max_steer_hi: float = float(_cfg["max_steer_high"])

	var turn_in_rate: float = lerpf(steer_rate_lo, steer_rate_hi, high_gear_damp) * clampf(0.85 + 0.15 * eff_handling, 0.85, 1.25)
	var steer_rate: float = turn_in_rate if absf(steer_raw) > 0.05 else 9.5
	steer_input_smoothed = move_toward(steer_input_smoothed, steer_raw, steer_rate * delta)

	var max_steer_deg: float = lerpf(max_steer_lo, max_steer_hi, high_gear_damp) * clampf(0.88 + 0.12 * eff_handling, 0.88, 1.22)
	var steer_rad: float = deg_to_rad(max_steer_deg) * steer_input_smoothed

	# Brake lights
	if _taillight_mat:
		_taillight_mat.emission_energy_multiplier = 2.6 if (brake_in > 0.1 or handbrake_in) else 0.7

	# 4-wheel raycast suspension + tire forces
	var space := get_world_3d().direct_space_state
	var rest_len: float = float(_cfg["rest_length"])
	var wheel_r: float = float(_cfg["wheel_radius"])
	var stiffness: float = float(_cfg["spring_stiffness"])
	var damping: float = float(_cfg["spring_damping"])
	var anti_roll_k: float = float(_cfg["anti_roll"])
	var grip_y_off: float = float(_cfg["grip_force_y"])

	var compressions: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var hit_flags: Array[bool] = [false, false, false, false]
	var hit_points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var hit_normals: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]

	grounded_wheels = 0
	var ray_top_pad: float = 0.28
	var ray_len: float = ray_top_pad + rest_len + wheel_r

	for i in range(4):
		var local_mount: Vector3 = _wheel_offsets[i]
		var world_mount: Vector3 = to_global(local_mount)
		var ray_start: Vector3 = world_mount + basis_y * ray_top_pad
		var ray_end: Vector3 = ray_start - basis_y * ray_len

		var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end, 1)
		query.exclude = [get_rid()]
		var res: Dictionary = space.intersect_ray(query)

		if not res.is_empty():
			hit_flags[i] = true
			grounded_wheels += 1
			var hit_pos: Vector3 = res["position"]
			var hit_n: Vector3 = res["normal"]
			hit_points[i] = hit_pos
			hit_normals[i] = hit_n

			var dist_from_mount: float = ray_start.distance_to(hit_pos) - ray_top_pad
			var spring_len: float = clampf(dist_from_mount - wheel_r, 0.0, rest_len)
			var comp: float = rest_len - spring_len
			compressions[i] = comp

			# Visual wheel position follows suspension cleanly
			_wheel_visuals[i].position = local_mount - Vector3(0.0, spring_len, 0.0)
		else:
			_wheel_visuals[i].position = local_mount - Vector3(0.0, rest_len, 0.0)

		# Visual steering (front wheels) & spin
		if i < 2:
			_wheel_visuals[i].rotation.y = steer_rad
		var spin_node: Node3D = _wheel_visuals[i].get_node("Spin")
		spin_node.rotation.x = _wheel_spin

	_wheel_spin -= (forward_speed / maxf(0.2, wheel_r)) * delta
	is_grounded = grounded_wheels > 0

	var lateral_slip_total: float = 0.0

	# Pure physics drift: Space + throttle reduces rear tire lateral grip; lifting off gas lets rear tires grip back up
	var target_rear_grip: float = float(_cfg["drift_rear_grip"]) if (handbrake_in and throttle_in > 0.1) else 1.0
	var grip_lerp_rate: float = 10.0 if target_rear_grip < _rear_grip_scale else 6.0
	_rear_grip_scale = move_toward(_rear_grip_scale, target_rear_grip, grip_lerp_rate * delta)

	# Recover acceleration smoothly over time after an upshift
	_shift_recovery = move_toward(_shift_recovery, 1.0, delta / 0.72)
	var shift_torque_mult: float = lerpf(0.22, 1.0, _shift_recovery)

	for i in range(4):
		if not hit_flags[i]:
			continue

		var is_front: bool = i < 2
		var local_mount: Vector3 = _wheel_offsets[i]
		var world_mount: Vector3 = to_global(local_mount)
		var offset_from_origin: Vector3 = world_mount - global_position
		var wheel_vel: Vector3 = linear_velocity + angular_velocity.cross(world_mount - to_global(center_of_mass))

		# 1. Suspension spring + damper
		var comp: float = compressions[i]
		var vel_up: float = wheel_vel.dot(basis_y)
		var spring_force: float = maxf(0.0, stiffness * comp - damping * vel_up)

		var pair_idx: int = i + 1 if (i % 2 == 0) else i - 1
		var anti_roll_force: float = (comp - compressions[pair_idx]) * stiffness * anti_roll_k
		var normal_force: float = maxf(0.0, spring_force + anti_roll_force)

		apply_force(basis_y * normal_force, offset_from_origin)

		# Wheel local forward & right axes (front wheels rotated by steering angle)
		var w_forward: Vector3 = forward_dir
		var w_right: Vector3 = basis_x
		if is_front:
			w_forward = forward_dir.rotated(basis_y, steer_rad)
			w_right = basis_x.rotated(basis_y, steer_rad)

		# Project onto ground normal so ramps & overpasses drive smoothly
		var gn: Vector3 = hit_normals[i]
		w_forward = (w_forward - gn * w_forward.dot(gn)).normalized()
		w_right = (w_right - gn * w_right.dot(gn)).normalized()

		# 2. Lateral tire grip (no fake forces — Space simply scales rear tire lateral grip)
		var v_lat: float = wheel_vel.dot(w_right)
		lateral_slip_total += absf(v_lat)

		var grip_mult: float = eff_grip if is_front else eff_grip * _rear_grip_scale
		var desired_lat_accel: float = -v_lat * 11.5 * grip_mult
		var max_lat_accel: float = 20.0 * grip_mult
		desired_lat_accel = clampf(desired_lat_accel, -max_lat_accel, max_lat_accel)
		var lat_force: Vector3 = w_right * (desired_lat_accel * (mass * 0.25))

		var lat_apply_pos: Vector3 = offset_from_origin + basis_y * grip_y_off
		apply_force(lat_force, lat_apply_pos)

		# 3. Longitudinal drive / braking / rolling resistance
		var drive_accel: float = 0.0
		var boosted_cap: float = eff_top_speed * (1.45 if boost_timer > 0.0 else 1.0)
		var reverse_cap: float = 13.0

		if throttle_in > 0.05:
			if forward_speed < -1.5:
				drive_accel = eff_accel * 1.9 * throttle_in
			elif forward_speed < boosted_cap:
				var headroom: float = clampf(1.0 - (forward_speed / boosted_cap) * 0.55, 0.25, 1.0)
				drive_accel = eff_accel * headroom * shift_torque_mult * throttle_in
		elif brake_in > 0.05:
			if forward_speed > 1.5:
				drive_accel = -eff_accel * 1.85 * brake_in
			elif forward_speed > -reverse_cap:
				drive_accel = -eff_accel * 0.72 * brake_in
		else:
			drive_accel = -clampf(forward_speed, -8.0, 8.0) * 0.45

		var long_force: Vector3 = w_forward * (drive_accel * (mass * 0.25))
		apply_force(long_force, offset_from_origin + basis_y * (-0.15))

	# Optional yaw assist (0.0 by default for pure tire physics)
	var yaw_base: float = float(_cfg["yaw_assist"])
	if yaw_base > 0.001 and grounded_wheels >= 2 and absf(forward_speed) > 1.0:
		var dir_sign: float = 1.0 if forward_speed >= 0.0 else -1.0
		var base_assist: float = lerpf(yaw_base, yaw_base * 0.25, high_gear_damp)
		var yaw_assist: float = steer_input_smoothed * dir_sign * eff_handling * base_assist
		apply_torque(basis_y * (yaw_assist * mass * 0.72))

	# Subtle in-air attitude control (classic Trackmania jump control!)
	if grounded_wheels == 0:
		var air_pitch: float = (throttle_in - brake_in) * 0.75
		var air_yaw: float = steer_input_smoothed * 0.85
		apply_torque(basis_x * (-air_pitch * mass * 0.45) + basis_y * (air_yaw * mass * 0.45))

	# Progressive automatic gearbox with hysteresis & shift cooldown so gears wind out cleanly
	_shift_cooldown = maxf(0.0, _shift_cooldown - delta)
	if forward_speed < -0.6:
		current_gear = 0
		rpm_norm = clampf(0.22 + absf(forward_speed) / 14.0 * 0.72, 0.18, 0.96)
	else:
		if current_gear <= 0:
			current_gear = 1
		current_gear = clampi(current_gear, 1, max_gears)
		var low_frac: float = pow(float(current_gear - 1) / float(max_gears), 1.15)
		var high_frac: float = pow(float(current_gear) / float(max_gears), 1.15)
		var gear_min_spd: float = eff_top_speed * low_frac * 0.82
		var gear_max_spd: float = eff_top_speed * high_frac
		var band: float = maxf(3.0, gear_max_spd - gear_min_spd)
		var raw_rpm: float = (forward_speed - gear_min_spd) / band

		if _shift_cooldown <= 0.0:
			if raw_rpm > 0.95 and current_gear < max_gears and throttle_in > 0.1:
				current_gear += 1
				_shift_cooldown = 0.55
				_shift_recovery = 0.0 # Drop acceleration on upshift, recover smoothly over time
				AudioSynth.play_gear_shift(current_gear)
				raw_rpm = 0.42
			elif raw_rpm < 0.18 and current_gear > 1:
				current_gear -= 1
				_shift_cooldown = 0.35
				raw_rpm = 0.68

		rpm_norm = clampf(0.18 + raw_rpm * 0.78 + throttle_in * 0.05, 0.15, 1.0)

	# Boost & drift FX
	if boost_timer > 0.0:
		boost_timer = maxf(0.0, boost_timer - delta)
	_boost_particles.emitting = boost_timer > 0.0

	var avg_lat_slip: float = lateral_slip_total / maxf(1.0, float(grounded_wheels))
	is_drifting = grounded_wheels >= 2 and speed_mps > 7.0 and avg_lat_slip > 3.6
	_drift_particles.emitting = is_drifting

	# Flipped detection
	is_flipped = basis_y.y < 0.25 and speed_mps < 8.5
	if is_flipped != _prev_flipped:
		_prev_flipped = is_flipped
		flipped_state_changed.emit(is_flipped)

	# Update procedural engine synth
	AudioSynth.update_engine(rpm_norm, throttle_in, speed_kmh, is_drifting, is_grounded)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _make_mat(
	col: Color,
	roughness: float = 0.5,
	metallic: float = 0.0,
	emission_col: Color = Color.BLACK,
	emission_energy: float = 0.0
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission_col
		m.emission_energy_multiplier = emission_energy
	return m

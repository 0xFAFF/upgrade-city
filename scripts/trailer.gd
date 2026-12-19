class_name FlatbedTrailer
extends RigidBody3D

## Articulated 2-wheel raycast physics flatbed trailer hitched to the player's car.
## Displays stacked mail boxes or heavy quarry stone boulders and adds real towed mass.

var tow_car: CarController

var _hitch_joint: PinJoint3D
var _wheel_visuals: Array[Node3D] = []
var _cargo_root: Node3D
var _wheel_spin: float = 0.0
var _pending_align: bool = false

const WHEEL_OFFSETS: Array[Vector3] = [
	Vector3(-1.02, 0.0, 0.75),
	Vector3(1.02, 0.0, 0.75),
]
const HITCH_LOCAL := Vector3(0.0, 0.35, -2.55)
const WHEEL_RADIUS: float = 0.36
const REST_LEN: float = 0.48


func setup(p_car: CarController) -> void:
	tow_car = p_car
	collision_layer = 8 # Separate layer so it never self-collides with the tow car
	collision_mask = 1  # Collides with World
	continuous_cd = true
	linear_damp = 0.12
	angular_damp = 0.85
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.08, 0.35)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 0.45, 3.6)
	col.shape = box
	col.position = Vector3(0.0, 0.42, 0.15)
	add_child(col)

	_build_mesh()

	_cargo_root = Node3D.new()
	_cargo_root.name = "TrailerCargo"
	add_child(_cargo_root)

	_snap_behind_car_immediate()
	_create_hitch_joint()

	GameState.cargo_changed.connect(func(_c: int, _mx: int) -> void:
		_update_mass()
		_rebuild_cargo_visuals()
	)
	_update_mass()
	_rebuild_cargo_visuals()


func _exit_tree() -> void:
	if is_instance_valid(_hitch_joint):
		_hitch_joint.queue_free()


func _create_hitch_joint() -> void:
	if is_instance_valid(_hitch_joint):
		_hitch_joint.queue_free()
	_hitch_joint = PinJoint3D.new()
	_hitch_joint.name = "TrailerHitchJoint"
	get_parent().add_child(_hitch_joint)
	_hitch_joint.global_position = tow_car.get_rear_hitch_world_pos()
	_hitch_joint.node_a = tow_car.get_path()
	_hitch_joint.node_b = get_path()


func request_realign() -> void:
	_pending_align = true
	sleeping = false


func _snap_behind_car_immediate() -> void:
	var car_hitch: Vector3 = tow_car.get_rear_hitch_world_pos()
	var back_dir: Vector3 = tow_car.global_transform.basis.z
	back_dir.y = 0.0
	if back_dir.length_squared() < 0.001:
		back_dir = Vector3.BACK
	else:
		back_dir = back_dir.normalized()
	var yaw: float = atan2(back_dir.x, back_dir.z)
	var b := Basis(Vector3.UP, yaw)
	global_transform = Transform3D(b, car_hitch - b * HITCH_LOCAL)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not _pending_align or tow_car == null:
		return
	var car_hitch: Vector3 = tow_car.get_rear_hitch_world_pos()
	var back_dir: Vector3 = tow_car.global_transform.basis.z
	back_dir.y = 0.0
	if back_dir.length_squared() < 0.001:
		back_dir = Vector3.BACK
	else:
		back_dir = back_dir.normalized()
	var yaw: float = atan2(back_dir.x, back_dir.z)
	var b := Basis(Vector3.UP, yaw)
	state.transform = Transform3D(b, car_hitch - b * HITCH_LOCAL)
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO
	_pending_align = false
	call_deferred("_create_hitch_joint")


func _update_mass() -> void:
	mass = 260.0 + GameState.get_trailer_cargo_weight_kg()


func _physics_process(delta: float) -> void:
	var basis_x: Vector3 = global_transform.basis.x
	var basis_y: Vector3 = global_transform.basis.y
	var fwd_dir: Vector3 = -global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var ray_top_pad: float = 0.25
	var ray_len: float = ray_top_pad + REST_LEN + WHEEL_RADIUS

	var fwd_spd: float = linear_velocity.dot(fwd_dir)
	_wheel_spin -= (fwd_spd / WHEEL_RADIUS) * delta

	for i in range(2):
		var local_mount: Vector3 = WHEEL_OFFSETS[i]
		var world_mount: Vector3 = to_global(local_mount)
		var ray_start: Vector3 = world_mount + basis_y * ray_top_pad
		var ray_end: Vector3 = ray_start - basis_y * ray_len

		var q := PhysicsRayQueryParameters3D.create(ray_start, ray_end, 1)
		q.exclude = [get_rid()]
		var res: Dictionary = space.intersect_ray(q)

		if not res.is_empty():
			var hit_pos: Vector3 = res["position"]
			var gn: Vector3 = res["normal"]
			var dist: float = ray_start.distance_to(hit_pos) - ray_top_pad
			var spring_len: float = clampf(dist - WHEEL_RADIUS, 0.0, REST_LEN)
			var comp: float = REST_LEN - spring_len
			_wheel_visuals[i].position = local_mount - Vector3(0.0, spring_len, 0.0)

			var offset: Vector3 = world_mount - global_position
			var w_vel: Vector3 = linear_velocity + angular_velocity.cross(world_mount - to_global(center_of_mass))
			var v_up: float = w_vel.dot(basis_y)
			var f_spring: float = maxf(0.0, 26000.0 * comp - 3200.0 * v_up)
			apply_force(basis_y * f_spring, offset)

			# Lateral tire grip keeps the trailer tracking cleanly behind the car!
			var w_right: Vector3 = (basis_x - gn * basis_x.dot(gn)).normalized()
			var v_lat: float = w_vel.dot(w_right)
			var lat_accel: float = clampf(-v_lat * 10.5, -18.0, 18.0)
			apply_force(w_right * (lat_accel * mass * 0.5), offset)
		else:
			_wheel_visuals[i].position = local_mount - Vector3(0.0, REST_LEN, 0.0)

		_wheel_visuals[i].get_node("Spin").rotation.x = _wheel_spin


func _build_mesh() -> void:
	var steel_mat := _mat(Color(0.24, 0.27, 0.32), 0.65, 0.25)
	var wood_mat := _mat(Color(0.58, 0.42, 0.26), 0.85)
	var rail_mat := _mat(Color(0.92, 0.72, 0.16), 0.45)
	var tail_mat := _mat(Color(0.85, 0.10, 0.10), 0.3, 0.0, Color(0.95, 0.12, 0.10), 0.8)

	# Flatbed steel frame + wooden deck
	_add_box(self, Vector3(2.05, 0.18, 3.45), Vector3(0.0, 0.36, 0.25), steel_mat)
	_add_box(self, Vector3(1.92, 0.08, 3.32), Vector3(0.0, 0.48, 0.25), wood_mat)
	# Side rub-rails & front bulkhead
	_add_box(self, Vector3(0.08, 0.22, 3.45), Vector3(-1.00, 0.56, 0.25), rail_mat)
	_add_box(self, Vector3(0.08, 0.22, 3.45), Vector3(1.00, 0.56, 0.25), rail_mat)
	_add_box(self, Vector3(2.05, 0.32, 0.10), Vector3(0.0, 0.60, -1.44), steel_mat)
	# Tow tongue bar reaching forward to HITCH_LOCAL
	_add_box(self, Vector3(0.18, 0.14, 1.25), Vector3(0.0, 0.35, -2.00), steel_mat)
	# Taillights
	_add_box(self, Vector3(0.32, 0.14, 0.08), Vector3(-0.74, 0.38, 1.98), tail_mat)
	_add_box(self, Vector3(0.32, 0.14, 0.08), Vector3(0.74, 0.38, 1.98), tail_mat)

	# 2 Trailer wheels
	var tire_mat := _mat(Color(0.10, 0.10, 0.12), 0.85)
	var rim_mat := _mat(Color(0.82, 0.84, 0.88), 0.3, 0.5)
	for i in range(2):
		var pivot := Node3D.new()
		pivot.position = WHEEL_OFFSETS[i]
		add_child(pivot)
		var spin := Node3D.new()
		spin.name = "Spin"
		pivot.add_child(spin)

		var tire := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = WHEEL_RADIUS
		cyl.bottom_radius = WHEEL_RADIUS
		cyl.height = 0.26
		cyl.radial_segments = 12
		tire.mesh = cyl
		tire.rotation.z = PI * 0.5
		tire.material_override = tire_mat
		spin.add_child(tire)

		var rim := MeshInstance3D.new()
		var rcyl := CylinderMesh.new()
		rcyl.top_radius = WHEEL_RADIUS * 0.52
		rcyl.bottom_radius = WHEEL_RADIUS * 0.52
		rcyl.height = 0.28
		rcyl.radial_segments = 8
		rim.mesh = rcyl
		rim.rotation.z = PI * 0.5
		rim.material_override = rim_mat
		spin.add_child(rim)
		_wheel_visuals.append(pivot)


func _rebuild_cargo_visuals() -> void:
	for c in _cargo_root.get_children():
		c.queue_free()
	var count: int = GameState.trailer_cargo
	if count <= 0:
		return

	if GameState.active_cargo_type == "stone":
		var stone_mat := _mat(Color(0.56, 0.58, 0.62), 0.90)
		for i in range(mini(count, 6)):
			var pz: float = -0.85 + float(i % 3) * 1.05
			var py: float = 0.88 + float(i / 3) * 0.72
			var rock := _add_box(_cargo_root, Vector3(1.35, 0.68, 0.86), Vector3(0.0, py, pz), stone_mat)
			rock.rotation.y = float((i * 29) % 9 - 4) * 0.05
	else:
		var box_mat := _mat(Color(0.84, 0.66, 0.42), 0.78)
		for i in range(mini(count, 12)):
			var col: int = i % 2
			var row: int = (i / 2) % 3
			var layer: int = i / 6
			var px: float = -0.45 if col == 0 else 0.45
			var pz: float = -0.75 + float(row) * 0.85
			var py: float = 0.74 + float(layer) * 0.42
			_add_box(_cargo_root, Vector3(0.62, 0.38, 0.62), Vector3(px, py, pz), box_mat)


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _mat(
	col: Color,
	rough: float = 0.6,
	metal: float = 0.0,
	em_col: Color = Color.BLACK,
	em_energy: float = 0.0
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if em_energy > 0.0:
		m.emission_enabled = true
		m.emission = em_col
		m.emission_energy_multiplier = em_energy
	return m

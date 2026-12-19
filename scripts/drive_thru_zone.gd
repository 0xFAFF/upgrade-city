class_name DriveThruZone
extends Area3D

## Full-speed drive-thru trigger pad for pickups, dropoffs, car upgrades,
## vehicle swaps, city improvements, speed boosts, and stunt rings.

signal triggered(zone: DriveThruZone, car: CarController)

var zone_type: String = "dropoff"
var zone_id: String = ""
var display_title: String = ""
var base_color: Color = Color(0.2, 0.85, 0.4)
var pad_size: Vector3 = Vector3(7.5, 4.5, 9.0)
var cooldown_sec: float = 0.70
var boost_direction: Vector3 = Vector3.FORWARD
var boost_strength: float = 20.0
var is_express: bool = false
var is_pizza: bool = false
var is_zone_active: bool = true

var _cooldown: float = 0.0
var _pulse_time: float = 0.0
var _pad_mesh: MeshInstance3D
var _pad_mat: StandardMaterial3D
var _border_mat: StandardMaterial3D
var _beacon_mesh: MeshInstance3D
var _beacon_mat: StandardMaterial3D
var _label: Label3D
var _arch_root: Node3D
var _flash_timer: float = 0.0


func setup(params: Dictionary) -> void:
	zone_type = str(params.get("type", "dropoff"))
	zone_id = str(params.get("id", ""))
	display_title = str(params.get("title", ""))
	base_color = params.get("color", Color(0.2, 0.85, 0.4))
	pad_size = params.get("size", Vector3(7.5, 4.5, 9.0))
	cooldown_sec = float(params.get("cooldown", 0.70))
	boost_direction = params.get("boost_dir", Vector3.FORWARD)
	boost_strength = float(params.get("boost_strength", 20.0))

	collision_layer = 0
	collision_mask = 2 # PlayerVehicle only
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = pad_size
	col.shape = box
	col.position = Vector3(0.0, pad_size.y * 0.5, 0.0)
	add_child(col)

	_build_visuals(bool(params.get("has_arch", false)), bool(params.get("has_beacon", true)))
	body_entered.connect(_on_body_entered)

	if zone_type in ["car_upgrade", "vehicle_bay", "city_upgrade", "buy_trailer", "sell_trailer"]:
		GameState.money_changed.connect(func(_m: int, _d: int) -> void: refresh_state())
		GameState.upgrade_purchased.connect(func(_id: String, _lv: int) -> void: refresh_state())
		GameState.vehicle_changed.connect(func(_vid: String) -> void: refresh_state())
		GameState.trailer_changed.connect(func(_has: bool) -> void: refresh_state())
		GameState.city_improved.connect(func(_cid: String) -> void: refresh_state())
		GameState.construction_updated.connect(func(_cid: String) -> void: refresh_state())
		GameState.cargo_changed.connect(func(_c: int, _mx: int) -> void: refresh_state())
		refresh_state()
	elif zone_type in ["pickup", "stone_pickup", "pizza_pickup"]:
		GameState.cargo_changed.connect(func(_c: int, _mx: int) -> void: refresh_state())
		GameState.trailer_changed.connect(func(_has: bool) -> void: refresh_state())
		refresh_state()


func _build_visuals(has_arch: bool, has_beacon: bool) -> void:
	# Glowing road pad
	_pad_mat = StandardMaterial3D.new()
	_pad_mat.albedo_color = Color(base_color.r, base_color.g, base_color.b, 0.34)
	_pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pad_mat.emission_enabled = true
	_pad_mat.emission = base_color
	_pad_mat.emission_energy_multiplier = 0.85
	_pad_mat.roughness = 0.4

	_border_mat = StandardMaterial3D.new()
	_border_mat.albedo_color = base_color
	_border_mat.emission_enabled = true
	_border_mat.emission = base_color
	_border_mat.emission_energy_multiplier = 1.6
	_border_mat.roughness = 0.25

	if zone_type == "stunt_ring":
		# Floating golden hoop in the air
		var torus_mi := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 2.6
		torus.outer_radius = 3.25
		torus.rings = 20
		torus.ring_segments = 10
		torus_mi.mesh = torus
		torus_mi.rotation.x = PI * 0.5
		torus_mi.position = Vector3(0.0, pad_size.y * 0.5, 0.0)
		torus_mi.material_override = _border_mat
		add_child(torus_mi)
		_pad_mesh = torus_mi
	else:
		_pad_mesh = MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(pad_size.x, 0.07, pad_size.z)
		_pad_mesh.mesh = pm
		_pad_mesh.position = Vector3(0.0, 0.04, 0.0)
		_pad_mesh.material_override = _pad_mat
		_pad_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_pad_mesh)

		# Crisp glowing border strips
		var bt: float = 0.28
		var bh: float = 0.10
		var half_x: float = pad_size.x * 0.5
		var half_z: float = pad_size.z * 0.5
		_add_strip(Vector3(pad_size.x, bh, bt), Vector3(0.0, 0.06, -half_z))
		_add_strip(Vector3(pad_size.x, bh, bt), Vector3(0.0, 0.06, half_z))
		_add_strip(Vector3(bt, bh, pad_size.z), Vector3(-half_x, 0.06, 0.0))
		_add_strip(Vector3(bt, bh, pad_size.z), Vector3(half_x, 0.06, 0.0))

		if zone_type == "speed_boost":
			# Trackmania-style glowing forward chevrons
			for k in range(-1, 2):
				var chev := MeshInstance3D.new()
				var prism := PrismMesh.new()
				prism.size = Vector3(pad_size.x * 0.62, 1.3, 0.12)
				chev.mesh = prism
				chev.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
				chev.position = Vector3(0.0, 0.09, float(k) * 2.1)
				chev.material_override = _border_mat
				chev.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(chev)

	# Overhead drive-thru arch (wide clearance so Box Truck flies right through)
	if has_arch:
		_arch_root = Node3D.new()
		add_child(_arch_root)
		var pillar_x: float = pad_size.x * 0.5 + 0.35
		var arch_h: float = 4.9
		var metal_mat := StandardMaterial3D.new()
		metal_mat.albedo_color = Color(0.18, 0.22, 0.28)
		metal_mat.roughness = 0.55

		for sx in [-1.0, 1.0]:
			var pil := MeshInstance3D.new()
			var pmesh := BoxMesh.new()
			pmesh.size = Vector3(0.38, arch_h, 0.38)
			pil.mesh = pmesh
			pil.position = Vector3(sx * pillar_x, arch_h * 0.5, 0.0)
			pil.material_override = metal_mat
			_arch_root.add_child(pil)

		var beam := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(pillar_x * 2.0 + 0.5, 0.52, 0.52)
		beam.mesh = bmesh
		beam.position = Vector3(0.0, arch_h, 0.0)
		beam.material_override = _border_mat
		_arch_root.add_child(beam)

	# Tall vertical translucent beacon beam for instant city-wide readability
	if has_beacon:
		_beacon_mat = StandardMaterial3D.new()
		_beacon_mat.albedo_color = Color(base_color.r, base_color.g, base_color.b, 0.16)
		_beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_beacon_mat.emission_enabled = true
		_beacon_mat.emission = base_color
		_beacon_mat.emission_energy_multiplier = 1.1
		_beacon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

		_beacon_mesh = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.55
		cyl.bottom_radius = 1.35
		cyl.height = 18.0
		cyl.radial_segments = 12
		_beacon_mesh.mesh = cyl
		_beacon_mesh.position = Vector3(0.0, 9.0, 0.0)
		_beacon_mesh.material_override = _beacon_mat
		_beacon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_beacon_mesh)

	# Floating 3D billboard sign
	if zone_type != "speed_boost":
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 54
		_label.outline_size = 14
		_label.outline_modulate = Color(0.05, 0.08, 0.12, 0.95)
		_label.modulate = Color.WHITE
		_label.pixel_size = 0.014
		_label.position = Vector3(0.0, 6.2 if has_arch else 4.2, 0.0)
		_label.text = display_title
		add_child(_label)


func _add_strip(size: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = _border_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func set_zone_active(active: bool, express_flag: bool = false, pizza_flag: bool = false) -> void:
	is_zone_active = active
	is_express = express_flag
	is_pizza = pizza_flag
	visible = active
	monitoring = active
	if active and zone_type == "dropoff":
		var col: Color = Color(1.0, 0.34, 0.16) if pizza_flag else (Color(1.0, 0.80, 0.15) if express_flag else Color(0.20, 0.92, 0.45))
		_set_visual_color(col, 1.7 if pizza_flag else (1.5 if express_flag else 1.1))
		if _label:
			_label.text = "HOT PIZZA!\nDELIVER FAST!" if pizza_flag else ("GOLD EXPRESS!\n2.5x PAYOUT" if express_flag else "DELIVER MAIL")
			_label.modulate = Color(1.0, 0.72, 0.40) if pizza_flag else (Color(1.0, 0.92, 0.35) if express_flag else Color(0.75, 1.0, 0.82))


func refresh_state() -> void:
	if zone_type == "pickup":
		var mx: int = GameState.get_max_units_for_type("mail")
		var supply: int = GameState.get_available_mail_supply()
		var cur: int = GameState.cargo if GameState.active_cargo_type == "mail" else 0
		var need_mail: bool = cur < mx
		_set_visual_color(Color(0.20, 0.65, 1.0), 1.4 if need_mail else 0.5)
		if _beacon_mesh:
			_beacon_mesh.visible = cur == 0
		if _label:
			_label.text = "POST OFFICE (Supply: %d)\nPICKUP MAIL (%d/%d)" % [supply, cur, mx] if need_mail else "POST OFFICE (Supply: %d)\nMAIL FULL (%d/%d)" % [supply, cur, mx]
			_label.modulate = Color(0.65, 0.90, 1.0) if need_mail else Color(0.75, 0.82, 0.90)
	elif zone_type == "pizza_pickup":
		var on_pizza: bool = GameState.active_cargo_type == "pizza" and GameState.cargo > 0
		_set_visual_color(Color(1.0, 0.36, 0.16), 0.7 if on_pizza else 1.5)
		if _beacon_mesh:
			_beacon_mesh.visible = not on_pizza
		if _label:
			_label.text = "PIZZA PARLOR\nORDER IN PROGRESS" if on_pizza else "PIZZA PARLOR\nHOT PIZZA DELIVERY"
			_label.modulate = Color(1.0, 0.82, 0.50) if not on_pizza else Color(0.85, 0.78, 0.72)
	elif zone_type == "stone_pickup":
		var mx: int = GameState.get_max_units_for_type("stone")
		var cur: int = GameState.cargo if GameState.active_cargo_type == "stone" else 0
		var need_stone: bool = cur < mx
		_set_visual_color(Color(0.82, 0.72, 0.42), 1.3 if need_stone else 0.5)
		if _beacon_mesh:
			_beacon_mesh.visible = true
		if _label:
			_label.text = "STONE QUARRY\nPICKUP STONE (%d/%d)" % [cur, mx] if need_stone else "STONE QUARRY\nSTONE FULL (%d/%d)" % [cur, mx]
			_label.modulate = Color(0.98, 0.92, 0.70) if need_stone else Color(0.78, 0.80, 0.84)
	elif zone_type == "buy_trailer":
		if GameState.has_trailer:
			_set_visual_color(Color(0.32, 0.68, 0.88), 0.5)
			if _beacon_mesh:
				_beacon_mesh.visible = false
			if _label:
				_label.text = "FLATBED TRAILER\nATTACHED"
				_label.modulate = Color(0.72, 0.92, 1.0)
		else:
			var afford: bool = GameState.can_afford(GameConfig.TRAILER_COST)
			_set_visual_color(Color(0.24, 0.95, 0.48) if afford else Color(0.62, 0.65, 0.72), 1.5 if afford else 0.5)
			if _beacon_mesh:
				_beacon_mesh.visible = afford
			if _label:
				_label.text = "BUY TRAILER (+6 LOAD)\n$%d" % GameConfig.TRAILER_COST
				_label.modulate = Color(0.55, 1.0, 0.68) if afford else Color(0.86, 0.88, 0.92)
	elif zone_type == "sell_trailer":
		var can_sell: bool = GameState.has_trailer
		_set_visual_color(Color(0.98, 0.66, 0.20) if can_sell else Color(0.45, 0.48, 0.54), 1.3 if can_sell else 0.35)
		if _beacon_mesh:
			_beacon_mesh.visible = can_sell
		if _label:
			_label.text = "SELL TRAILER\n+$%d REFUND" % GameConfig.TRAILER_COST if can_sell else "SELL TRAILER\n(NO TRAILER)"
			_label.modulate = Color(1.0, 0.88, 0.45) if can_sell else Color(0.74, 0.76, 0.80)
	elif zone_type == "car_upgrade":
		var cfg: Dictionary = GameConfig.CAR_UPGRADES[zone_id]
		var lv: int = int(GameState.upgrade_levels[zone_id])
		var max_lv: int = int(cfg["max_level"])
		if lv >= max_lv:
			_set_visual_color(Color(0.96, 0.82, 0.22), 0.7)
			if _beacon_mesh:
				_beacon_mesh.visible = false
			if _label:
				_label.text = "%s\nMAXED (Lv.%d)" % [cfg["short"], lv]
				_label.modulate = Color(1.0, 0.92, 0.45)
		else:
			var cost: int = GameState.get_upgrade_cost(zone_id)
			var afford: bool = GameState.can_afford(cost)
			var col: Color = Color(0.22, 0.95, 0.48) if afford else Color(0.55, 0.60, 0.70)
			_set_visual_color(col, 1.5 if afford else 0.45)
			if _beacon_mesh:
				_beacon_mesh.visible = afford
			if _label:
				_label.text = "%s Lv.%d\n$%d" % [cfg["short"], lv + 1, cost]
				_label.modulate = Color(0.55, 1.0, 0.68) if afford else Color(0.86, 0.88, 0.92)
	elif zone_type == "vehicle_bay":
		var cfg: Dictionary = GameConfig.VEHICLES[zone_id]
		var unlocked: bool = bool(GameState.unlocked_vehicles[zone_id])
		var active_now: bool = GameState.active_vehicle_id == zone_id
		if active_now:
			_set_visual_color(Color(0.25, 0.72, 1.0), 0.6)
			if _beacon_mesh:
				_beacon_mesh.visible = false
			if _label:
				_label.text = "%s\nEQUIPPED" % cfg["name"]
				_label.modulate = Color(0.70, 0.92, 1.0)
		elif unlocked:
			_set_visual_color(Color(0.30, 0.88, 0.95), 1.1)
			if _beacon_mesh:
				_beacon_mesh.visible = false
			if _label:
				_label.text = "%s\nDRIVE TO SWAP" % cfg["name"]
				_label.modulate = Color(0.75, 0.98, 1.0)
		else:
			var cost: int = int(cfg["cost"])
			var afford: bool = GameState.can_afford(cost)
			_set_visual_color(Color(0.25, 0.95, 0.45) if afford else Color(0.88, 0.42, 0.24), 1.5 if afford else 0.55)
			if _beacon_mesh:
				_beacon_mesh.visible = afford
			if _label:
				_label.text = "BUY %s\n$%d" % [cfg["name"], cost]
				_label.modulate = Color(0.55, 1.0, 0.68) if afford else Color(1.0, 0.82, 0.70)
	elif zone_type == "city_upgrade":
		var cfg: Dictionary = GameConfig.CITY_IMPROVEMENTS[zone_id]
		var st: String = GameState.get_city_state(zone_id)
		var stone_req: int = int(cfg["stone_cost"])
		if st == "built":
			_set_visual_color(Color(0.22, 0.82, 0.98), 0.45)
			if _beacon_mesh:
				_beacon_mesh.visible = false
			if _label:
				_label.text = "%s\nBUILT!" % cfg["short"]
				_label.modulate = Color(0.70, 0.95, 1.0)
		elif st == "under_construction":
			var have_stone: int = int(GameState.city_stone_delivered[zone_id])
			var carrying_stone: bool = GameState.active_cargo_type == "stone" and GameState.cargo > 0
			_set_visual_color(Color(0.98, 0.58, 0.14) if not carrying_stone else Color(0.28, 0.96, 0.48), 1.7)
			if _beacon_mesh:
				_beacon_mesh.visible = true
			if _label:
				_label.text = "BUILD %s\nSTONE: %d / %d" % [cfg["short"], have_stone, stone_req]
				_label.modulate = Color(1.0, 0.90, 0.45)
		else:
			var req: String = str(cfg.get("requires", ""))
			if not req.is_empty() and not bool(GameState.city_improvements.get(req, false)):
				_set_visual_color(Color(0.40, 0.42, 0.48), 0.35)
				if _beacon_mesh:
					_beacon_mesh.visible = false
				if _label:
					_label.text = "%s\nLOCKED (REQUIRES LV.2)" % cfg["short"]
					_label.modulate = Color(0.72, 0.74, 0.80)
			else:
				var cost: int = int(cfg["cost"])
				var afford: bool = GameState.can_afford(cost)
				_set_visual_color(Color(1.0, 0.82, 0.16) if afford else Color(0.60, 0.62, 0.72), 1.7 if afford else 0.45)
				if _beacon_mesh:
					_beacon_mesh.visible = afford
				if _label:
					_label.text = "CITY: %s\n$%d + %d STONE" % [cfg["short"], cost, stone_req]
					_label.modulate = Color(1.0, 0.94, 0.48) if afford else Color(0.88, 0.90, 0.94)


func _set_visual_color(col: Color, energy: float) -> void:
	base_color = col
	if _pad_mat:
		_pad_mat.albedo_color = Color(col.r, col.g, col.b, 0.34)
		_pad_mat.emission = col
		_pad_mat.emission_energy_multiplier = energy * 0.75
	if _border_mat:
		_border_mat.albedo_color = col
		_border_mat.emission = col
		_border_mat.emission_energy_multiplier = energy * 1.25
	if _beacon_mat:
		_beacon_mat.albedo_color = Color(col.r, col.g, col.b, 0.16)
		_beacon_mat.emission = col


func pulse_flash() -> void:
	_flash_timer = 0.32


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	_pulse_time += delta
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _border_mat:
			_border_mat.emission_energy_multiplier = 3.8
	elif _border_mat:
		var wave: float = 1.0 + 0.22 * sin(_pulse_time * 4.5)
		_border_mat.emission_energy_multiplier = 1.35 * wave

	if zone_type == "stunt_ring" and _pad_mesh:
		_pad_mesh.rotation.y += delta * 1.2


func _on_body_entered(body: Node3D) -> void:
	if not is_zone_active or _cooldown > 0.0:
		return
	if body is CarController:
		_cooldown = cooldown_sec
		pulse_flash()
		triggered.emit(self, body as CarController)

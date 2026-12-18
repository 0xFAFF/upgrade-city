class_name DeliveryManager
extends Node3D

## Coordinates postal delivery routes, active dropoff houses, drive-thru handling,
## flying mail parcel FX, and automatic/manual waypoint guidance.

signal popup_spawned(text: String, color: Color)

var town: TownBuilder
var car: CarController
var camera: ChaseCamera

var _active_indices: Array[int] = []
var _flying_parcels: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func setup(p_town: TownBuilder, p_car: CarController, p_cam: ChaseCamera) -> void:
	town = p_town
	car = p_car
	camera = p_cam
	_rng.randomize()

	town.zone_triggered.connect(_on_zone_triggered)
	GameState.vehicle_changed.connect(_on_vehicle_changed)

	# Start with a full load of mail and exact matching dropoff count
	var initial_mail: int = GameState.refill_cargo()
	_spawn_dropoffs(initial_mail)


func _on_vehicle_changed(_vehicle_id: String) -> void:
	# If swapping to a smaller vehicle clamped cargo down, deactivate excess dropoffs
	while _active_indices.size() > GameState.cargo:
		var idx: int = _active_indices.pop_back()
		(town.house_dropoffs[idx]["zone"] as DriveThruZone).set_zone_active(false)
	_sync_map_dropoffs()


func _spawn_dropoffs(count: int) -> void:
	if count <= 0 or town.house_dropoffs.is_empty():
		return

	var candidates: Array[int] = []
	for i in range(town.house_dropoffs.size()):
		if i not in _active_indices:
			candidates.append(i)
	candidates.shuffle()

	var express_enabled: bool = bool(GameState.city_improvements["express_mail"])
	var to_spawn: int = mini(count, candidates.size())
	for _k in range(to_spawn):
		var idx: int = candidates.pop_back()
		var entry: Dictionary = town.house_dropoffs[idx]
		var dz: DriveThruZone = entry["zone"]
		var make_express: bool = express_enabled and (_rng.randf() < 0.34)
		dz.set_zone_active(true, make_express)
		_active_indices.append(idx)

	_sync_map_dropoffs()


func _sync_map_dropoffs() -> void:
	GameState.active_dropoff_positions.clear()
	for idx in _active_indices:
		var entry: Dictionary = town.house_dropoffs[idx]
		var dz: DriveThruZone = entry["zone"]
		GameState.active_dropoff_positions.append({
			"pos": entry["pad_pos"],
			"express": dz.is_express,
		})


func _on_zone_triggered(zone: DriveThruZone, triggering_car: CarController) -> void:
	match zone.zone_type:
		"pickup":
			var added: int = GameState.refill_cargo()
			if added > 0:
				_spawn_dropoffs(added)
				AudioSynth.play_pickup(added)
				popup_spawned.emit("LOADED +%d MAIL (%d/%d)" % [added, GameState.cargo, GameState.get_max_load()], Color(0.45, 0.85, 1.0))
			else:
				AudioSynth.play_blip(360.0, 0.06)

		"dropoff":
			if GameState.cargo <= 0:
				AudioSynth.play_denied()
				popup_spawned.emit("OUT OF MAIL! Hit Post Office", Color(1.0, 0.50, 0.35))
				return
			var res: Dictionary = GameState.consume_one_cargo(zone.is_express)
			if bool(res["delivered"]):
				var payout: int = int(res["payout"])
				var route_bonus: int = int(res["route_bonus"])
				var streak: int = int(res["streak"])
				AudioSynth.play_delivery(streak, zone.is_express)
				_launch_mail_parcel(triggering_car.global_position, zone)

				var prefix: String = "GOLD EXPRESS " if zone.is_express else ""
				var col: Color = Color(1.0, 0.88, 0.25) if zone.is_express else Color(0.35, 1.0, 0.55)
				popup_spawned.emit("%s+$%d" % [prefix, payout], col)

				if route_bonus > 0:
					AudioSynth.play_upgrade()
					popup_spawned.emit("ROUTE COMPLETE! +$%d BONUS" % route_bonus, Color(1.0, 0.88, 0.24))

				# Deactivate this house — new destinations only spawn when picking up more mail
				zone.set_zone_active(false)
				for i in range(town.house_dropoffs.size()):
					if town.house_dropoffs[i]["zone"] == zone:
						_active_indices.erase(i)
						break
				_sync_map_dropoffs()

		"car_upgrade":
			if GameState.is_upgrade_maxed(zone.zone_id):
				AudioSynth.play_blip(640.0, 0.06)
				return
			var cost: int = GameState.get_upgrade_cost(zone.zone_id)
			if GameState.try_buy_upgrade(zone.zone_id):
				AudioSynth.play_upgrade()
				var cfg: Dictionary = GameConfig.CAR_UPGRADES[zone.zone_id]
				popup_spawned.emit("UPGRADED %s Lv.%d!" % [cfg["short"], GameState.upgrade_levels[zone.zone_id]], cfg["color"])
				if camera:
					camera.add_shake(0.14)
			else:
				AudioSynth.play_denied()
				popup_spawned.emit("Need $%d for %s" % [cost, GameConfig.CAR_UPGRADES[zone.zone_id]["short"]], Color(1.0, 0.45, 0.40))

		"vehicle_bay":
			var status: String = GameState.try_buy_or_equip_vehicle(zone.zone_id)
			var cfg: Dictionary = GameConfig.VEHICLES[zone.zone_id]
			match status:
				"purchased":
					AudioSynth.play_city_upgrade()
					popup_spawned.emit("UNLOCKED %s!" % cfg["name"], cfg["accent"])
					if camera:
						camera.add_shake(0.22)
				"equipped":
					AudioSynth.play_upgrade()
					popup_spawned.emit("SWAPPED TO %s" % cfg["name"], Color(0.55, 0.92, 1.0))
				"insufficient":
					AudioSynth.play_denied()
					popup_spawned.emit("Need $%d for %s" % [cfg["cost"], cfg["name"]], Color(1.0, 0.45, 0.40))

		"city_upgrade":
			if bool(GameState.city_improvements[zone.zone_id]):
				return
			var cfg: Dictionary = GameConfig.CITY_IMPROVEMENTS[zone.zone_id]
			if GameState.try_buy_city_improvement(zone.zone_id):
				AudioSynth.play_city_upgrade()
				popup_spawned.emit("BUILT %s!" % cfg["name"], cfg["color"])
				if camera:
					camera.add_shake(0.32)
			else:
				AudioSynth.play_denied()
				popup_spawned.emit("Need $%d for %s" % [cfg["cost"], cfg["short"]], Color(1.0, 0.45, 0.40))

		"stunt_ring":
			GameState.add_money(35, true)
			AudioSynth.play_delivery(4, true)
			triggering_car.apply_boost(-triggering_car.global_transform.basis.z, 10.0)
			popup_spawned.emit("STUNT RING! +$35", Color(1.0, 0.86, 0.20))
			if camera:
				camera.add_shake(0.18)


func _launch_mail_parcel(from_pos: Vector3, zone: DriveThruZone) -> void:
	var target_pos: Vector3 = zone.global_position + Vector3(0.0, 2.2, 0.0)
	for entry in town.house_dropoffs:
		if entry["zone"] == zone:
			target_pos = entry["house_pos"]
			break

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.55, 0.40, 0.55)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.22) if zone.is_express else Color(0.88, 0.68, 0.44)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 0.55
	mi.material_override = mat
	mi.position = from_pos + Vector3(0.0, 1.5, 0.0)
	add_child(mi)

	_flying_parcels.append({
		"node": mi,
		"start": from_pos + Vector3(0.0, 1.5, 0.0),
		"end": target_pos,
		"t": 0.0,
		"dur": 0.42,
	})


func _process(delta: float) -> void:
	# Animate flying delivered mail parcels in a juicy arc into the house!
	for i in range(_flying_parcels.size() - 1, -1, -1):
		var p: Dictionary = _flying_parcels[i]
		p["t"] = float(p["t"]) + delta
		var u: float = clampf(float(p["t"]) / float(p["dur"]), 0.0, 1.0)
		var node: MeshInstance3D = p["node"]
		var pos: Vector3 = Vector3(p["start"]).lerp(Vector3(p["end"]), u)
		pos.y += sin(u * PI) * 4.2
		node.position = pos
		node.rotation += Vector3(6.0, 9.0, 4.0) * delta
		node.scale = Vector3.ONE * (1.0 - u * 0.4)
		if u >= 1.0:
			node.queue_free()
			_flying_parcels.remove_at(i)

	# Update 3D waypoint arrow above the car
	if car == null:
		return

	if GameState.manual_waypoint_pos != Vector3.INF:
		if car.global_position.distance_to(GameState.manual_waypoint_pos) < 11.0:
			GameState.clear_manual_waypoint()
		else:
			car.update_waypoint_indicator(GameState.manual_waypoint_pos, GameState.manual_waypoint_color, true)
			return

	if GameState.cargo <= 0:
		car.update_waypoint_indicator(GameState.post_office_pos, Color(0.25, 0.72, 1.0), true)
		return

	# Point toward nearest active dropoff house
	var best_pos: Vector3 = Vector3.ZERO
	var best_dist: float = INF
	var best_express: bool = false
	for idx in _active_indices:
		var entry: Dictionary = town.house_dropoffs[idx]
		var ppos: Vector3 = entry["pad_pos"]
		var d: float = car.global_position.distance_squared_to(ppos)
		if d < best_dist:
			best_dist = d
			best_pos = ppos
			best_express = (entry["zone"] as DriveThruZone).is_express

	if best_dist < INF:
		var col: Color = Color(1.0, 0.84, 0.16) if best_express else Color(0.24, 0.96, 0.48)
		car.update_waypoint_indicator(best_pos, col, true)
	else:
		car.update_waypoint_indicator(Vector3.ZERO, Color.WHITE, false)

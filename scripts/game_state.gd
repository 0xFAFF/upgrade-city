extends Node

## Global persistent session state: economy, cargo, upgrades, vehicles, city progress, and stats.

signal money_changed(new_money: int, delta: int)
signal cargo_changed(current_cargo: int, max_cargo: int)
signal upgrade_purchased(upgrade_id: String, new_level: int)
signal vehicle_changed(vehicle_id: String)
signal trailer_changed(has_trailer: bool)
signal city_improved(improvement_id: String)
signal construction_updated(improvement_id: String)
signal stats_updated()
signal tuning_changed()
signal notification_pushed(text: String, color: Color)
signal waypoint_changed(world_pos: Vector3, label: String, color: Color)

var money: int = 30
var total_earned: int = 0
var active_cargo_type: String = "mail" # "mail", "stone", or "pizza"
var car_cargo: int = 0                 # units in car
var trailer_cargo: int = 0             # units on trailer
var cargo: int = 0                     # total units (car_cargo + trailer_cargo)
var has_trailer: bool = false
var total_deliveries: int = 0
var town_power: float = 1.0
var town_level: int = 1
var route_mail_amount: int = 0
var pizza_time_remaining: float = 0.0
var pizza_time_max: float = 0.0

var active_vehicle_id: String = "hatchback"
var vehicle_params: Dictionary = {}
var unlocked_vehicles: Dictionary = {
	"hatchback": true,
	"truck": false,
	"racecar": false,
}

var upgrade_levels: Dictionary = {
	"mail_supply": 0,
	"top_speed": 0,
	"top_gear": 0,
	"acceleration": 0,
	"handling": 0,
	"grip": 0,
	"max_load": 0,
	"power": 0,
}

# City improvement state: "locked" -> "under_construction" -> "built"
var city_improvements: Dictionary = {
	"town_level_2": false,
	"town_level_3": false,
	"hillside": false,
	"express_mail": false,
	"stunt_ramps": false,
}
var city_construction_started: Dictionary = {
	"town_level_2": false,
	"town_level_3": false,
	"hillside": false,
	"express_mail": false,
	"stunt_ramps": false,
}
var city_stone_delivered: Dictionary = {
	"town_level_2": 0,
	"town_level_3": 0,
	"hillside": 0,
	"express_mail": 0,
	"stunt_ramps": 0,
}

# Rolling $/min tracking and speedrun records
var _earning_events: Array[Dictionary] = [] # {time: float, amount: int}
var elapsed_time: float = 0.0
var current_money_per_min: float = 0.0
var best_money_per_min: float = 0.0

# Delivery timing & streak
var last_delivery_time: float = -999.0
var streak_count: int = 0
var best_delivery_split: float = INF
var last_pickup_time: float = -999.0
var trip_deliveries: int = 0
var best_trip_time: float = INF

# Manual waypoint pinned from Map (Vector3.INF when cleared)
var manual_waypoint_pos: Vector3 = Vector3.INF
var manual_waypoint_label: String = ""
var manual_waypoint_color: Color = Color.YELLOW

# Registry of world points for the Map overlay
var map_zones: Array[Dictionary] = []
var active_dropoff_positions: Array[Dictionary] = []
var post_office_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	vehicle_params = GameConfig.VEHICLES.duplicate(true)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	elapsed_time += delta
	_recompute_money_per_min()


func _recompute_money_per_min() -> void:
	var window_sec: float = 60.0
	var cutoff: float = elapsed_time - window_sec
	while not _earning_events.is_empty() and float(_earning_events[0]["time"]) < cutoff:
		_earning_events.pop_front()
	var sum: int = 0
	for ev in _earning_events:
		sum += int(ev["amount"])
	var denom: float = maxf(10.0, minf(window_sec, elapsed_time))
	current_money_per_min = (float(sum) / denom) * 60.0
	if elapsed_time >= 12.0 and current_money_per_min > best_money_per_min:
		best_money_per_min = current_money_per_min


func get_vehicle_cfg(vehicle_id: String = "") -> Dictionary:
	var vid: String = active_vehicle_id if vehicle_id.is_empty() else vehicle_id
	if vehicle_params.is_empty():
		vehicle_params = GameConfig.VEHICLES.duplicate(true)
	return vehicle_params[vid]


func set_vehicle_param(key: String, value: float, vehicle_id: String = "") -> void:
	var cfg: Dictionary = get_vehicle_cfg(vehicle_id)
	cfg[key] = value
	tuning_changed.emit()


func reset_vehicle_params(vehicle_id: String = "") -> void:
	var vid: String = active_vehicle_id if vehicle_id.is_empty() else vehicle_id
	vehicle_params[vid] = GameConfig.VEHICLES[vid].duplicate(true)
	tuning_changed.emit()


func export_vehicle_tuning_text(vehicle_id: String = "") -> String:
	var cfg: Dictionary = get_vehicle_cfg(vehicle_id)
	var keys: Array[String] = [
		"top_speed", "acceleration", "handling", "grip",
		"static_friction", "dynamic_friction", "rear_throttle_slip",
		"breakaway_angle", "regrip_angle", "breakaway_lat_speed", "regrip_lat_speed",
		"max_steer_low", "max_steer_high", "steer_rate_low", "steer_rate_high",
		"yaw_assist", "com_height", "com_z", "anti_roll", "mass",
	]
	var lines: Array[String] = ["%s tuning:" % cfg["name"]]
	for k in keys:
		lines.append("  %s: %.2f" % [k, float(cfg[k])])
	return "\n".join(lines)


func get_available_mail_supply() -> int:
	return 3 + int(upgrade_levels["mail_supply"])


func get_car_max_load() -> int:
	var base_load: int = int(get_vehicle_cfg()["max_load"])
	return base_load + int(upgrade_levels["max_load"])


func get_trailer_max_load() -> int:
	return GameConfig.TRAILER_MAX_LOAD if has_trailer else 0


func get_max_load() -> int:
	return get_car_max_load() + get_trailer_max_load()


func get_max_units_for_type(cargo_type: String) -> int:
	var unit_sz: int = int(GameConfig.CARGO_TYPES[cargo_type]["load_size"])
	var car_units: int = get_car_max_load() / unit_sz
	var tr_units: int = get_trailer_max_load() / unit_sz
	var total_cap: int = car_units + tr_units
	if cargo_type == "mail":
		return mini(total_cap, get_available_mail_supply())
	return total_cap


func get_total_cargo_weight_kg() -> float:
	var unit_w: float = float(GameConfig.CARGO_TYPES.get(active_cargo_type, GameConfig.CARGO_TYPES["mail"])["weight_kg"])
	var w: float = float(cargo) * unit_w
	if has_trailer:
		w += 180.0 # empty flatbed trailer tare weight
	return w


func get_car_cargo_weight_kg() -> float:
	var unit_w: float = float(GameConfig.CARGO_TYPES.get(active_cargo_type, GameConfig.CARGO_TYPES["mail"])["weight_kg"])
	return float(car_cargo) * unit_w


func get_trailer_cargo_weight_kg() -> float:
	var unit_w: float = float(GameConfig.CARGO_TYPES.get(active_cargo_type, GameConfig.CARGO_TYPES["mail"])["weight_kg"])
	return float(trailer_cargo) * unit_w


func get_effective_top_speed() -> float:
	var base: float = float(get_vehicle_cfg()["top_speed"])
	return base * (1.0 + 0.12 * float(upgrade_levels["top_speed"]) + 0.08 * float(upgrade_levels["top_gear"]))


func get_effective_acceleration() -> float:
	var base: float = float(get_vehicle_cfg()["acceleration"])
	return base * (1.0 + 0.15 * float(upgrade_levels["acceleration"]))


func get_effective_handling() -> float:
	var base: float = float(get_vehicle_cfg()["handling"])
	return base * (1.0 + 0.12 * float(upgrade_levels["handling"]))


func get_effective_grip() -> float:
	var base: float = float(get_vehicle_cfg()["grip"])
	return base * (1.0 + 0.14 * float(upgrade_levels["grip"]))


func get_effective_power() -> float:
	var base: float = float(get_vehicle_cfg()["power"])
	return base * (1.0 + 0.28 * float(upgrade_levels["power"]))


func get_effective_max_gears() -> int:
	var base_gears: int = int(get_vehicle_cfg()["max_gears"])
	return mini(8, base_gears + int(upgrade_levels["top_gear"]))


func get_cargo_speed_factor() -> float:
	# All cargo weight slows top speed & acceleration; Engine Torque (power) resists weight penalty.
	var w: float = get_total_cargo_weight_kg()
	if w <= 0.1:
		return 1.0
	var penalty: float = (w / 1000.0) * 0.24 / get_effective_power()
	return clampf(1.0 - penalty, 0.52, 1.0)


func get_cargo_accel_factor() -> float:
	var w: float = get_total_cargo_weight_kg()
	if w <= 0.1:
		return 1.0
	var penalty: float = (w / 1000.0) * 0.34 / get_effective_power()
	return clampf(1.0 - penalty, 0.42, 1.0)


func add_money(amount: int, count_for_rate: bool = true) -> void:
	if amount == 0:
		return
	money += amount
	if amount > 0:
		total_earned += amount
		if count_for_rate:
			_earning_events.append({"time": elapsed_time, "amount": amount})
			_recompute_money_per_min()
	money_changed.emit(money, amount)
	stats_updated.emit()


func can_afford(cost: int) -> bool:
	return money >= cost


func try_spend(cost: int) -> bool:
	if money < cost:
		return false
	money -= cost
	money_changed.emit(money, -cost)
	stats_updated.emit()
	return true


func get_mail_reward(is_express: bool = false) -> int:
	return 25 if is_express else 10


func get_route_completion_bonus(mail_count: int = -1) -> int:
	var n: int = route_mail_amount if mail_count < 0 else mail_count
	if n <= 0:
		n = get_max_units_for_type("mail")
	var exponent: float = town_power * 0.1 + 1.2
	return 15 * int(round(pow(float(n), exponent)))


func get_pizza_current_reward() -> int:
	if pizza_time_remaining <= 0.0:
		return 0
	return int(round(pow(pizza_time_remaining, town_power)))


func start_pizza_job(duration_sec: float) -> void:
	car_cargo = 1
	trailer_cargo = 0
	cargo = 1
	active_cargo_type = "pizza"
	route_mail_amount = 0
	pizza_time_max = duration_sec
	pizza_time_remaining = duration_sec
	cargo_changed.emit(1, 1)


func complete_pizza_job() -> int:
	if active_cargo_type != "pizza" or cargo <= 0 or pizza_time_remaining <= 0.0:
		return 0
	var payout: int = get_pizza_current_reward()
	car_cargo = 0
	trailer_cargo = 0
	cargo = 0
	pizza_time_remaining = 0.0
	pizza_time_max = 0.0
	total_deliveries += 1
	cargo_changed.emit(0, 1)
	add_money(payout, true)
	return payout


func cancel_pizza_job() -> void:
	if active_cargo_type != "pizza":
		return
	car_cargo = 0
	trailer_cargo = 0
	cargo = 0
	pizza_time_remaining = 0.0
	pizza_time_max = 0.0
	cargo_changed.emit(0, 1)


func pickup_cargo(cargo_type: String) -> Dictionary:
	# Starting a new pickup type replaces any other active delivery job.
	# Fills car first, then trailer — never splitting a single unit across car & trailer.
	var switched_job: bool = (active_cargo_type != cargo_type) and (cargo > 0)
	if switched_job:
		car_cargo = 0
		trailer_cargo = 0
		cargo = 0
		route_mail_amount = 0
		pizza_time_remaining = 0.0
		pizza_time_max = 0.0

	active_cargo_type = cargo_type
	var unit_sz: int = int(GameConfig.CARGO_TYPES[cargo_type]["load_size"])
	var car_cap: int = get_car_max_load() / unit_sz
	var tr_cap: int = get_trailer_max_load() / unit_sz
	var prev_total: int = cargo

	var supply_limit: int = get_available_mail_supply() if cargo_type == "mail" else (car_cap + tr_cap)
	car_cargo = mini(car_cap, supply_limit)
	var rem_supply: int = maxi(0, supply_limit - car_cargo)
	trailer_cargo = mini(tr_cap, rem_supply)
	cargo = car_cargo + trailer_cargo
	var added: int = cargo - prev_total

	if cargo_type == "mail" and added > 0:
		route_mail_amount = cargo
		last_pickup_time = elapsed_time
		trip_deliveries = 0

	cargo_changed.emit(cargo, get_max_units_for_type(cargo_type))
	return {"added": added, "switched_job": switched_job, "total": cargo}


func refill_cargo() -> int:
	var res: Dictionary = pickup_cargo("mail")
	return int(res["added"])


func _remove_units(amount: int) -> int:
	# Unload from trailer first, then car
	var left: int = mini(amount, cargo)
	var removed: int = left
	var from_tr: int = mini(left, trailer_cargo)
	trailer_cargo -= from_tr
	left -= from_tr
	var from_car: int = mini(left, car_cargo)
	car_cargo -= from_car
	cargo = car_cargo + trailer_cargo
	return removed


func consume_one_cargo(is_express: bool = false) -> Dictionary:
	if active_cargo_type != "mail" or cargo <= 0:
		return {"delivered": false, "payout": 0, "route_bonus": 0, "streak": 0, "split": 0.0}
	_remove_units(1)
	total_deliveries += 1
	trip_deliveries += 1

	var split: float = elapsed_time - last_delivery_time
	if last_delivery_time > 0.0 and split < 6.0:
		streak_count += 1
		if split < best_delivery_split:
			best_delivery_split = split
	else:
		streak_count = 1
	last_delivery_time = elapsed_time

	var payout: int = get_mail_reward(is_express)
	var route_bonus: int = 0

	if cargo == 0:
		if route_mail_amount > 0:
			route_bonus = get_route_completion_bonus(route_mail_amount)
			route_mail_amount = 0
		if last_pickup_time > 0.0 and trip_deliveries >= 3:
			var trip_time: float = elapsed_time - last_pickup_time
			if trip_time < best_trip_time:
				best_trip_time = trip_time

	cargo_changed.emit(cargo, get_max_units_for_type("mail"))
	add_money(payout + route_bonus, true)
	return {
		"delivered": true,
		"payout": payout,
		"route_bonus": route_bonus,
		"streak": streak_count,
		"split": split,
	}


func try_buy_trailer() -> String:
	if has_trailer:
		return "already_owned"
	if not try_spend(GameConfig.TRAILER_COST):
		return "insufficient"
	has_trailer = true
	trailer_changed.emit(true)
	cargo_changed.emit(cargo, get_max_units_for_type(active_cargo_type))
	notification_pushed.emit("Attached Flatbed Trailer! (+6 Load)", Color(0.35, 0.96, 0.55))
	return "purchased"


func try_sell_trailer() -> bool:
	if not has_trailer:
		return false
	has_trailer = false
	trailer_cargo = 0
	cargo = car_cargo
	add_money(GameConfig.TRAILER_COST, false)
	trailer_changed.emit(false)
	cargo_changed.emit(cargo, get_max_units_for_type(active_cargo_type))
	notification_pushed.emit("Sold Flatbed Trailer (+$%d)" % GameConfig.TRAILER_COST, Color(1.0, 0.84, 0.25))
	return true


func delete_trailer_forfeit() -> bool:
	if not has_trailer:
		return false
	has_trailer = false
	trailer_cargo = 0
	cargo = car_cargo
	trailer_changed.emit(false)
	cargo_changed.emit(cargo, get_max_units_for_type(active_cargo_type))
	notification_pushed.emit("Dropped Trailer (no refund)", Color(1.0, 0.55, 0.35))
	return true


func get_upgrade_cost(upgrade_id: String) -> int:
	return GameConfig.get_upgrade_cost(upgrade_id, int(upgrade_levels[upgrade_id]))


func is_upgrade_maxed(upgrade_id: String) -> bool:
	return int(upgrade_levels[upgrade_id]) >= int(GameConfig.CAR_UPGRADES[upgrade_id]["max_level"])


func try_buy_upgrade(upgrade_id: String) -> bool:
	if is_upgrade_maxed(upgrade_id):
		return false
	var cost: int = get_upgrade_cost(upgrade_id)
	if not try_spend(cost):
		return false
	upgrade_levels[upgrade_id] = int(upgrade_levels[upgrade_id]) + 1
	upgrade_purchased.emit(upgrade_id, int(upgrade_levels[upgrade_id]))
	if upgrade_id in ["max_load", "mail_supply"]:
		cargo_changed.emit(cargo, get_max_units_for_type(active_cargo_type))
	var cfg: Dictionary = GameConfig.CAR_UPGRADES[upgrade_id]
	notification_pushed.emit("%s Lv.%d!" % [cfg["name"], upgrade_levels[upgrade_id]], cfg["color"])
	stats_updated.emit()
	return true


func try_buy_or_equip_vehicle(vehicle_id: String) -> String:
	# Returns "equipped", "purchased", "already_active", or "insufficient"
	if active_vehicle_id == vehicle_id:
		return "already_active"
	var cfg: Dictionary = GameConfig.VEHICLES[vehicle_id]
	var purchased: bool = false
	if not bool(unlocked_vehicles[vehicle_id]):
		var cost: int = int(cfg["cost"])
		if not try_spend(cost):
			return "insufficient"
		unlocked_vehicles[vehicle_id] = true
		purchased = true
	active_vehicle_id = vehicle_id
	var unit_sz: int = int(GameConfig.CARGO_TYPES[active_cargo_type]["load_size"])
	car_cargo = mini(car_cargo, get_car_max_load() / unit_sz)
	cargo = car_cargo + trailer_cargo
	cargo_changed.emit(cargo, get_max_units_for_type(active_cargo_type))
	vehicle_changed.emit(vehicle_id)
	var verb: String = "Unlocked & Equipped" if purchased else "Switched to"
	notification_pushed.emit("%s %s!" % [verb, cfg["name"]], cfg["accent"])
	stats_updated.emit()
	return "purchased" if purchased else "equipped"


func get_city_state(improvement_id: String) -> String:
	if bool(city_improvements[improvement_id]):
		return "built"
	if bool(city_construction_started[improvement_id]):
		return "under_construction"
	return "locked"


func try_buy_city_improvement(improvement_id: String) -> String:
	# Stage 1: pay reduced cash permit -> starts construction & opens stone dropoff
	# Stage 2: deliver stone from Quarry to finish construction!
	var st: String = get_city_state(improvement_id)
	if st == "built":
		return "already_built"
	var cfg: Dictionary = GameConfig.CITY_IMPROVEMENTS[improvement_id]
	var req_id: String = str(cfg.get("requires", ""))
	if not req_id.is_empty() and not bool(city_improvements.get(req_id, false)):
		return "requires_prev"
	var stone_req: int = int(cfg["stone_cost"])
	if st == "locked":
		var cost: int = int(cfg["cost"])
		if not try_spend(cost):
			return "insufficient_money"
		city_construction_started[improvement_id] = true
		construction_updated.emit(improvement_id)
		notification_pushed.emit("PERMIT BOUGHT: Deliver %d Stone for %s!" % [stone_req, cfg["short"]], cfg["color"])
		stats_updated.emit()
		return "started_construction"

	# Under construction: accept stone from car + trailer!
	if active_cargo_type != "stone" or cargo <= 0:
		return "need_stone"
	var delivered_so_far: int = int(city_stone_delivered[improvement_id])
	var remaining: int = stone_req - delivered_so_far
	var to_dump: int = mini(cargo, remaining)
	if to_dump <= 0:
		return "already_built"

	_remove_units(to_dump)
	city_stone_delivered[improvement_id] = delivered_so_far + to_dump
	cargo_changed.emit(cargo, get_max_units_for_type(active_cargo_type))

	if int(city_stone_delivered[improvement_id]) >= stone_req:
		city_improvements[improvement_id] = true
		if improvement_id == "hillside":
			town_power += 0.2
		elif improvement_id == "town_level_2":
			town_level = maxi(town_level, 2)
			town_power += 1.0
		elif improvement_id == "town_level_3":
			town_level = maxi(town_level, 3)
			town_power += 1.0
		city_improved.emit(improvement_id)
		construction_updated.emit(improvement_id)
		notification_pushed.emit("BUILT %s!" % cfg["name"], cfg["color"])
		stats_updated.emit()
		return "completed"

	construction_updated.emit(improvement_id)
	stats_updated.emit()
	return "delivered_stone"


func set_manual_waypoint(pos: Vector3, label: String, color: Color) -> void:
	manual_waypoint_pos = pos
	manual_waypoint_label = label
	manual_waypoint_color = color
	waypoint_changed.emit(pos, label, color)


func clear_manual_waypoint() -> void:
	manual_waypoint_pos = Vector3.INF
	manual_waypoint_label = ""
	waypoint_changed.emit(Vector3.INF, "", Color.WHITE)


func register_map_zone(info: Dictionary) -> void:
	map_zones.append(info)

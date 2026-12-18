extends Node

## Global persistent session state: economy, cargo, upgrades, vehicles, city progress, and stats.

signal money_changed(new_money: int, delta: int)
signal cargo_changed(current_cargo: int, max_cargo: int)
signal upgrade_purchased(upgrade_id: String, new_level: int)
signal vehicle_changed(vehicle_id: String)
signal city_improved(improvement_id: String)
signal stats_updated()
signal tuning_changed()
signal notification_pushed(text: String, color: Color)
signal waypoint_changed(world_pos: Vector3, label: String, color: Color)

var money: int = 30
var total_earned: int = 0
var cargo: int = 0
var total_deliveries: int = 0
var town_power: float = 1.0
var route_mail_amount: int = 0

var active_vehicle_id: String = "hatchback"
var vehicle_params: Dictionary = {}
var unlocked_vehicles: Dictionary = {
	"hatchback": true,
	"truck": false,
	"racecar": false,
}

var upgrade_levels: Dictionary = {
	"top_speed": 0,
	"top_gear": 0,
	"acceleration": 0,
	"handling": 0,
	"grip": 0,
	"max_load": 0,
	"power": 0,
}

var city_improvements: Dictionary = {
	"hillside": false,
	"express_mail": false,
	"stunt_ramps": false,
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
		"max_steer_low", "max_steer_high", "steer_rate_low", "steer_rate_high",
		"drift_rear_grip", "yaw_assist",
		"com_height", "anti_roll", "mass",
	]
	var lines: Array[String] = ["%s tuning:" % cfg["name"]]
	for k in keys:
		lines.append("  %s: %.2f" % [k, float(cfg[k])])
	return "\n".join(lines)


func get_max_load() -> int:
	var base_load: int = int(get_vehicle_cfg()["max_load"])
	return base_load + int(upgrade_levels["max_load"])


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
	# Carrying cargo slightly slows lighter/weaker cars; upgrading Power eliminates most of the penalty.
	if cargo <= 0:
		return 1.0
	var penalty: float = float(cargo) * 0.022 / get_effective_power()
	return clampf(1.0 - penalty, 0.68, 1.0)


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
		n = get_max_load()
	return 15 * int(round(pow(float(n), town_power)))


func refill_cargo() -> int:
	var max_l: int = get_max_load()
	var added: int = max_l - cargo
	if added <= 0:
		return 0
	cargo = max_l
	route_mail_amount = cargo
	last_pickup_time = elapsed_time
	trip_deliveries = 0
	cargo_changed.emit(cargo, max_l)
	return added


func consume_one_cargo(is_express: bool = false) -> Dictionary:
	if cargo <= 0:
		return {"delivered": false, "payout": 0, "route_bonus": 0, "streak": 0, "split": 0.0}
	cargo -= 1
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

	cargo_changed.emit(cargo, get_max_load())
	add_money(payout + route_bonus, true)
	return {
		"delivered": true,
		"payout": payout,
		"route_bonus": route_bonus,
		"streak": streak_count,
		"split": split,
	}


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
	if upgrade_id == "max_load":
		cargo_changed.emit(cargo, get_max_load())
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
	cargo = mini(cargo, get_max_load())
	cargo_changed.emit(cargo, get_max_load())
	vehicle_changed.emit(vehicle_id)
	var verb: String = "Unlocked & Equipped" if purchased else "Switched to"
	notification_pushed.emit("%s %s!" % [verb, cfg["name"]], cfg["accent"])
	stats_updated.emit()
	return "purchased" if purchased else "equipped"


func try_buy_city_improvement(improvement_id: String) -> bool:
	if bool(city_improvements[improvement_id]):
		return false
	var cfg: Dictionary = GameConfig.CITY_IMPROVEMENTS[improvement_id]
	var cost: int = int(cfg["cost"])
	if not try_spend(cost):
		return false
	city_improvements[improvement_id] = true
	if improvement_id == "hillside":
		town_power += 0.2
	city_improved.emit(improvement_id)
	notification_pushed.emit("CITY UPGRADE: %s!" % cfg["name"], cfg["color"])
	stats_updated.emit()
	return true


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

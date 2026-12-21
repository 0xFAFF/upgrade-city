class_name GameConfig
extends RefCounted

## Central data definitions for vehicles, car upgrades, and city improvements.
## Keeping these declarative makes adding new vehicles, deliveries, and upgrades easy.

const VEHICLES: Dictionary = {
	"hatchback": {
		"id": "hatchback",
		"name": "Mail Hatchback",
		"tagline": "Balanced starter delivery car",
		"cost": 0,
		"color": Color(0.20, 0.52, 0.94),
		"accent": Color(0.98, 0.82, 0.18),
		"top_speed": 31.0,         # m/s (~112 km/h)
		"acceleration": 13.5,      # grounded progressive acceleration
		"handling": 1.0,           # steer responsiveness multiplier
		"grip": 1.0,               # lateral grip multiplier
		"max_load": 3,             # mail capacity
		"power": 1.0,              # resists cargo slowdown
		"mass": 1150.0,
		"com_height": -0.22,       # low & planted
		"com_z": -0.15,            # negative = forward, positive = rear
		"cargo_com_rise": 0.015,   # subtle CoM rise per cargo unit
		"grip_force_y": -0.28,     # tiny roll lever arm -> crisp cornering, won't flip on flat turns
		"chassis_size": Vector3(1.85, 0.72, 3.8),
		"cabin_size": Vector3(1.62, 0.62, 1.95),
		"cabin_offset": Vector3(0.0, 0.60, 0.15),
		"wheel_x": 0.92,
		"wheel_z_front": -1.28,
		"wheel_z_rear": 1.24,
		"wheel_radius": 0.38,
		"rest_length": 0.56,
		"spring_stiffness": 44000.0,
		"spring_damping": 5200.0,
		"anti_roll": 0.58,
		"max_gears": 4,
		"max_steer_low": 58.0,
		"max_steer_high": 19.5,
		"steer_rate_low": 9.0,
		"steer_rate_high": 3.0,
		"static_friction": 1.25,
		"dynamic_friction": 0.84,
		"rear_throttle_slip": 0.40,
		"breakaway_angle": 32.0,
		"regrip_angle": 12.0,
		"breakaway_lat_speed": 11.0,
		"regrip_lat_speed": 5.0,
		"yaw_assist": 0.0,
	},
	"truck": {
		"id": "truck",
		"name": "Box Delivery Truck",
		"tagline": "Huge cargo & torque — watch sharp corners!",
		"cost": 320,
		"color": Color(0.95, 0.96, 0.98),
		"accent": Color(0.90, 0.28, 0.22),
		"top_speed": 27.0,         # m/s (~97 km/h)
		"acceleration": 10.5,
		"handling": 0.80,
		"grip": 0.96,              # high enough to bite and tip!
		"max_load": 9,             # holds 9 mail or 4 stone (2 trucks = 8 stone)
		"power": 1.85,             # hauls heavy loads easily
		"mass": 2400.0,
		"com_height": 0.16,        # heavy & leans hard — flips if you whip loaded corners recklessly
		"com_z": -0.02,            # balanced cargo box for controllable drift transitions
		"cargo_com_rise": 0.012,   # loaded truck gets tippier
		"grip_force_y": -0.22,     # realistic roll lever arm
		"chassis_size": Vector3(2.25, 0.82, 5.2),
		"cabin_size": Vector3(2.28, 1.75, 3.35),
		"cabin_offset": Vector3(0.0, 1.22, 0.75),
		"wheel_x": 1.08,
		"wheel_z_front": -1.78,
		"wheel_z_rear": 1.65,
		"wheel_radius": 0.48,
		"rest_length": 0.68,
		"spring_stiffness": 78000.0,
		"spring_damping": 9200.0,
		"anti_roll": 0.34,         # strong body lean without flipping on every turn
		"max_gears": 5,
		"max_steer_low": 60.0,
		"max_steer_high": 19.5,
		"steer_rate_low": 9.5,
		"steer_rate_high": 2.4,
		"static_friction": 1.35,
		"dynamic_friction": 0.80,
		"rear_throttle_slip": 0.40,
		"breakaway_angle": 26.0,
		"regrip_angle": 12.0,
		"breakaway_lat_speed": 10.5,
		"regrip_lat_speed": 5.0,
		"yaw_assist": 0.0,
		"is_box_truck": true,
	},
	"racecar": {
		"id": "racecar",
		"name": "Turbo Coupe",
		"tagline": "Blistering Trackmania speed, tiny trunk",
		"cost": 650,
		"color": Color(0.95, 0.22, 0.26),
		"accent": Color(0.98, 0.98, 1.0),
		"top_speed": 42.0,         # m/s (~151 km/h)
		"acceleration": 18.5,
		"handling": 1.24,
		"grip": 1.28,
		"max_load": 2,
		"power": 0.85,
		"mass": 980.0,
		"com_height": -0.30,       # glued to the road
		"com_z": 0.0,              # neutral mid-engine balance
		"cargo_com_rise": 0.010,
		"grip_force_y": -0.32,
		"chassis_size": Vector3(1.96, 0.56, 4.15),
		"cabin_size": Vector3(1.54, 0.46, 1.65),
		"cabin_offset": Vector3(0.0, 0.46, 0.22),
		"wheel_x": 0.98,
		"wheel_z_front": -1.36,
		"wheel_z_rear": 1.32,
		"wheel_radius": 0.36,
		"rest_length": 0.48,
		"spring_stiffness": 48000.0,
		"spring_damping": 5600.0,
		"anti_roll": 0.75,
		"max_gears": 6,
		"max_steer_low": 58.0,
		"max_steer_high": 19.5,
		"steer_rate_low": 8.5,
		"steer_rate_high": 3.2,
		"static_friction": 1.45,
		"dynamic_friction": 0.80,
		"rear_throttle_slip": 0.36,
		"breakaway_angle": 32.0,
		"regrip_angle": 11.0,
		"breakaway_lat_speed": 12.0,
		"regrip_lat_speed": 5.5,
		"yaw_assist": 0.0,
		"has_spoiler": true,
	},
}

const VEHICLE_ORDER: Array[String] = ["hatchback", "truck", "racecar"]

const CAR_UPGRADES: Dictionary = {
	"top_speed": {
		"id": "top_speed",
		"name": "Top Speed",
		"short": "SPEED",
		"desc": "+12% top speed",
		"base_cost": 45,
		"cost_scale": 1.65,
		"max_level": 6,
		"color": Color(0.96, 0.34, 0.26),
	},
	"top_gear": {
		"id": "top_gear",
		"name": "Top Gear",
		"short": "GEAR",
		"desc": "+1 top gear & +8% overdrive speed",
		"base_cost": 55,
		"cost_scale": 1.65,
		"max_level": 4,
		"color": Color(0.95, 0.45, 0.72),
	},
	"acceleration": {
		"id": "acceleration",
		"name": "Acceleration",
		"short": "ACCEL",
		"desc": "+15% launch & corner exit punch",
		"base_cost": 40,
		"cost_scale": 1.60,
		"max_level": 6,
		"color": Color(0.98, 0.62, 0.16),
	},
	"handling": {
		"id": "handling",
		"name": "Handling",
		"short": "STEER",
		"desc": "+12% steering response & agility",
		"base_cost": 35,
		"cost_scale": 1.55,
		"max_level": 5,
		"color": Color(0.22, 0.78, 0.92),
	},
	"grip": {
		"id": "grip",
		"name": "Tire Grip",
		"short": "GRIP",
		"desc": "+14% cornering traction (careful in the truck!)",
		"base_cost": 40,
		"cost_scale": 1.58,
		"max_level": 5,
		"color": Color(0.64, 0.40, 0.96),
	},
	"mail_supply": {
		"id": "mail_supply",
		"name": "Post Office Mail Supply",
		"short": "MAIL +",
		"desc": "+1 available mail per pickup at Post Office",
		"base_cost": 35,
		"cost_scale": 1.55,
		"max_level": 12,
		"color": Color(0.20, 0.72, 0.98),
	},
	"max_load": {
		"id": "max_load",
		"name": "Max Car Load",
		"short": "LOAD +",
		"desc": "+1 car load capacity (more mail & stone)",
		"base_cost": 45,
		"cost_scale": 1.65,
		"max_level": 8,
		"color": Color(0.20, 0.84, 0.44),
	},
	"power": {
		"id": "power",
		"name": "Engine Torque",
		"short": "POWER",
		"desc": "Reduces slowdown when hauling heavy mail loads",
		"base_cost": 45,
		"cost_scale": 1.60,
		"max_level": 5,
		"color": Color(0.96, 0.84, 0.20),
	},
}

const CAR_UPGRADE_ORDER: Array[String] = [
	"mail_supply", "max_load", "top_speed", "top_gear", "acceleration", "handling", "grip", "power"
]

const GARAGE_UPGRADE_ORDER: Array[String] = [
	"top_speed", "top_gear", "acceleration", "max_load", "handling", "grip", "power"
]

const SURFACES: Dictionary = {
	"asphalt": {
		"name": "ASPHALT",
		"grip_mult": 1.0,
		"drag_mult": 0.0,
		"slip_threshold_mult": 1.0,
		"dust_color": Color(0.88, 0.90, 0.92),
	},
	"dirt": {
		"name": "DIRT",
		"grip_mult": 0.68,
		"drag_mult": 0.04,
		"slip_threshold_mult": 0.72,
		"dust_color": Color(0.62, 0.46, 0.30),
	},
	"town_grass": {
		"name": "TOWN GRASS",
		"grip_mult": 0.72,
		"drag_mult": 0.18,
		"slip_threshold_mult": 0.58,
		"dust_color": Color(0.36, 0.62, 0.32),
	},
	"wild_grass": {
		"name": "WILD GRASS",
		"grip_mult": 0.55,
		"drag_mult": 0.38,
		"slip_threshold_mult": 0.44,
		"dust_color": Color(0.28, 0.50, 0.24),
	},
}

const CARGO_TYPES: Dictionary = {
	"mail": {
		"id": "mail",
		"name": "Mail",
		"load_size": 1,
		"weight_kg": 25.0,
		"color": Color(0.86, 0.68, 0.44),
	},
	"stone": {
		"id": "stone",
		"name": "Stone",
		"load_size": 2,
		"weight_kg": 260.0,
		"color": Color(0.56, 0.58, 0.62),
	},
	"pizza": {
		"id": "pizza",
		"name": "Hot Pizza",
		"load_size": 1,
		"weight_kg": 10.0,
		"color": Color(0.96, 0.34, 0.22),
	},
}

const TRAILER_COST: int = 10
const TRAILER_MAX_LOAD: int = 6 # holds 6 mail or 3 stone (car 1 + trailer 3 = 4 stone -> 2 trips = 8)

const CITY_IMPROVEMENTS: Dictionary = {
	"town_level_2": {
		"id": "town_level_2",
		"name": "Town Level 2 (Pizza Parlor)",
		"short": "TOWN LV.2",
		"desc": "+1.0 Town Power & unlocks timed Pizza Deliveries",
		"cost": 140,
		"stone_cost": 2,
		"color": Color(0.96, 0.36, 0.22),
	},
	"town_level_3": {
		"id": "town_level_3",
		"name": "Town Level 3 (Metropolis)",
		"short": "TOWN LV.3",
		"desc": "+1.0 Town Power (requires Town Lv.2)",
		"cost": 320,
		"stone_cost": 4,
		"requires": "town_level_2",
		"color": Color(0.98, 0.72, 0.16),
	},
	"hillside": {
		"id": "hillside",
		"name": "Hillside Terrace Expansion",
		"short": "HILLSIDE",
		"desc": "Builds North Hillside terraces (+10 houses, stunt ramp) & +0.2 Town Power",
		"cost": 60,
		"stone_cost": 8,
		"color": Color(0.28, 0.86, 0.48),
	},
	"express_mail": {
		"id": "express_mail",
		"name": "Express Mail Hub",
		"short": "EXPRESS",
		"desc": "Unlocks Gold Priority dropoffs (2.5x per-mail payout)",
		"cost": 120,
		"stone_cost": 3,
		"color": Color(0.98, 0.80, 0.22),
	},
	"stunt_ramps": {
		"id": "stunt_ramps",
		"name": "Stunt Jump Rings",
		"short": "STUNTS",
		"desc": "Adds outer-avenue launch ramps & golden air rings ($35 bonus)",
		"cost": 100,
		"stone_cost": 1,
		"color": Color(0.96, 0.36, 0.68),
	},
}

const CITY_IMPROVEMENT_ORDER: Array[String] = [
	"town_level_2", "town_level_3", "hillside", "express_mail", "stunt_ramps"
]

static func get_upgrade_cost(upgrade_id: String, current_level: int) -> int:
	var cfg: Dictionary = CAR_UPGRADES[upgrade_id]
	var base_cost: float = float(cfg["base_cost"])
	var scale: float = float(cfg["cost_scale"])
	return int(round(base_cost * pow(scale, current_level) / 5.0) * 5.0)

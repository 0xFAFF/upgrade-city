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
		"max_steer_low": 32.0,
		"max_steer_high": 10.0,
		"steer_rate_low": 5.8,
		"steer_rate_high": 2.4,
		"drift_rear_grip": 0.32,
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
		"max_load": 14,
		"power": 1.85,             # hauls heavy loads easily
		"mass": 2400.0,
		"com_height": 0.16,        # heavy & leans hard — flips if you whip loaded corners recklessly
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
		"max_steer_low": 30.0,
		"max_steer_high": 9.0,
		"steer_rate_low": 4.8,
		"steer_rate_high": 2.0,
		"drift_rear_grip": 0.38,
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
		"max_steer_low": 33.0,
		"max_steer_high": 11.0,
		"steer_rate_low": 6.4,
		"steer_rate_high": 2.8,
		"drift_rear_grip": 0.28,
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
	"max_load": {
		"id": "max_load",
		"name": "Mail Capacity",
		"short": "MAIL +",
		"desc": "+1 mail per pickup (next to Post Office)",
		"base_cost": 35,
		"cost_scale": 1.55,
		"max_level": 10,
		"color": Color(0.20, 0.80, 0.44),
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
	"max_load", "top_speed", "top_gear", "acceleration", "handling", "grip", "power"
]

const GARAGE_UPGRADE_ORDER: Array[String] = [
	"top_speed", "top_gear", "acceleration", "handling", "grip", "power"
]

const CITY_IMPROVEMENTS: Dictionary = {
	"hillside": {
		"id": "hillside",
		"name": "Hillside Terrace Expansion",
		"short": "HILLSIDE",
		"desc": "Builds North Hillside terraces (+10 houses, stunt ramp) & +0.2 Town Power",
		"cost": 220,
		"color": Color(0.28, 0.86, 0.48),
	},
	"express_mail": {
		"id": "express_mail",
		"name": "Express Mail Hub",
		"short": "EXPRESS",
		"desc": "Unlocks Gold Priority dropoffs (2.5x per-mail payout)",
		"cost": 480,
		"color": Color(0.98, 0.80, 0.22),
	},
	"stunt_ramps": {
		"id": "stunt_ramps",
		"name": "Stunt Jump Rings",
		"short": "STUNTS",
		"desc": "Adds outer-avenue launch ramps & golden air rings ($35 bonus)",
		"cost": 650,
		"color": Color(0.96, 0.36, 0.68),
	},
}

const CITY_IMPROVEMENT_ORDER: Array[String] = [
	"hillside", "express_mail", "stunt_ramps"
]

static func get_upgrade_cost(upgrade_id: String, current_level: int) -> int:
	var cfg: Dictionary = CAR_UPGRADES[upgrade_id]
	var base_cost: float = float(cfg["base_cost"])
	var scale: float = float(cfg["cost_scale"])
	return int(round(base_cost * pow(scale, current_level) / 5.0) * 5.0)

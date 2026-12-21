extends Node3D

## Automated Headless (or Visual) Drift Test Loop Runner.
## Usage:
##   Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/drift_test.tscn -- --vehicle=hatchback
## Optional args:
##   --vehicle=hatchback|truck|racecar|all
##   --surface=asphalt|dirt
##   --scenarios=skidpad_r16,skidpad_r24,skidpad_r34,skidpad_radius_shift,corner_90,chicane_lr,power_slide,high_speed_weave
##   --override=key1:val1,key2:val2
##   --json

const DEFAULT_SCENARIOS: Array[String] = [
	"skidpad_r16",
	"skidpad_r24",
	"skidpad_r34",
	"skidpad_radius_shift",
	"corner_90",
	"chicane_lr",
	"power_slide",
	"high_speed_weave",
]

var _vehicles: Array[String] = ["hatchback"]
var _scenarios: Array[String] = DEFAULT_SCENARIOS.duplicate()
var _surface_name: String = "asphalt"
var _overrides: Dictionary = {}
var _json_mode: bool = false

var _ground_body: StaticBody3D
var _car: CarController
var _driver: DriftAIDriver

var _jobs: Array[Dictionary] = []
var _job_idx: int = -1
var _settle_frames: int = 0
var _results: Array[Dictionary] = []


func _ready() -> void:
	AudioSynth.muted = true
	_parse_args()
	_build_test_pad()

	_car = CarController.new()
	_car.name = "TestCar"
	_car.ai_control_enabled = true
	add_child(_car)

	_driver = DriftAIDriver.new()

	for vid in _vehicles:
		for scen in _scenarios:
			_jobs.append({"vehicle": vid, "scenario": scen})

	_start_next_job()


func _parse_args() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for raw in args:
		if raw == "--json":
			_json_mode = true
		elif raw.begins_with("--vehicle="):
			var v: String = raw.substr("--vehicle=".length()).strip_edges()
			if v == "all":
				_vehicles = ["hatchback", "truck", "racecar"]
			else:
				_vehicles.clear()
				for item in v.split(",", false):
					_vehicles.append(item.strip_edges())
		elif raw.begins_with("--surface="):
			_surface_name = raw.substr("--surface=".length()).strip_edges()
		elif raw.begins_with("--scenarios="):
			_scenarios.clear()
			for item in raw.substr("--scenarios=".length()).split(",", false):
				_scenarios.append(item.strip_edges())
		elif raw.begins_with("--override="):
			for pair in raw.substr("--override=".length()).split(",", false):
				var parts: PackedStringArray = pair.split(":")
				if parts.size() == 2:
					_overrides[parts[0].strip_edges()] = float(parts[1].strip_edges())


func _build_test_pad() -> void:
	_ground_body = StaticBody3D.new()
	_ground_body.name = "TestPad"
	_ground_body.collision_layer = 1
	_ground_body.collision_mask = 0
	_ground_body.set_meta("surface", _surface_name)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1200.0, 1.0, 1200.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	_ground_body.add_child(col)
	add_child(_ground_body)


func _start_next_job() -> void:
	_job_idx += 1
	if _job_idx >= _jobs.size():
		_print_summary_and_quit()
		return

	var job: Dictionary = _jobs[_job_idx]
	var vid: String = str(job["vehicle"])
	var scen: String = str(job["scenario"])

	GameState.active_vehicle_id = vid
	GameState.reset_vehicle_params(vid)
	for k in _overrides.keys():
		GameState.set_vehicle_param(str(k), float(_overrides[k]), vid)
	_car.apply_vehicle_config(vid, false)

	_driver.start_scenario(_car, scen, Vector3.ZERO)
	# Give RigidBody3D 3 physics ticks to apply teleport & settle suspension
	_settle_frames = 3


func _physics_process(delta: float) -> void:
	if _job_idx < 0 or _job_idx >= _jobs.size():
		return
	if _settle_frames > 0:
		_settle_frames -= 1
		return

	_driver.step(_car, delta)
	if _driver.finished:
		var job: Dictionary = _jobs[_job_idx]
		var rec: Dictionary = _driver.metrics.duplicate(true)
		rec["vehicle"] = job["vehicle"]
		rec["surface"] = _surface_name
		_results.append(rec)
		_start_next_job()


func _print_summary_and_quit() -> void:
	if _json_mode:
		var by_veh: Dictionary = {}
		for r in _results:
			var v: String = str(r["vehicle"])
			if not by_veh.has(v):
				by_veh[v] = []
			by_veh[v].append(r)
		var out: Dictionary = {
			"surface": _surface_name,
			"overrides": _overrides,
			"results": _results,
		}
		print("JSON_RESULT:" + JSON.stringify(out))
	else:
		print("=== DRIFT AI EVALUATION (surface=%s) ===" % _surface_name)
		if not _overrides.is_empty():
			print("Overrides: %s" % JSON.stringify(_overrides))
		var total_score: float = 0.0
		for r in _results:
			total_score += float(r["score"])
			var scen: String = str(r["scenario"])
			var veh: String = str(r["vehicle"])
			if scen == "high_speed_weave":
				print("  [%s | %-16s] score=%5.1f | max_slip=%4.1f° | rear_break=%s | spun=%s" % [
					veh, scen, float(r["score"]), float(r["weave_max_slip_deg"]),
					str(r["weave_rear_break"]), str(r["spun_out"])
				])
			else:
				print("  [%s | %-16s] score=%5.1f | init=%s(%.2fs) | clean=%.1f%% | rearDYN=%.0f%% frontDYN=%.0f%% | slip=%.1f°±%.1f° (max %.0f°) | radErr=%.1fm | spd=%.1f->%.1f | rec=%s(%.2fs, ov=%.0f°) | hbRe=%d | spun=%s" % [
					veh, scen, float(r["score"]),
					"Y" if bool(r["initiated"]) else "N", float(r["init_time"]),
					float(r["sustain_ratio"]) * 100.0,
					float(r["rear_dyn_ratio"]) * 100.0,
					float(r["front_dyn_ratio"]) * 100.0,
					float(r["avg_slip_deg"]), float(r["slip_std_deg"]), float(r["max_slip_deg"]),
					float(r["avg_radius_err_m"]),
					float(r["entry_speed_mps"]), float(r["exit_speed_mps"]),
					"Y" if bool(r["recovered"]) else "N", float(r["recover_time"]), float(r["recover_overshoot_deg"]),
					int(r["hb_retriggers"]),
					"YES" if bool(r["spun_out"]) else "no",
				])
				if scen in ["skidpad_r16", "skidpad_r24", "skidpad_r34", "power_slide"]:
					print("      orbit=%.0f° | dist=%.1f..%.1fm (maxErr=%.1fm) | steer=%.2f (counter=%.0f%%) | throt=%.2f±%.2f" % [
						float(r["orbit_deg"]), float(r["min_dist_m"]), float(r["max_dist_m"]), float(r["max_radius_err_m"]),
						float(r["avg_steer"]), float(r["countersteer_ratio"]) * 100.0,
						float(r["avg_throttle"]), float(r["throttle_std"])
					])
				elif scen == "skidpad_radius_shift":
					print("      orbit=%.0f° | dist=%.1f..%.1fm | settledErr=%.1fm | targets=%d/%d | steer=%.2f (counter=%.0f%%) | throt=%.2f±%.2f" % [
						float(r["orbit_deg"]), float(r["min_dist_m"]), float(r["max_dist_m"]),
						float(r["settled_radius_err_m"]), int(r["radius_hits"]), int(r["radius_total"]),
						float(r["avg_steer"]), float(r["countersteer_ratio"]) * 100.0,
						float(r["avg_throttle"]), float(r["throttle_std"])
					])
				elif scen == "chicane_lr":
					print("      chicane details: left=%.2fs, right=%.2fs, switch=%.2fs" % [
						float(r["chicane_left_s"]), float(r["chicane_right_s"]), float(r["chicane_trans_s"])
					])
		var avg_score: float = total_score / maxf(1.0, float(_results.size()))
		print("OVERALL AVG SCORE: %.1f / 100.0" % avg_score)

	get_tree().quit(0)

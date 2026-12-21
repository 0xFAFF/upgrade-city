extends Node3D

## Root game scene bootstrap: lighting, sky, 4x4 town, player physics car,
## chase camera, delivery manager, HUD, and Map/Upgrades overlay.

var town: TownBuilder
var car: CarController
var trailer: FlatbedTrailer
var chase_cam: ChaseCamera
var delivery_mgr: DeliveryManager
var hud: GameHUD
var map_overlay: MapOverlay
var tuning_panel: TuningPanel
var _ai_driver: DriftAIDriver
var _ai_demo_active: bool = false


func _ready() -> void:
	_setup_environment()

	town = TownBuilder.new()
	town.name = "Town"
	add_child(town)

	# Spawn player right on the main central avenue facing the Post Office & downtown
	car = CarController.new()
	car.name = "PlayerCar"
	car.spawn_position = Vector3(0.0, 1.15, -24.0)
	car.spawn_yaw = 0.0
	car.position = car.spawn_position
	car.rotation.y = car.spawn_yaw
	add_child(car)

	chase_cam = ChaseCamera.new()
	chase_cam.name = "ChaseCamera"
	chase_cam.target = car
	chase_cam.position = car.position + Vector3(0.0, 4.5, 9.0)
	chase_cam.current = true
	add_child(chase_cam)

	delivery_mgr = DeliveryManager.new()
	delivery_mgr.name = "DeliveryManager"
	add_child(delivery_mgr)
	delivery_mgr.setup(town, car, chase_cam)

	hud = GameHUD.new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(car)
	delivery_mgr.popup_spawned.connect(hud.push_popup)

	map_overlay = MapOverlay.new()
	map_overlay.name = "MapOverlay"
	add_child(map_overlay)
	map_overlay.setup(car)

	tuning_panel = TuningPanel.new()
	tuning_panel.name = "TuningPanel"
	tuning_panel.car = car
	add_child(tuning_panel)
	hud.tune_requested.connect(tuning_panel.toggle)
	tuning_panel.copy_feedback.connect(hud.push_popup)
	tuning_panel.ai_demo_requested.connect(toggle_ai_drift_demo)

	GameState.trailer_changed.connect(_on_trailer_changed)
	GameState.vehicle_changed.connect(func(_vid: String) -> void:
		if is_instance_valid(trailer):
			trailer.request_realign()
	)
	car.reset_performed.connect(func() -> void:
		if is_instance_valid(trailer):
			trailer.request_realign()
	)

	hud.push_popup("UPGRADE CITY — Deliver Mail to Green Houses! [M/TAB] Map & Upgrades", Color(1.0, 0.90, 0.32))


func _on_trailer_changed(has_tr: bool) -> void:
	if has_tr:
		if not is_instance_valid(trailer):
			trailer = FlatbedTrailer.new()
			trailer.name = "PlayerTrailer"
			add_child(trailer)
			trailer.setup(car)
	else:
		if is_instance_valid(trailer):
			trailer.queue_free()
			trailer = null


func _setup_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.46, 0.86)
	sky_mat.sky_horizon_color = Color(0.74, 0.86, 0.96)
	sky_mat.sky_curve = 0.22
	sky_mat.ground_bottom_color = Color(0.20, 0.36, 0.24)
	sky_mat.ground_horizon_color = Color(0.62, 0.76, 0.72)
	sky_mat.sun_angle_max = 14.0
	sky_mat.sun_curve = 0.08
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	# Warm-cool atmospheric lighting balanced for Compatibility (WebGL2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.68, 0.84)
	env.ambient_light_energy = 0.46
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92
	env.glow_enabled = false

	# Soft atmospheric horizon haze so distant mountains & hills have real depth
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.72, 0.84, 0.95)
	env.fog_light_energy = 0.95
	env.fog_depth_begin = 150.0
	env.fog_depth_end = 520.0
	env.fog_depth_curve = 1.15
	env.fog_sky_affect = 0.25

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Warm late-afternoon sun angled for rich sculpted low-poly shadows
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.96
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.rotation_degrees = Vector3(-40.0, -32.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_blend_splits = false
	sun.shadow_bias = 0.08
	add_child(sun)


func _physics_process(delta: float) -> void:
	if _ai_demo_active and _ai_driver != null:
		_ai_driver.step(car, delta)
		var new_r: float = _ai_driver.pop_radius_announcement()
		if new_r > 0.0:
			var tag: String = "Tight" if new_r <= 18.0 else ("Wide" if new_r >= 30.0 else "Mid")
			hud.push_popup("AI Drift Target: %.0fm (%s)" % [new_r, tag], Color(0.35, 0.95, 1.0))
		if _ai_driver.finished:
			_ai_driver.start_scenario(car, "skidpad_radius_shift", Vector3(364.0, 0.0, 0.0))
			_ai_driver.enable_schedule_loop()


func toggle_ai_drift_demo() -> void:
	_ai_demo_active = not _ai_demo_active
	if _ai_demo_active:
		if _ai_driver == null:
			_ai_driver = DriftAIDriver.new()
		_ai_driver.start_scenario(car, "skidpad_radius_shift", Vector3(364.0, 0.0, 0.0))
		_ai_driver.enable_schedule_loop()
		car.show_force_debug = true
		tuning_panel.set_force_viz_state(true)
		tuning_panel.set_ai_demo_state(true)
		hud.push_popup("AI Drift Demo ON (16m / 24m / 34m Radius Shift) — Tune [T], stop [F6]", Color(0.35, 0.95, 1.0))
	else:
		car.ai_control_enabled = false
		car.ai_throttle = 0.0
		car.ai_brake = 0.0
		car.ai_steer = 0.0
		car.ai_handbrake = false
		tuning_panel.set_ai_demo_state(false)
		hud.push_popup("AI Drift Demo OFF — Player Control", Color(0.85, 0.90, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		toggle_ai_drift_demo()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		GameState.add_money(100, false)
		AudioSynth.play_blip(720.0, 0.08)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T:
		tuning_panel.toggle()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_N:
		AudioSynth.muted = not AudioSynth.muted
		hud.refresh_mute_button()
		hud.push_popup("Audio Muted" if AudioSynth.muted else "Audio Unmuted", Color(0.85, 0.90, 1.0))
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("reset_car"):
		if Input.is_key_pressed(KEY_SHIFT):
			car.respawn_at_spawn()
			hud.push_popup("Respawned at Post Office", Color(0.75, 0.90, 1.0))
		else:
			car.flip_upright()
			hud.push_popup("Flipped upright!", Color(0.75, 0.92, 1.0))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cycle_camera"):
		var mode_name: String = chase_cam.cycle_preset()
		hud.push_popup("Camera: %s" % mode_name, Color(0.80, 0.90, 1.0))
		get_viewport().set_input_as_handled()

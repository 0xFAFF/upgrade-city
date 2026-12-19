class_name TuningPanel
extends CanvasLayer

## Live non-pausing Car Parameter Tuning Drawer (toggle with T or HUD button).
## Lets you dial in base stats while driving and copy the tuned values to clipboard.

signal copy_feedback(text: String, color: Color)
signal ai_demo_requested()

const SLIDERS: Array[Dictionary] = [
	{"key": "top_speed",           "label": "Top Speed (m/s)",     "min": 10.0,  "max": 100.0,  "step": 0.5},
	{"key": "acceleration",        "label": "Acceleration",        "min": 3.0,   "max": 60.0,   "step": 0.5},
	{"key": "handling",            "label": "Handling",            "min": 0.2,   "max": 4.0,    "step": 0.05},
	{"key": "grip",                "label": "Base Tire Grip",      "min": 0.2,   "max": 6.0,    "step": 0.05},
	{"key": "static_friction",     "label": "Static Friction",     "min": 0.2,   "max": 4.0,    "step": 0.05},
	{"key": "dynamic_friction",    "label": "Dynamic Friction",    "min": 0.1,   "max": 3.0,    "step": 0.02},
	{"key": "rear_throttle_slip",  "label": "Rear Throttle Slip",  "min": 0.0,   "max": 0.90,   "step": 0.02},
	{"key": "breakaway_angle",     "label": "Breakaway Angle°",    "min": 4.0,   "max": 60.0,   "step": 1.0},
	{"key": "regrip_angle",        "label": "Regrip Angle°",       "min": 2.0,   "max": 50.0,   "step": 1.0},
	{"key": "breakaway_lat_speed", "label": "Breakaway Slip m/s",  "min": 2.0,   "max": 40.0,   "step": 0.5},
	{"key": "regrip_lat_speed",    "label": "Regrip Slip m/s",     "min": 1.0,   "max": 35.0,   "step": 0.5},
	{"key": "max_steer_low",       "label": "Steer Low (deg)",     "min": 10.0,  "max": 60.0,   "step": 1.0},
	{"key": "max_steer_high",      "label": "Steer High (deg)",    "min": 2.0,   "max": 35.0,   "step": 0.5},
	{"key": "steer_rate_low",      "label": "Turn Rate Low",       "min": 1.0,   "max": 20.0,   "step": 0.2},
	{"key": "steer_rate_high",     "label": "Turn Rate High",      "min": 0.5,   "max": 15.0,   "step": 0.2},
	{"key": "yaw_assist",          "label": "Yaw Turn Assist",     "min": 0.0,   "max": 2.0,    "step": 0.05},
	{"key": "com_height",          "label": "CoM Height",          "min": -1.00, "max": 1.00,   "step": 0.02},
	{"key": "com_z",               "label": "CoM Front(-) / Back(+)", "min": -1.20, "max": 1.20, "step": 0.02},
	{"key": "anti_roll",           "label": "Anti-Roll",           "min": 0.00,  "max": 2.00,   "step": 0.02},
	{"key": "mass",                "label": "Mass (kg)",           "min": 400.0, "max": 5000.0, "step": 50.0},
]

var car: CarController
var is_open: bool = false

var _panel: PanelContainer
var _title_lbl: Label
var _viz_btn: Button
var _ai_btn: Button
var _telemetry_lbl: Label
var _sliders_by_key: Dictionary = {}
var _values_by_key: Dictionary = {}
var _suppress_signals: bool = false


func _ready() -> void:
	layer = 12
	_build_ui()
	_panel.visible = false
	GameState.vehicle_changed.connect(func(_vid: String) -> void: sync_from_state())
	sync_from_state()


func toggle() -> void:
	is_open = not is_open
	_panel.visible = is_open
	if is_open:
		sync_from_state()


func _process(_delta: float) -> void:
	if not is_open or car == null or _telemetry_lbl == null:
		return
	var tags: Array[String] = ["FL", "FR", "RL", "RR"]
	var parts: Array[String] = []
	for i in range(4):
		var st: String = "DYN" if car.wheel_sliding_state[i] else "STA"
		parts.append("%s:%s %.0f°/%.1fm" % [tags[i], st, car.wheel_slip_angles[i], car.wheel_lat_speeds[i]])
	_telemetry_lbl.text = "%s  |  %s\n%s  |  %s" % [parts[0], parts[1], parts[2], parts[3]]


func sync_from_state() -> void:
	var cfg: Dictionary = GameState.get_vehicle_cfg()
	_title_lbl.text = "TUNING: %s" % cfg["name"]
	_suppress_signals = true
	for item in SLIDERS:
		var k: String = str(item["key"])
		var val: float = float(cfg[k])
		if _sliders_by_key.has(k):
			(_sliders_by_key[k] as HSlider).value = val
			(_values_by_key[k] as Label).text = _fmt(val, float(item["step"]))
	_suppress_signals = false


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_panel.position = Vector2(-330, -290)
	_panel.custom_minimum_size = Vector2(314, 580)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.13, 0.88)
	sb.border_color = Color(0.98, 0.72, 0.22, 0.80)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_panel.add_child(vbox)

	var head := HBoxContainer.new()
	vbox.add_child(head)

	_title_lbl = Label.new()
	_title_lbl.text = "TUNING"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 16)
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	head.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(28, 24)
	close_btn.pressed.connect(toggle)
	head.add_child(close_btn)

	# Realtime Force Visualization Toggle + Legend + Live 4-wheel slip readout
	var viz_row := HBoxContainer.new()
	viz_row.add_theme_constant_override("separation", 6)
	vbox.add_child(viz_row)

	_viz_btn = Button.new()
	_viz_btn.text = "Force Arrows: OFF"
	_viz_btn.focus_mode = Control.FOCUS_NONE
	_viz_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viz_btn.pressed.connect(func() -> void:
		if car != null:
			car.show_force_debug = not car.show_force_debug
			set_force_viz_state(car.show_force_debug)
	)
	viz_row.add_child(_viz_btn)

	_ai_btn = Button.new()
	_ai_btn.text = "AI Demo (F6): OFF"
	_ai_btn.focus_mode = Control.FOCUS_NONE
	_ai_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_btn.pressed.connect(func() -> void: ai_demo_requested.emit())
	viz_row.add_child(_ai_btn)

	var legend := Label.new()
	legend.text = "Ring: GRN=Static ORG=Pre-Slip RED=Dyn | CYAN=Lat YEL=Drive"
	legend.add_theme_font_size_override("font_size", 10)
	legend.add_theme_color_override("font_color", Color(0.74, 0.82, 0.90))
	vbox.add_child(legend)

	_telemetry_lbl = Label.new()
	_telemetry_lbl.text = "FL:STA 0° | FR:STA 0°\nRL:STA 0° | RR:STA 0°"
	_telemetry_lbl.add_theme_font_size_override("font_size", 11)
	_telemetry_lbl.add_theme_color_override("font_color", Color(0.95, 0.90, 0.50))
	vbox.add_child(_telemetry_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)

	for item in SLIDERS:
		var k: String = str(item["key"])
		var step_f: float = float(item["step"])

		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 1)
		list.add_child(row)

		var lbl_row := HBoxContainer.new()
		row.add_child(lbl_row)

		var name_lbl := Label.new()
		name_lbl.text = str(item["label"])
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
		lbl_row.add_child(name_lbl)

		var val_lbl := Label.new()
		val_lbl.add_theme_font_size_override("font_size", 12)
		val_lbl.add_theme_color_override("font_color", Color(0.45, 0.95, 0.65))
		lbl_row.add_child(val_lbl)

		var slider := HSlider.new()
		slider.min_value = float(item["min"])
		slider.max_value = float(item["max"])
		slider.step = step_f
		slider.scrollable = false
		slider.focus_mode = Control.FOCUS_NONE
		slider.value_changed.connect(func(v: float) -> void:
			if _suppress_signals:
				return
			val_lbl.text = _fmt(v, step_f)
			GameState.set_vehicle_param(k, v)
		)
		row.add_child(slider)

		_sliders_by_key[k] = slider
		_values_by_key[k] = val_lbl

	# Footer action buttons
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	vbox.add_child(foot)

	var reset_btn := Button.new()
	reset_btn.text = "Reset Car"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.pressed.connect(func() -> void:
		GameState.reset_vehicle_params()
		sync_from_state()
		copy_feedback.emit("Reset %s to default stats" % GameState.get_vehicle_cfg()["name"], Color(0.85, 0.90, 1.0))
	)
	foot.add_child(reset_btn)

	var copy_btn := Button.new()
	copy_btn.text = "Copy Stats"
	copy_btn.focus_mode = Control.FOCUS_NONE
	copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_btn.pressed.connect(func() -> void:
		var txt: String = GameState.export_vehicle_tuning_text()
		DisplayServer.clipboard_set(txt)
		copy_feedback.emit("Copied %s stats to clipboard!" % GameState.get_vehicle_cfg()["name"], Color(0.35, 1.0, 0.55))
	)
	foot.add_child(copy_btn)


func set_force_viz_state(active: bool) -> void:
	if _viz_btn != null:
		_viz_btn.text = "Force Arrows: ON" if active else "Force Arrows: OFF"


func set_ai_demo_state(active: bool) -> void:
	if _ai_btn != null:
		_ai_btn.text = "AI Demo (F6): ON" if active else "AI Demo (F6): OFF"


func _fmt(v: float, step_f: float) -> String:
	if step_f >= 1.0:
		return "%.0f" % v
	if step_f >= 0.1:
		return "%.1f" % v
	return "%.2f" % v

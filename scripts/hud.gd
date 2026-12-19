class_name GameHUD
extends CanvasLayer

signal tune_requested()

## Clean Trackmania-inspired HUD: speed/gear/RPM, cargo meter, cash & $/min records,
## corner live minimap, floating popups, flipped alert, and compact controls hint.

var car: CarController

var _money_label: Label
var _rate_label: Label
var _records_label: Label
var _streak_label: Label
var _cargo_label: Label
var _cargo_bar: ProgressBar
var _objective_label: Label
var _rewards_label: Label
var _drop_trailer_btn: Button
var _mute_btn: Button
var _speed_label: Label
var _gear_label: Label
var _surface_label: Label
var _rpm_bar: ProgressBar
var _vehicle_label: Label
var _waypoint_label: Label
var _flipped_panel: PanelContainer
var _popup_vbox: VBoxContainer
var _minimap: Control


func setup(p_car: CarController) -> void:
	car = p_car
	_build_ui()
	GameState.money_changed.connect(_on_money_changed)
	GameState.cargo_changed.connect(_on_cargo_changed)
	GameState.vehicle_changed.connect(_on_vehicle_changed)
	GameState.trailer_changed.connect(func(_has: bool) -> void: _refresh_static_labels())
	GameState.city_improved.connect(func(_id: String) -> void: _refresh_static_labels())
	GameState.construction_updated.connect(func(_id: String) -> void: _refresh_static_labels())
	GameState.notification_pushed.connect(func(txt: String, col: Color) -> void: push_popup(txt, col))
	GameState.waypoint_changed.connect(_on_waypoint_changed)
	car.flipped_state_changed.connect(func(fl: bool) -> void: _flipped_panel.visible = fl)
	_refresh_static_labels()


func _build_ui() -> void:
	layer = 5

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP-LEFT: Cash, $/min & Speedrun Records ---
	var tl_panel := _make_panel(Color(0.07, 0.09, 0.14, 0.78), Color(0.22, 0.88, 0.50, 0.65))
	tl_panel.position = Vector2(20, 18)
	tl_panel.custom_minimum_size = Vector2(275, 0)
	root.add_child(tl_panel)

	var tl_box := VBoxContainer.new()
	tl_box.add_theme_constant_override("separation", 3)
	tl_panel.add_child(tl_box)

	var money_row := HBoxContainer.new()
	money_row.add_theme_constant_override("separation", 10)
	money_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_box.add_child(money_row)

	_money_label = _make_label("$30", 34, Color(0.32, 0.98, 0.55))
	_money_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	money_row.add_child(_money_label)

	var cheat_btn := Button.new()
	cheat_btn.text = "+$100 [F1]"
	cheat_btn.focus_mode = Control.FOCUS_NONE
	cheat_btn.custom_minimum_size = Vector2(88, 30)
	cheat_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cheat_btn.pressed.connect(func() -> void:
		GameState.add_money(100, false)
		AudioSynth.play_blip(720.0, 0.08)
	)
	money_row.add_child(cheat_btn)

	var tune_btn := Button.new()
	tune_btn.text = "TUNE [T]"
	tune_btn.focus_mode = Control.FOCUS_NONE
	tune_btn.custom_minimum_size = Vector2(74, 30)
	tune_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tune_btn.pressed.connect(func() -> void: tune_requested.emit())
	money_row.add_child(tune_btn)

	_mute_btn = Button.new()
	_mute_btn.text = "SFX: ON"
	_mute_btn.focus_mode = Control.FOCUS_NONE
	_mute_btn.custom_minimum_size = Vector2(72, 30)
	_mute_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mute_btn.pressed.connect(func() -> void:
		AudioSynth.muted = not AudioSynth.muted
		refresh_mute_button()
	)
	money_row.add_child(_mute_btn)

	_rate_label = _make_label("Rate: $0 / min", 16, Color(0.86, 0.92, 0.98))
	tl_box.add_child(_rate_label)

	_records_label = _make_label("Best $/min: --  |  Best Loop: --", 13, Color(0.68, 0.76, 0.86))
	tl_box.add_child(_records_label)

	_streak_label = _make_label("", 15, Color(1.0, 0.86, 0.25))
	_streak_label.visible = false
	tl_box.add_child(_streak_label)

	# --- TOP-CENTER: Popups & Active Waypoint ---
	var tc_wrap := VBoxContainer.new()
	tc_wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tc_wrap.position = Vector2(-240, 18)
	tc_wrap.custom_minimum_size = Vector2(480, 0)
	tc_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	tc_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tc_wrap)

	_waypoint_label = _make_label("", 16, Color(1.0, 0.92, 0.35))
	_waypoint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waypoint_label.visible = false
	tc_wrap.add_child(_waypoint_label)

	_popup_vbox = VBoxContainer.new()
	_popup_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_popup_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tc_wrap.add_child(_popup_vbox)

	# --- CENTER ALERT: Flipped Over! ---
	_flipped_panel = _make_panel(Color(0.68, 0.12, 0.14, 0.90), Color(1.0, 0.84, 0.25, 1.0))
	_flipped_panel.set_anchors_preset(Control.PRESET_CENTER)
	_flipped_panel.position = Vector2(-190, -45)
	_flipped_panel.custom_minimum_size = Vector2(380, 76)
	_flipped_panel.visible = false
	root.add_child(_flipped_panel)

	var fl_lbl := _make_label("FLIPPED OVER!\nPress [R] to flip upright", 22, Color(1.0, 0.95, 0.75))
	fl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flipped_panel.add_child(fl_lbl)

	# --- TOP-RIGHT: Cargo & Objective Info ---
	var tr_panel := _make_panel(Color(0.07, 0.09, 0.14, 0.78), Color(0.28, 0.72, 1.0, 0.65))
	tr_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_panel.position = Vector2(-316, 18)
	tr_panel.custom_minimum_size = Vector2(296, 0)
	root.add_child(tr_panel)

	var tr_box := VBoxContainer.new()
	tr_box.add_theme_constant_override("separation", 4)
	tr_panel.add_child(tr_box)

	_vehicle_label = _make_label("Mail Hatchback", 15, Color(0.68, 0.90, 1.0))
	tr_box.add_child(_vehicle_label)

	_cargo_label = _make_label("Mail Cargo: 3 / 3", 19, Color.WHITE)
	tr_box.add_child(_cargo_label)

	_cargo_bar = ProgressBar.new()
	_cargo_bar.custom_minimum_size = Vector2(270, 14)
	_cargo_bar.show_percentage = false
	_style_bar(_cargo_bar, Color(0.22, 0.74, 1.0))
	tr_box.add_child(_cargo_bar)

	_objective_label = _make_label("Deliver mail to houses. Complete the mail route for a bonus.", 13, Color(0.84, 0.90, 0.96))
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tr_box.add_child(_objective_label)

	_rewards_label = _make_label("Reward per mail: $10\nReward for completing route: $45", 13, Color(0.45, 0.96, 0.62))
	tr_box.add_child(_rewards_label)

	_drop_trailer_btn = Button.new()
	_drop_trailer_btn.text = "Delete Trailer (Lose $10)"
	_drop_trailer_btn.focus_mode = Control.FOCUS_NONE
	_drop_trailer_btn.visible = false
	_drop_trailer_btn.pressed.connect(func() -> void:
		GameState.delete_trailer_forfeit()
		AudioSynth.play_blip(220.0, 0.12)
	)
	tr_box.add_child(_drop_trailer_btn)

	# --- BOTTOM-RIGHT: Trackmania Speedometer, Gear & RPM ---
	var br_panel := _make_panel(Color(0.07, 0.09, 0.14, 0.82), Color(1.0, 0.74, 0.18, 0.70))
	br_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br_panel.position = Vector2(-268, -138)
	br_panel.custom_minimum_size = Vector2(248, 118)
	root.add_child(br_panel)

	var br_box := VBoxContainer.new()
	br_box.add_theme_constant_override("separation", 4)
	br_panel.add_child(br_box)

	var spd_row := HBoxContainer.new()
	spd_row.alignment = BoxContainer.ALIGNMENT_END
	br_box.add_child(spd_row)

	_gear_label = _make_label("G1", 28, Color(1.0, 0.80, 0.22))
	_gear_label.custom_minimum_size = Vector2(54, 0)
	spd_row.add_child(_gear_label)

	_speed_label = _make_label("000", 46, Color.WHITE)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_row.add_child(_speed_label)

	var unit_lbl := _make_label("km/h", 15, Color(0.70, 0.78, 0.88))
	unit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	spd_row.add_child(unit_lbl)

	_rpm_bar = ProgressBar.new()
	_rpm_bar.custom_minimum_size = Vector2(220, 14)
	_rpm_bar.max_value = 100.0
	_rpm_bar.show_percentage = false
	_style_bar(_rpm_bar, Color(0.98, 0.42, 0.20))
	br_box.add_child(_rpm_bar)

	_surface_label = _make_label("SURFACE: ASPHALT", 12, Color(0.76, 0.82, 0.90))
	_surface_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	br_box.add_child(_surface_label)

	# --- BOTTOM-LEFT: Mini Radar + Controls Hint ---
	var bl_box := VBoxContainer.new()
	bl_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl_box.position = Vector2(20, -264)
	bl_box.add_theme_constant_override("separation", 6)
	bl_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bl_box)

	var radar_panel := _make_panel(Color(0.06, 0.08, 0.13, 0.82), Color(0.40, 0.55, 0.75, 0.65))
	radar_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	radar_panel.custom_minimum_size = Vector2(226, 200)
	bl_box.add_child(radar_panel)

	_minimap = MiniRadar.new()
	_minimap.custom_minimum_size = Vector2(202, 180)
	_minimap.set("car", car)
	radar_panel.add_child(_minimap)

	var hint_lbl := _make_label(
		"WASD/Stick Drive | RT/LT Gas/Brake | SPACE/A Drift | M/Start Map | T Tune | R/Y Flip | C/X Cam | Q/LB Rear",
		12,
		Color(0.84, 0.90, 0.96, 0.92)
	)
	bl_box.add_child(hint_lbl)


func push_popup(text: String, color: Color = Color.WHITE) -> void:
	var lbl := _make_label(text, 22, color)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_popup_vbox.add_child(lbl)
	if _popup_vbox.get_child_count() > 4:
		_popup_vbox.get_child(0).queue_free()

	var tw := create_tween()
	tw.tween_interval(1.65)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.55)
	tw.tween_callback(lbl.queue_free)


func _on_money_changed(_m: int, _d: int) -> void:
	_refresh_static_labels()


func _on_cargo_changed(_c: int, _mx: int) -> void:
	_refresh_static_labels()


func _on_vehicle_changed(_vid: String) -> void:
	_refresh_static_labels()


func _on_waypoint_changed(pos: Vector3, label: String, color: Color) -> void:
	if pos == Vector3.INF:
		_waypoint_label.visible = false
	else:
		_waypoint_label.visible = true
		_waypoint_label.text = "WAYPOINT: %s (Drive through to buy!)" % label
		_waypoint_label.add_theme_color_override("font_color", color)


func refresh_mute_button() -> void:
	if _mute_btn != null:
		_mute_btn.text = "MUTED" if AudioSynth.muted else "SFX: ON"


func _refresh_static_labels() -> void:
	_money_label.text = "$%d" % GameState.money
	var ctype: String = GameState.active_cargo_type
	var mx: int = GameState.get_max_units_for_type(ctype)
	var wt_kg: int = int(round(GameState.get_total_cargo_weight_kg()))
	var tr_txt: String = " (Car %d + Tr %d)" % [GameState.car_cargo, GameState.trailer_cargo] if GameState.has_trailer else ""
	var type_name: String = "Stone" if ctype == "stone" else ("Hot Pizza" if ctype == "pizza" else "Mail")
	_cargo_label.text = "%s Cargo: %d / %d%s" % [type_name, GameState.cargo, mx, tr_txt]
	if ctype == "pizza" and GameState.cargo > 0:
		_cargo_bar.max_value = maxf(1.0, GameState.pizza_time_max)
		_cargo_bar.value = GameState.pizza_time_remaining
	else:
		_cargo_bar.max_value = float(maxi(1, mx))
		_cargo_bar.value = float(GameState.cargo)
	_vehicle_label.text = "%s | Load %d | %dkg | Lv.%d Power %.1f" % [
		GameState.get_vehicle_cfg()["name"],
		GameState.get_max_load(),
		wt_kg,
		GameState.town_level,
		GameState.town_power,
	]
	_drop_trailer_btn.visible = GameState.has_trailer

	if ctype == "pizza" and GameState.cargo > 0:
		_objective_label.text = "Deliver hot pizza before the timer hits 0! Payout drops every second."
		_rewards_label.text = "Time Left: %.1fs\nLive Payout: $%d (Time ^ %.1f)" % [
			GameState.pizza_time_remaining,
			GameState.get_pizza_current_reward(),
			GameState.town_power,
		]
	elif ctype == "stone" and GameState.cargo > 0:
		_objective_label.text = "Haul quarry stone to an active City Hall construction pad!"
		_rewards_label.text = "Stone Load: %d units (%dkg)\nTip: Sell trailer at West Trailer Store for $10" % [GameState.cargo, wt_kg]
	elif GameState.cargo > 0:
		_objective_label.text = "Deliver mail to houses. Complete the mail route for a bonus."
		var route_bonus: int = GameState.get_route_completion_bonus()
		_rewards_label.text = "Reward per mail: $%d\nReward for completing route: $%d" % [
			GameState.get_mail_reward(false),
			route_bonus,
		]
	else:
		_objective_label.text = "Drive through Post Office (mail), Pizza Parlor (timed!), or West Quarry (stone)." if GameState.town_level >= 2 else "Drive through Post Office for mail, or West Quarry for stone."
		var route_bonus: int = GameState.get_route_completion_bonus()
		_rewards_label.text = "Reward per mail: $%d\nReward for completing route: $%d" % [
			GameState.get_mail_reward(false),
			route_bonus,
		]


func _total_upgrade_levels() -> int:
	var s: int = 0
	for k in GameState.upgrade_levels:
		s += int(GameState.upgrade_levels[k])
	return s


func _process(_delta: float) -> void:
	if car == null:
		return
	_speed_label.text = "%03d" % int(round(car.speed_kmh))
	_gear_label.text = "R" if car.current_gear == 0 else "G%d" % car.current_gear
	_rpm_bar.value = car.rpm_norm * 100.0
	var s_cfg: Dictionary = GameConfig.SURFACES.get(car.current_surface, GameConfig.SURFACES["asphalt"])
	_surface_label.text = "SURFACE: %s" % str(s_cfg["name"])

	_rate_label.text = "Rate: $%d / min  |  Delivered: %d" % [int(round(GameState.current_money_per_min)), GameState.total_deliveries]
	var best_rate_str: String = "$%d" % int(round(GameState.best_money_per_min)) if GameState.best_money_per_min > 1.0 else "--"
	var best_trip_str: String = "%.1fs" % GameState.best_trip_time if GameState.best_trip_time < INF else "--"
	_records_label.text = "Best $/min: %s  |  Best Loop: %s" % [best_rate_str, best_trip_str]

	if GameState.streak_count >= 2 and (GameState.elapsed_time - GameState.last_delivery_time) < 6.0:
		_streak_label.visible = true
		_streak_label.text = "DELIVERY STREAK x%d (+%d%%)" % [
			GameState.streak_count,
			int(round(minf(float(GameState.streak_count - 1) * 15.0, 120.0))),
		]
	else:
		_streak_label.visible = false

	if GameState.active_cargo_type == "pizza" and GameState.cargo > 0:
		_cargo_bar.max_value = maxf(1.0, GameState.pizza_time_max)
		_cargo_bar.value = GameState.pizza_time_remaining
		_rewards_label.text = "Time Left: %.1fs\nLive Payout: $%d (Time ^ %.1f)" % [
			GameState.pizza_time_remaining,
			GameState.get_pizza_current_reward(),
			GameState.town_power,
		]

	_minimap.queue_redraw()


func _make_panel(bg: Color, border: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _make_label(txt: String, font_sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.92))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _style_bar(bar: ProgressBar, fill_col: Color) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.14, 0.18, 0.26)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)


## Compact live minimap widget embedded in bottom-left of HUD
class MiniRadar extends Control:
	var car: CarController

	func _draw() -> void:
		var sz: Vector2 = size
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0.12, 0.22, 0.14))

		# Terraced hillside tint (north of town)
		var hill_tl := _w2m(Vector3(TownBuilder.TOWN_MIN_X, 0.0, TownBuilder.WORLD_MIN_Z), sz)
		var hill_br := _w2m(Vector3(TownBuilder.TOWN_MAX_X, 0.0, -146.0), sz)
		var hill_built: bool = bool(GameState.city_improvements["hillside"])
		draw_rect(Rect2(hill_tl, hill_br - hill_tl), Color(0.18, 0.30, 0.20) if hill_built else Color(0.10, 0.14, 0.12))

		# West winding dirt road to Trailer Store & Quarry
		for i in range(TownBuilder.DIRT_ROAD_POINTS.size() - 1):
			var p0 := TownBuilder.DIRT_ROAD_POINTS[i]
			var p1 := TownBuilder.DIRT_ROAD_POINTS[i + 1]
			draw_line(_w2m(Vector3(p0.x, 0.0, p0.y), sz), _w2m(Vector3(p1.x, 0.0, p1.y), sz), Color(0.56, 0.40, 0.24), 4.0)
		draw_circle(_w2m(Vector3(-656.0, 0.0, -34.0), sz), 5.0, Color(0.75, 0.68, 0.44))

		# East Drift Test Track background + skidpad
		var dt_tl := _w2m(Vector3(TownBuilder.TOWN_MAX_X, 0.0, -149.0), sz)
		var dt_br := _w2m(Vector3(TownBuilder.WORLD_MAX_X, 0.0, 149.0), sz)
		draw_rect(Rect2(dt_tl, dt_br - dt_tl), Color(0.20, 0.22, 0.27))
		draw_arc(_w2m(Vector3(364.0, 0.0, 0.0), sz), 7.5, 0.0, TAU, 16, Color(0.92, 0.78, 0.22), 1.5)

		# Draw 5 North-South avenues and 5 East-West streets (breaking z=68 across City Hall!)
		var z_top := _w2m(Vector3(0.0, 0.0, -146.0), sz).y
		var z_bot := _w2m(Vector3(0.0, 0.0, TownBuilder.WORLD_MAX_Z), sz).y
		var town_left := _w2m(Vector3(TownBuilder.TOWN_MIN_X, 0.0, 0.0), sz).x
		var town_right := _w2m(Vector3(TownBuilder.TOWN_MAX_X, 0.0, 0.0), sz).x
		for rx_w in TownBuilder.ROAD_X:
			var rx := _w2m(Vector3(rx_w, 0.0, 0.0), sz).x
			draw_line(Vector2(rx, z_top), Vector2(rx, z_bot), Color(0.24, 0.27, 0.32), 3.5)
		for rz_w in TownBuilder.ROAD_Z:
			var rz := _w2m(Vector3(0.0, 0.0, rz_w), sz).y
			if is_equal_approx(rz_w, 68.0):
				var gap_l := _w2m(Vector3(10.0, 0.0, 68.0), sz).x
				var gap_r := _w2m(Vector3(106.0, 0.0, 68.0), sz).x
				draw_line(Vector2(town_left, rz), Vector2(gap_l, rz), Color(0.24, 0.27, 0.32), 3.5)
				draw_line(Vector2(gap_r, rz), Vector2(town_right, rz), Color(0.24, 0.27, 0.32), 3.5)
			else:
				draw_line(Vector2(town_left, rz), Vector2(town_right, rz), Color(0.24, 0.27, 0.32), 3.5)

		# 2-block City Hall campus highlight
		var ch_tl := _w2m(Vector3(10.0, 0.0, 10.0), sz)
		var ch_br := _w2m(Vector3(106.0, 0.0, 126.0), sz)
		draw_rect(Rect2(ch_tl, ch_br - ch_tl), Color(0.38, 0.35, 0.22))

		# Hillside terrace roads & ramps (once unlocked at City Hall)
		if hill_built:
			for hz in [-183.0, -229.0]:
				var hy := _w2m(Vector3(0.0, 0.0, hz), sz).y
				draw_line(Vector2(town_left + 2.0, hy), Vector2(town_right - 2.0, hy), Color(0.32, 0.36, 0.42), 3.5)
			for rx in [-116.0, 116.0]:
				draw_line(_w2m(Vector3(rx, 0.0, -136.0), sz), _w2m(Vector3(rx, 0.0, -183.0), sz), Color(0.32, 0.36, 0.42), 3.0)
			for rx in [-174.0, 0.0, 174.0]:
				draw_line(_w2m(Vector3(rx, 0.0, -183.0), sz), _w2m(Vector3(rx, 0.0, -229.0), sz), Color(0.38, 0.42, 0.48), 3.0)

		# Post Office blue square
		var po := _w2m(GameState.post_office_pos, sz)
		draw_rect(Rect2(po - Vector2(4.5, 4.5), Vector2(9, 9)), Color(0.20, 0.68, 1.0))

		# Active house dropoffs
		for d in GameState.active_dropoff_positions:
			var dp := _w2m(d["pos"], sz)
			var is_pz: bool = bool(d.get("pizza", false))
			var col: Color = Color(1.0, 0.34, 0.16) if is_pz else (Color(1.0, 0.84, 0.16) if bool(d["express"]) else Color(0.22, 0.96, 0.46))
			draw_circle(dp, 4.8 if is_pz else (4.2 if bool(d["express"]) else 3.5), col)

		# Manual waypoint ring
		if GameState.manual_waypoint_pos != Vector3.INF:
			var wp := _w2m(GameState.manual_waypoint_pos, sz)
			draw_arc(wp, 6.0, 0.0, TAU, 16, GameState.manual_waypoint_color, 2.0)

		# Player car directional triangle
		if car != null:
			var cp := _w2m(car.global_position, sz)
			var fwd := -car.global_transform.basis.z
			var ang: float = atan2(fwd.z, fwd.x)
			var tip := cp + Vector2(cos(ang), sin(ang)) * 7.0
			var lft := cp + Vector2(cos(ang + 2.4), sin(ang + 2.4)) * 4.8
			var rgt := cp + Vector2(cos(ang - 2.4), sin(ang - 2.4)) * 4.8
			draw_colored_polygon(PackedVector2Array([tip, lft, rgt]), Color.WHITE)

	func _w2m(wpos: Vector3, sz: Vector2) -> Vector2:
		var span_x: float = TownBuilder.WORLD_MAX_X - TownBuilder.WORLD_MIN_X
		var span_z: float = TownBuilder.WORLD_MAX_Z - TownBuilder.WORLD_MIN_Z
		return Vector2(
			clampf((wpos.x - TownBuilder.WORLD_MIN_X) / span_x, 0.0, 1.0) * sz.x,
			clampf((wpos.z - TownBuilder.WORLD_MIN_Z) / span_z, 0.0, 1.0) * sz.y
		)

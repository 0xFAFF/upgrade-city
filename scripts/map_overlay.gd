class_name MapOverlay
extends CanvasLayer

## Fullscreen Map = Upgrades Overview screen (M / Tab).
## Displays the live 4x4 town, active routes, car stats, records, and EVERY drive-thru upgrade,
## vehicle bay, and city improvement. Purchases stay strictly drive-thru in the world —
## clicking any item on the map or list pins a 3D Waypoint directly to its drive-thru pad!

var car: CarController
var is_open: bool = false

var _root: Control
var _map_canvas: TownMapCanvas
var _list_vbox: VBoxContainer
var _header_stats: Label


func setup(p_car: CarController) -> void:
	car = p_car
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 15
	_build_ui()
	_root.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_map"):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and (
		(event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE)
		or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B)
	):
		set_open(false)
		get_viewport().set_input_as_handled()


func toggle() -> void:
	set_open(not is_open)


func set_open(open_flag: bool) -> void:
	is_open = open_flag
	_root.visible = is_open
	get_tree().paused = is_open
	if is_open:
		_rebuild_upgrade_list()
		_map_canvas.queue_redraw()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	# Dark backdrop
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.06, 0.10, 0.86)
	_root.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	_root.add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	margin.add_child(outer)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	outer.add_child(header)

	var title := Label.new()
	title.text = "UPGRADE CITY — TOWN MAP & UPGRADES"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
	header.add_child(title)

	_header_stats = Label.new()
	_header_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_header_stats.add_theme_font_size_override("font_size", 18)
	_header_stats.add_theme_color_override("font_color", Color(0.55, 0.98, 0.68))
	header.add_child(_header_stats)

	var close_btn := Button.new()
	close_btn.text = "RESUME [M / TAB]"
	close_btn.custom_minimum_size = Vector2(165, 38)
	close_btn.pressed.connect(func() -> void: set_open(false))
	header.add_child(close_btn)

	# Subtitle notice explaining drive-thru-only mechanic
	var sub := Label.new()
	sub.text = "Drive-thru an upgrade station to purchase. Click on an upgrade or a location to set a waypoint."
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94))
	outer.add_child(sub)

	# Main split: Left = Interactive 4x4 Town Map, Right = Upgrade & City Progress Directory
	var hsplit := HBoxContainer.new()
	hsplit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hsplit.add_theme_constant_override("separation", 20)
	outer.add_child(hsplit)

	# Left map frame
	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var msb := StyleBoxFlat.new()
	msb.bg_color = Color(0.08, 0.11, 0.16)
	msb.border_color = Color(0.32, 0.66, 0.95)
	msb.set_border_width_all(2)
	msb.set_corner_radius_all(10)
	msb.set_content_margin_all(10)
	map_frame.add_theme_stylebox_override("panel", msb)
	hsplit.add_child(map_frame)

	_map_canvas = TownMapCanvas.new()
	_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.car = car
	_map_canvas.waypoint_picked.connect(_on_waypoint_picked)
	map_frame.add_child(_map_canvas)

	# Right sidebar: scrollable list of Car Upgrades, Vehicles, City Improvements & Records
	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(430, 0)
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.08, 0.10, 0.15, 0.96)
	ssb.border_color = Color(0.28, 0.36, 0.48)
	ssb.set_border_width_all(2)
	ssb.set_corner_radius_all(10)
	ssb.set_content_margin_all(12)
	side_panel.add_theme_stylebox_override("panel", ssb)
	hsplit.add_child(side_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_panel.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_vbox)


func _on_waypoint_picked(pos: Vector3, label: String, color: Color) -> void:
	GameState.set_manual_waypoint(pos, label, color)
	AudioSynth.play_blip(660.0, 0.08)
	_map_canvas.queue_redraw()


func _rebuild_upgrade_list() -> void:
	for c in _list_vbox.get_children():
		c.queue_free()

	var best_rate: String = "$%d/m" % int(round(GameState.best_money_per_min)) if GameState.best_money_per_min > 1.0 else "--"
	var best_loop: String = "%.1fs" % GameState.best_trip_time if GameState.best_trip_time < INF else "--"
	_header_stats.text = "Cash: $%d   |   Rate: $%d/m   |   Best: %s   |   Best Loop: %s" % [
		GameState.money,
		int(round(GameState.current_money_per_min)),
		best_rate,
		best_loop,
	]

	# Clear Waypoint button if one is pinned
	if GameState.manual_waypoint_pos != Vector3.INF:
		var clr := Button.new()
		clr.text = "Clear Pinned Waypoint (%s)" % GameState.manual_waypoint_label
		clr.pressed.connect(func() -> void:
			GameState.clear_manual_waypoint()
			_rebuild_upgrade_list()
			_map_canvas.queue_redraw()
		)
		_list_vbox.add_child(clr)

	# Section 1: Car & Mail Upgrades (Post Office & Auto Upgrade Alley)
	_add_section_header("CAR & MAIL UPGRADES (Drive-Thru)")
	for upg_id in GameConfig.CAR_UPGRADE_ORDER:
		var cfg: Dictionary = GameConfig.CAR_UPGRADES[upg_id]
		var lv: int = int(GameState.upgrade_levels[upg_id])
		var max_lv: int = int(cfg["max_level"])
		var maxed: bool = lv >= max_lv
		var cost: int = 0 if maxed else GameState.get_upgrade_cost(upg_id)
		var status: String = "MAXED" if maxed else "$%d" % cost
		var ready: bool = (not maxed) and GameState.can_afford(cost)
		var zone_pos: Vector3 = _find_zone_pos("car_upgrade", upg_id)
		_add_directory_row(
			"%s (Lv.%d/%d)" % [cfg["name"], lv, max_lv],
			str(cfg["desc"]),
			status,
			Color(0.24, 0.96, 0.50) if ready else (Color(1.0, 0.84, 0.25) if maxed else Color(0.65, 0.72, 0.82)),
			zone_pos,
			str(cfg["name"]),
			cfg["color"]
		)

	# Section 2: City Improvements (City Hall SE Block — Cash Permit + Quarry Stone!)
	_add_section_header("CITY HALL IMPROVEMENTS (Cash + Quarry Stone)")
	for cid in GameConfig.CITY_IMPROVEMENT_ORDER:
		var cfg: Dictionary = GameConfig.CITY_IMPROVEMENTS[cid]
		var st: String = GameState.get_city_state(cid)
		var cost: int = int(cfg["cost"])
		var stone_req: int = int(cfg["stone_cost"])
		var status: String
		var badge_col: Color
		if st == "built":
			status = "BUILT"
			badge_col = Color(0.32, 0.86, 1.0)
		elif st == "under_construction":
			status = "STONE %d/%d" % [int(GameState.city_stone_delivered[cid]), stone_req]
			badge_col = Color(1.0, 0.72, 0.20)
		else:
			var req: String = str(cfg.get("requires", ""))
			if not req.is_empty() and not bool(GameState.city_improvements.get(req, false)):
				status = "LOCKED (Lv.2)"
				badge_col = Color(0.50, 0.54, 0.62)
			else:
				status = "$%d + %d St" % [cost, stone_req]
				badge_col = Color(1.0, 0.86, 0.22) if GameState.can_afford(cost) else Color(0.65, 0.72, 0.82)
		var zone_pos: Vector3 = _find_zone_pos("city_upgrade", cid)
		_add_directory_row(
			str(cfg["name"]),
			str(cfg["desc"]),
			status,
			badge_col,
			zone_pos,
			str(cfg["name"]),
			cfg["color"]
		)

	# Section 3: Vehicles (Motor Dealership SW Block)
	_add_section_header("MOTOR DEALERSHIP (SW Block — Drive-Thru)")
	for vid in GameConfig.VEHICLE_ORDER:
		var cfg: Dictionary = GameConfig.VEHICLES[vid]
		var unlocked: bool = bool(GameState.unlocked_vehicles[vid])
		var active_now: bool = GameState.active_vehicle_id == vid
		var cost: int = int(cfg["cost"])
		var status: String = "ACTIVE" if active_now else ("SWAP" if unlocked else "$%d" % cost)
		var ready: bool = (not unlocked) and GameState.can_afford(cost)
		var zone_pos: Vector3 = _find_zone_pos("vehicle_bay", vid)
		_add_directory_row(
			str(cfg["name"]),
			str(cfg["tagline"]),
			status,
			Color(0.24, 0.96, 0.50) if ready else (Color(0.45, 0.88, 1.0) if unlocked else Color(0.88, 0.62, 0.45)),
			zone_pos,
			str(cfg["name"]),
			cfg["color"]
		)


func _add_section_header(txt: String) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color(1.0, 0.84, 0.34))
	_list_vbox.add_child(l)


func _add_directory_row(
	title: String,
	desc: String,
	badge: String,
	badge_col: Color,
	world_pos: Vector3,
	wp_label: String,
	wp_col: Color
) -> void:
	var btn := Button.new()
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0, 52)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.15, 0.22)
	sb.border_color = Color(badge_col.r, badge_col.g, badge_col.b, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	btn.add_theme_stylebox_override("normal", sb)
	btn.pressed.connect(func() -> void:
		_on_waypoint_picked(world_pos, wp_label, wp_col)
		_rebuild_upgrade_list()
	)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hbox)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(left)

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", Color.WHITE)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(t_lbl)

	var d_lbl := Label.new()
	d_lbl.text = desc
	d_lbl.add_theme_font_size_override("font_size", 11)
	d_lbl.add_theme_color_override("font_color", Color(0.68, 0.75, 0.84))
	d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(d_lbl)

	var b_lbl := Label.new()
	b_lbl.text = badge
	b_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b_lbl.add_theme_font_size_override("font_size", 15)
	b_lbl.add_theme_color_override("font_color", badge_col)
	b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(b_lbl)

	_list_vbox.add_child(btn)


func _find_zone_pos(ztype: String, zid: String) -> Vector3:
	for z in GameState.map_zones:
		if str(z["type"]) == ztype and str(z["id"]) == zid:
			return Vector3(z["pos"])
	return Vector3.ZERO


## Interactive 2D top-down renderer of the 4x4 town with clickable drive-thru nodes
class TownMapCanvas extends Control:
	signal waypoint_picked(pos: Vector3, label: String, color: Color)

	var car: CarController
	var _click_targets: Array[Dictionary] = []

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var mpos: Vector2 = event.position
			var best_d: float = 28.0
			var picked: Dictionary = {}
			for ct in _click_targets:
				var d: float = mpos.distance_to(ct["screen"])
				if d < best_d:
					best_d = d
					picked = ct
			if not picked.is_empty():
				waypoint_picked.emit(picked["pos"], picked["label"], picked["color"])

	func _draw() -> void:
		_click_targets.clear()
		var span_x: float = TownBuilder.WORLD_MAX_X - TownBuilder.WORLD_MIN_X
		var span_z: float = TownBuilder.WORLD_MAX_Z - TownBuilder.WORLD_MIN_Z
		var scale_f: float = minf((size.x - 24.0) / span_x, (size.y - 24.0) / span_z)
		var map_size := Vector2(span_x * scale_f, span_z * scale_f)
		var origin: Vector2 = (size - map_size) * 0.5
		var font: Font = ThemeDB.fallback_font

		# Full world green backdrop
		draw_rect(Rect2(origin, map_size), Color(0.15, 0.30, 0.18))

		# Terraced hillside backdrop (locked until purchased at City Hall)
		var hill_built: bool = bool(GameState.city_improvements["hillside"])
		var t1_tl := _w2s(Vector3(TownBuilder.TOWN_MIN_X, 0.0, -205.0), origin, scale_f)
		var t1_br := _w2s(Vector3(TownBuilder.TOWN_MAX_X, 0.0, -146.0), origin, scale_f)
		var t2_tl := _w2s(Vector3(TownBuilder.TOWN_MIN_X, 0.0, TownBuilder.WORLD_MIN_Z), origin, scale_f)
		var t2_br := _w2s(Vector3(TownBuilder.TOWN_MAX_X, 0.0, -205.0), origin, scale_f)
		if hill_built:
			draw_rect(Rect2(t1_tl, t1_br - t1_tl), Color(0.20, 0.36, 0.22))
			draw_rect(Rect2(t2_tl, t2_br - t2_tl), Color(0.25, 0.42, 0.26))
			draw_string(font, _w2s(Vector3(-60.0, 0.0, -244.0), origin, scale_f), "HILLSIDE TERRACES", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.88, 0.96, 0.88, 0.85))
		else:
			draw_rect(Rect2(t2_tl, t1_br - t2_tl), Color(0.11, 0.16, 0.14))
			draw_string(font, _w2s(Vector3(-110.0, 0.0, -202.0), origin, scale_f), "HILLSIDE (LOCKED - CITY HALL)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.70, 0.76, 0.74, 0.72))

		# West winding dirt road -> Trailer Store -> Stone Quarry
		var dirt_px: float = maxf(6.0, 20.0 * scale_f)
		for i in range(TownBuilder.DIRT_ROAD_POINTS.size() - 1):
			var p0 := TownBuilder.DIRT_ROAD_POINTS[i]
			var p1 := TownBuilder.DIRT_ROAD_POINTS[i + 1]
			draw_line(_w2s(Vector3(p0.x, 0.0, p0.y), origin, scale_f), _w2s(Vector3(p1.x, 0.0, p1.y), origin, scale_f), Color(0.56, 0.40, 0.24), dirt_px)
		var q_tl := _w2s(Vector3(-698.0, 0.0, -70.0), origin, scale_f)
		var q_br := _w2s(Vector3(-620.0, 0.0, 2.0), origin, scale_f)
		draw_rect(Rect2(q_tl, q_br - q_tl), Color(0.42, 0.40, 0.36))
		draw_string(font, _w2s(Vector3(-692.0, 0.0, -80.0), origin, scale_f), "STONE QUARRY", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.98, 0.90, 0.50))

		# East Drift Test Track circuit + skidpad
		var dt_tl := _w2s(Vector3(TownBuilder.TOWN_MAX_X, 0.0, -149.0), origin, scale_f)
		var dt_br := _w2s(Vector3(TownBuilder.WORLD_MAX_X, 0.0, 149.0), origin, scale_f)
		draw_rect(Rect2(dt_tl, dt_br - dt_tl), Color(0.20, 0.23, 0.28))
		for inf in [
			Rect2(_w2s(Vector3(289.0, 0.0, -95.0), origin, scale_f), _w2s(Vector3(499.0, 0.0, -53.0), origin, scale_f) - _w2s(Vector3(289.0, 0.0, -95.0), origin, scale_f)),
			Rect2(_w2s(Vector3(289.0, 0.0, 53.0), origin, scale_f),  _w2s(Vector3(499.0, 0.0, 95.0), origin, scale_f) - _w2s(Vector3(289.0, 0.0, 53.0), origin, scale_f)),
			Rect2(_w2s(Vector3(498.0, 0.0, -43.0), origin, scale_f), _w2s(Vector3(558.0, 0.0, 43.0), origin, scale_f) - _w2s(Vector3(498.0, 0.0, -43.0), origin, scale_f)),
		]:
			draw_rect(inf, Color(0.16, 0.32, 0.19))
		draw_arc(_w2s(Vector3(364.0, 0.0, 0.0), origin, scale_f), 34.0 * scale_f, 0.0, TAU, 24, Color(0.94, 0.80, 0.22), 1.5)
		draw_string(font, _w2s(Vector3(320.0, 0.0, -118.0), origin, scale_f), "DRIFT TEST TRACK", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.88, 0.35))

		# 5 North-South avenues & 5 East-West streets (breaking z=68 across City Hall!)
		var road_px: float = TownBuilder.ROAD_WIDTH * scale_f
		var town_top_y: float = _w2s(Vector3(0.0, 0.0, -146.0), origin, scale_f).y
		var town_bot_y: float = _w2s(Vector3(0.0, 0.0, TownBuilder.WORLD_MAX_Z), origin, scale_f).y
		var town_left_x: float = _w2s(Vector3(TownBuilder.TOWN_MIN_X, 0.0, 0.0), origin, scale_f).x
		var town_right_x: float = _w2s(Vector3(TownBuilder.TOWN_MAX_X, 0.0, 0.0), origin, scale_f).x
		for rx_w in TownBuilder.ROAD_X:
			var rx: float = _w2s(Vector3(rx_w, 0.0, 0.0), origin, scale_f).x
			draw_line(Vector2(rx, town_top_y), Vector2(rx, town_bot_y), Color(0.22, 0.25, 0.30), road_px)
		for rz_w in TownBuilder.ROAD_Z:
			var rz: float = _w2s(Vector3(0.0, 0.0, rz_w), origin, scale_f).y
			if is_equal_approx(rz_w, 68.0):
				var gap_l: float = _w2s(Vector3(10.0, 0.0, 68.0), origin, scale_f).x
				var gap_r: float = _w2s(Vector3(106.0, 0.0, 68.0), origin, scale_f).x
				draw_line(Vector2(town_left_x, rz), Vector2(gap_l, rz), Color(0.22, 0.25, 0.30), road_px)
				draw_line(Vector2(gap_r, rz), Vector2(town_right_x, rz), Color(0.22, 0.25, 0.30), road_px)
			else:
				draw_line(Vector2(town_left_x, rz), Vector2(town_right_x, rz), Color(0.22, 0.25, 0.30), road_px)

		# Hillside terrace roads & ramps (once unlocked)
		if hill_built:
			var hill_road_px: float = 18.0 * scale_f
			for hz in [-183.0, -229.0]:
				var hy: float = _w2s(Vector3(0.0, 0.0, hz), origin, scale_f).y
				draw_line(Vector2(town_left_x + 3.0, hy), Vector2(town_right_x - 3.0, hy), Color(0.28, 0.31, 0.37), hill_road_px)
			for rx in [-116.0, 116.0]:
				draw_line(_w2s(Vector3(rx, 0.0, -136.0), origin, scale_f), _w2s(Vector3(rx, 0.0, -183.0), origin, scale_f), Color(0.30, 0.34, 0.40), hill_road_px)
			for rx in [-174.0, 0.0, 174.0]:
				draw_line(_w2s(Vector3(rx, 0.0, -183.0), origin, scale_f), _w2s(Vector3(rx, 0.0, -229.0), origin, scale_f), Color(0.34, 0.38, 0.45), hill_road_px)

		# Rectangular 4x4 block pads & landmark labels (with 2-block City Hall campus!)
		var blk_px_x: float = TownBuilder.BLOCK_SIZE_X * scale_f
		var blk_px_z: float = TownBuilder.BLOCK_SIZE_Z * scale_f
		for gx in range(4):
			for gz in range(4):
				if gx == 2 and gz == 3:
					continue
				if gx == 2 and gz == 2:
					var ch_tl := _w2s(Vector3(10.0, 0.0, 10.0), origin, scale_f)
					var ch_br := _w2s(Vector3(106.0, 0.0, 126.0), origin, scale_f)
					draw_rect(Rect2(ch_tl, ch_br - ch_tl), Color(0.36, 0.34, 0.22))
					var ch_c := (ch_tl + ch_br) * 0.5
					draw_string(font, ch_c + Vector2(-34.0, 4.0), "CITY HALL", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.94, 0.55))
					continue
				var wpos := Vector3(TownBuilder.BLOCK_CENTERS_X[gx], 0.0, TownBuilder.BLOCK_CENTERS_Z[gz])
				var sp := _w2s(wpos, origin, scale_f)
				var col := Color(0.20, 0.36, 0.24)
				var btitle: String = ""
				if gx == 1 and gz == 1:
					col = Color(0.16, 0.32, 0.56)
					btitle = "POST OFFICE"
				elif gx == 2 and gz == 1:
					col = Color(0.46, 0.24, 0.14)
					btitle = "UPGRADES"
				elif gx == 1 and gz == 2:
					col = Color(0.14, 0.38, 0.46)
					btitle = "DEALERSHIP"
				draw_rect(Rect2(sp - Vector2(blk_px_x, blk_px_z) * 0.5, Vector2(blk_px_x, blk_px_z)), col)
				if not btitle.is_empty():
					draw_string(font, sp + Vector2(-blk_px_x * 0.36, 4.0), btitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 1.0, 1.0, 0.78))

		# All registered drive-thru pads (Post Office, Upgrades, Vehicles, City Hall)
		for z in GameState.map_zones:
			var sp := _w2s(z["pos"], origin, scale_f)
			var ztype: String = str(z["type"])
			var zid: String = str(z["id"])
			var col: Color = z["color"]
			var tag: String = str(z.get("short", z["name"]))
			var affordable: bool = false

			if ztype == "car_upgrade":
				if GameState.is_upgrade_maxed(zid):
					tag += " MAX"
					col = Color(0.96, 0.82, 0.22)
				else:
					var c: int = GameState.get_upgrade_cost(zid)
					affordable = GameState.can_afford(c)
					tag += " $%d" % c
			elif ztype == "city_upgrade":
				var cst: String = GameState.get_city_state(zid)
				var ccfg: Dictionary = GameConfig.CITY_IMPROVEMENTS[zid]
				if cst == "built":
					tag += " OK"
					col = Color(0.32, 0.84, 1.0)
				elif cst == "under_construction":
					tag += " %d/%d" % [int(GameState.city_stone_delivered[zid]), int(ccfg["stone_cost"])]
					col = Color(1.0, 0.68, 0.16)
				else:
					var req: String = str(ccfg.get("requires", ""))
					if not req.is_empty() and not bool(GameState.city_improvements.get(req, false)):
						tag += " LOCKED"
						col = Color(0.48, 0.52, 0.60)
					else:
						var c: int = int(ccfg["cost"])
						affordable = GameState.can_afford(c)
						tag += " $%d" % c
			elif ztype == "vehicle_bay":
				if bool(GameState.unlocked_vehicles[zid]):
					tag = "SWAP"
				else:
					var c: int = int(GameConfig.VEHICLES[zid]["cost"])
					affordable = GameState.can_afford(c)
					tag = "$%d" % c

			if affordable:
				draw_circle(sp, 10.5, Color(0.25, 1.0, 0.50, 0.35))
				draw_arc(sp, 10.5, 0.0, TAU, 18, Color(0.30, 1.0, 0.55), 2.0)

			draw_circle(sp, 6.0, col)
			draw_string(font, sp + Vector2(8, 4), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

			_click_targets.append({
				"screen": sp,
				"pos": z["pos"],
				"label": str(z["name"]),
				"color": col,
			})

		# Active house dropoffs (also clickable!)
		for d in GameState.active_dropoff_positions:
			var sp := _w2s(d["pos"], origin, scale_f)
			var ex: bool = bool(d["express"])
			var pz: bool = bool(d.get("pizza", false))
			var col: Color = Color(1.0, 0.34, 0.16) if pz else (Color(1.0, 0.84, 0.16) if ex else Color(0.22, 0.96, 0.48))
			draw_circle(sp, 9.0 if pz else (8.0 if ex else 6.5), col)
			draw_arc(sp, 11.5 if pz else 10.5, 0.0, TAU, 16, col, 2.0)
			_click_targets.append({
				"screen": sp,
				"pos": d["pos"],
				"label": "Hot Pizza Dropoff" if pz else ("Gold Express Dropoff" if ex else "Mail Dropoff"),
				"color": col,
			})

		# Pinned manual waypoint pulse ring
		if GameState.manual_waypoint_pos != Vector3.INF:
			var wp := _w2s(GameState.manual_waypoint_pos, origin, scale_f)
			draw_arc(wp, 14.0, 0.0, TAU, 24, GameState.manual_waypoint_color, 3.0)

		# Player car heading marker
		if car != null:
			var cp := _w2s(car.global_position, origin, scale_f)
			var fwd := -car.global_transform.basis.z
			var ang: float = atan2(fwd.z, fwd.x)
			var tip := cp + Vector2(cos(ang), sin(ang)) * 12.0
			var lft := cp + Vector2(cos(ang + 2.45), sin(ang + 2.45)) * 8.5
			var rgt := cp + Vector2(cos(ang - 2.45), sin(ang - 2.45)) * 8.5
			draw_colored_polygon(PackedVector2Array([tip, lft, rgt]), Color.WHITE)
			draw_polyline(PackedVector2Array([tip, lft, rgt, tip]), Color(0.05, 0.08, 0.14), 2.0)

	func _w2s(wpos: Vector3, origin: Vector2, scale_f: float) -> Vector2:
		return origin + Vector2(
			(wpos.x - TownBuilder.WORLD_MIN_X) * scale_f,
			(wpos.z - TownBuilder.WORLD_MIN_Z) * scale_f
		)

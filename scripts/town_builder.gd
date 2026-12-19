class_name TownBuilder
extends Node3D

## Procedurally builds the 4x4 low-poly town grid, wide fast avenues,
## Post Office drive-thru hub, Auto Upgrade Alley, Dealership Motor Pool,
## City Hall Improvements Plaza, 24 residential houses, and live City Improvements.

signal zone_triggered(zone: DriveThruZone, car: CarController)

const BLOCK_SIZE_X: float = 96.0
const BLOCK_SIZE_Z: float = 48.0
const ROAD_WIDTH: float = 20.0
const ROAD_X: Array[float] = [-232.0, -116.0, 0.0, 116.0, 232.0]
const ROAD_Z: Array[float] = [-136.0, -68.0, 0.0, 68.0, 136.0]
const BLOCK_CENTERS_X: Array[float] = [-174.0, -58.0, 58.0, 174.0]
const BLOCK_CENTERS_Z: Array[float] = [-102.0, -34.0, 34.0, 102.0]
const WORLD_MIN_X: float = -710.0
const TOWN_MIN_X: float = -246.0
const TOWN_MAX_X: float = 246.0
const WORLD_MAX_X: float = 560.0
const WORLD_MIN_Z: float = -262.0
const WORLD_MAX_Z: float = 150.0

const DIRT_ROAD_POINTS: Array[Vector2] = [
	Vector2(-242.0, 0.0),
	Vector2(-326.0, 0.0),
	Vector2(-406.0, 72.0),
	Vector2(-494.0, 38.0),
	Vector2(-572.0, -72.0),
	Vector2(-656.0, -34.0),
]

var house_dropoffs: Array[Dictionary] = [] # {zone: DriveThruZone, house_pos: Vector3, id: String}
var post_office_zone: DriveThruZone

var _hillside_root: Node3D
var _north_guardrail_root: Node3D
var _pizza_root: Node3D
var _express_root: Node3D
var _stunt_root: Node3D
var _showroom_cars: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()

var _dash_xforms: Array[Transform3D] = []
var _crosswalk_xforms: Array[Transform3D] = []
var _tree_trunk_xforms: Array[Transform3D] = []
var _tree_crown_xforms: Array[Array] = [[], [], []]
var _hill_xforms: Array[Transform3D] = []
var _hill_cap_xforms: Array[Transform3D] = []
var _lamp_pole_xforms: Array[Transform3D] = []
var _lamp_head_xforms: Array[Transform3D] = []
var _clouds_root: Node3D

# Shared stylized materials
var _asphalt_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D
var _sidewalk_mat: StandardMaterial3D
var _grass_mat: StandardMaterial3D
var _trunk_mat: StandardMaterial3D
var _leaf_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	_rng.seed = 202604
	_init_materials()
	_build_ground_and_roads()
	_build_drift_track()
	_build_dirt_road_and_quarry()
	_build_perimeter()
	_build_all_blocks()
	_build_clouds()
	_finalize_batched_multimeshes()
	_build_city_improvement_placeholders()
	GameState.city_improved.connect(_on_city_improved)


func _process(delta: float) -> void:
	for sc in _showroom_cars:
		sc.rotation.y += delta * 0.85
	if _clouds_root:
		_clouds_root.position.x += delta * 1.4
		if _clouds_root.position.x > 160.0:
			_clouds_root.position.x -= 320.0


func _init_materials() -> void:
	_asphalt_mat = _mat(Color(0.18, 0.20, 0.24), 0.90)
	_line_mat = _mat(Color(0.92, 0.76, 0.18), 0.75)
	_sidewalk_mat = _mat(Color(0.64, 0.67, 0.70), 0.88)
	_grass_mat = _mat(Color(0.24, 0.54, 0.26), 0.94)
	_trunk_mat = _mat(Color(0.38, 0.24, 0.14), 0.92)
	_leaf_mats = [
		_mat(Color(0.18, 0.48, 0.22), 0.88),
		_mat(Color(0.22, 0.56, 0.26), 0.88),
		_mat(Color(0.30, 0.60, 0.22), 0.88),
	]


func _build_ground_and_roads() -> void:
	# Vast wild-grass base beneath & outside the entire 1.5x map
	_add_static_box(self, Vector3(2200.0, 1.0, 1400.0), Vector3(-70.0, -0.52, -55.0), _mat(Color(0.24, 0.52, 0.26), 0.94), "wild_grass")

	# Single flat drivable asphalt slab covering the entire rectangular 4x4 road grid (zero seams/bumps!)
	var span_x: float = TOWN_MAX_X - TOWN_MIN_X
	var span_z: float = WORLD_MAX_Z - (-150.0)
	_add_static_box(self, Vector3(span_x, 0.5, span_z), Vector3(0.0, -0.25, 0.0), _asphalt_mat)

	# Dashed yellow centerlines along all 5 North-South avenues (ROAD_X)
	var dash_step: float = 9.5
	for rx in ROAD_X:
		var z_cur: float = -140.0
		while z_cur <= 140.0:
			var near_inter: bool = false
			for rz in ROAD_Z:
				if absf(z_cur - rz) < 11.0:
					near_inter = true
					break
			if not near_inter:
				_dash_xforms.append(Transform3D(Basis.IDENTITY, Vector3(rx, 0.02, z_cur)))
			z_cur += dash_step

	# Dashed yellow centerlines along all 5 East-West streets (ROAD_Z) — broken across the 2-block City Hall!
	var rot_90 := Basis(Vector3.UP, PI * 0.5)
	for rz in ROAD_Z:
		var x_cur: float = -236.0
		while x_cur <= 236.0:
			var near_inter: bool = false
			for rx in ROAD_X:
				if absf(x_cur - rx) < 11.0:
					near_inter = true
					break
			var inside_city_hall: bool = is_equal_approx(rz, 68.0) and x_cur > 6.0 and x_cur < 110.0
			if not near_inter and not inside_city_hall:
				_dash_xforms.append(Transform3D(rot_90, Vector3(x_cur, 0.02, rz)))
			x_cur += dash_step

	# Crisp crosswalk stripes at intersections (skipping the closed road edges into City Hall)
	for rx in ROAD_X:
		for rz in ROAD_Z:
			var closed_east: bool = is_equal_approx(rx, 0.0) and is_equal_approx(rz, 68.0)
			var closed_west: bool = is_equal_approx(rx, 116.0) and is_equal_approx(rz, 68.0)
			for s in range(-2, 3):
				var off: float = float(s) * 2.8
				_crosswalk_xforms.append(Transform3D(Basis.IDENTITY, Vector3(rx + off, 0.02, rz - 10.2)))
				_crosswalk_xforms.append(Transform3D(Basis.IDENTITY, Vector3(rx + off, 0.02, rz + 10.2)))
				if not closed_west:
					_crosswalk_xforms.append(Transform3D(rot_90, Vector3(rx - 10.2, 0.02, rz + off)))
				if not closed_east:
					_crosswalk_xforms.append(Transform3D(rot_90, Vector3(rx + 10.2, 0.02, rz + off)))


func _build_terraced_hillside() -> void:
	if _hillside_root.get_child_count() > 0:
		return
	if _north_guardrail_root != null:
		_north_guardrail_root.queue_free()
		_north_guardrail_root = null

	# 2-tier scenic terraced neighborhood climbing north of the 4x4 town (z = -104 to -194)
	var stone_mat := _mat(Color(0.62, 0.64, 0.68), 0.85)
	var rail_mat := _mat(Color(0.84, 0.86, 0.90), 0.65)
	var accent_mat := _mat(Color(0.92, 0.34, 0.24), 0.60)
	var ramp_mat := _mat(Color(0.96, 0.34, 0.66), 0.45, 0.1, Color(0.96, 0.34, 0.66), 0.35)
	var wall_palette: Array[Color] = [
		Color(0.96, 0.91, 0.80), Color(0.86, 0.92, 0.96),
		Color(0.96, 0.86, 0.82), Color(0.90, 0.95, 0.86),
	]
	var roof_palette: Array[Color] = [
		Color(0.78, 0.30, 0.24), Color(0.24, 0.46, 0.72),
		Color(0.82, 0.50, 0.20), Color(0.30, 0.58, 0.44),
	]

	var h_dashes: Array[Transform3D] = []
	var h_trunks: Array[Transform3D] = []
	var h_crowns: Array[Transform3D] = []

	# --- TIER 1: Ramps from town (y=0, z=-146) up to Terrace 1 (y=6.0, z=-174) ---
	for rx in [-116.0, 116.0]:
		_add_ramp_wedge(_hillside_root, 16.0, 28.0, 6.0, Vector3(rx, 0.0, -160.0), 0.0, _asphalt_mat)
		_add_ramp_curbs(_hillside_root, 16.0, 28.0, 6.0, Vector3(rx, 0.0, -160.0), 0.0, rail_mat)

	# Terrace 1 grass overlook shelves & stone retaining walls between/outside the two ramps
	var t1_shelves: Array[Array] = [[-245.0, -124.0], [-108.0, 108.0], [124.0, 245.0]]
	for span in t1_shelves:
		var x0: float = float(span[0])
		var x1: float = float(span[1])
		var w: float = x1 - x0
		var cx: float = (x0 + x1) * 0.5
		_add_static_box(_hillside_root, Vector3(w, 6.0, 26.0), Vector3(cx, 3.0, -161.0), stone_mat, "town_grass")
		_add_mesh_box(_hillside_root, Vector3(w - 0.6, 0.14, 25.0), Vector3(cx, 6.07, -161.0), _grass_mat, false)
		_add_static_box(_hillside_root, Vector3(w, 1.0, 0.8), Vector3(cx, 6.5, -148.4), rail_mat)

	# Terrace 1 boulevard (y = 6.0, z = -174..-192, center z = -183)
	_add_static_box(_hillside_root, Vector3(490.0, 6.0, 18.0), Vector3(0.0, 3.0, -183.0), _asphalt_mat)
	var dash_x: float = -234.0
	var rot_h := Basis(Vector3.UP, PI * 0.5)
	while dash_x <= 234.0:
		h_dashes.append(Transform3D(rot_h, Vector3(dash_x, 6.02, -183.0)))
		dash_x += 9.5

	# 5 Terraced houses on Tier 1 overlook shelves facing the Terrace 1 road
	var t1_houses: Array[float] = [-186.0, -64.0, 0.0, 68.0, 186.0]
	for idx in range(t1_houses.size()):
		var hx: float = t1_houses[idx]
		var hpos := Vector3(hx, 6.14, -161.5)
		var ppos := Vector3(hx, 6.0, -178.5)
		_build_low_poly_house(hpos, PI, wall_palette[idx % wall_palette.size()], roof_palette[idx % roof_palette.size()])
		var tpos := Vector3(hx + (11.0 if idx % 2 == 0 else -11.0), 6.14, -161.0)
		h_trunks.append(Transform3D(Basis.IDENTITY, tpos + Vector3(0.0, 0.95, 0.0)))
		h_crowns.append(Transform3D(Basis.IDENTITY, tpos + Vector3(0.0, 3.1, 0.0)))

		var hid: String = "hill_t1_%d" % idx
		var dz := _spawn_zone({
			"type": "dropoff",
			"id": hid,
			"title": "DELIVER MAIL",
			"color": Color(0.20, 0.92, 0.45),
			"size": Vector3(7.5, 4.5, 9.5),
			"cooldown": 0.40,
			"has_arch": false,
			"has_beacon": true,
		}, ppos, PI * 0.5)
		dz.set_zone_active(false)
		house_dropoffs.append({
			"id": hid,
			"zone": dz,
			"house_pos": hpos + Vector3(0.0, 2.5, 0.0),
			"pad_pos": ppos,
		})

	# --- TIER 2: Ramps from Terrace 1 (y=6.0, z=-192) up to Terrace 2 (y=12.0, z=-220) ---
	for rx in [-174.0, 0.0, 174.0]:
		_add_static_box(_hillside_root, Vector3(16.0, 6.0, 28.0), Vector3(rx, 3.0, -206.0), stone_mat)
		_add_ramp_wedge(_hillside_root, 16.0, 28.0, 6.0, Vector3(rx, 6.0, -206.0), 0.0, _asphalt_mat)
		_add_ramp_curbs(_hillside_root, 16.0, 28.0, 6.0, Vector3(rx, 6.0, -206.0), 0.0, rail_mat)

	# Terrace 2 retaining embankment walls (leaving an open jump lip at x = 28..38 for the Hillside Stunt Ramp!)
	var t2_walls: Array[Array] = [[-245.0, -182.0], [-166.0, -8.0], [8.0, 166.0], [182.0, 245.0]]
	for span in t2_walls:
		var x0: float = float(span[0])
		var x1: float = float(span[1])
		var w: float = x1 - x0
		var cx: float = (x0 + x1) * 0.5
		_add_static_box(_hillside_root, Vector3(w, 12.0, 28.0), Vector3(cx, 6.0, -206.0), stone_mat, "town_grass")
		_add_mesh_box(_hillside_root, Vector3(w - 0.6, 0.14, 27.0), Vector3(cx, 12.07, -206.0), _grass_mat, false)
		if x0 < 28.0 and x1 > 38.0:
			_add_static_box(_hillside_root, Vector3(28.0 - x0, 1.0, 0.8), Vector3((x0 + 28.0) * 0.5, 12.5, -192.4), rail_mat)
			_add_static_box(_hillside_root, Vector3(x1 - 38.0, 1.0, 0.8), Vector3((38.0 + x1) * 0.5, 12.5, -192.4), rail_mat)
		else:
			_add_static_box(_hillside_root, Vector3(w, 1.0, 0.8), Vector3(cx, 12.5, -192.4), rail_mat)

	# Hillside Overlook Stunt Ramp on Terrace 2 (x = 33, launching South over Terrace 1 into downtown!)
	_add_ramp_wedge(_hillside_root, 8.0, 16.0, 3.6, Vector3(33.0, 12.0, -208.0), PI, ramp_mat)
	var hill_ring := DriveThruZone.new()
	hill_ring.position = Vector3(33.0, 16.6, -188.0)
	hill_ring.rotation.y = PI
	_hillside_root.add_child(hill_ring)
	hill_ring.setup({
		"type": "stunt_ring",
		"id": "stunt_hillside",
		"title": "+$35 HILLSIDE JUMP!",
		"color": Color(1.0, 0.84, 0.16),
		"size": Vector3(7.6, 7.6, 4.2),
		"cooldown": 2.0,
		"has_arch": false,
		"has_beacon": false,
	})
	hill_ring.triggered.connect(func(z: DriveThruZone, c: CarController) -> void: zone_triggered.emit(z, c))

	# Terrace 2 upper ridge boulevard (y = 12.0, z = -220..-238, center z = -229)
	_add_static_box(_hillside_root, Vector3(490.0, 12.0, 18.0), Vector3(0.0, 6.0, -229.0), _asphalt_mat)
	dash_x = -234.0
	while dash_x <= 234.0:
		h_dashes.append(Transform3D(rot_h, Vector3(dash_x, 12.02, -229.0)))
		dash_x += 9.5

	# Upper hilltop residential terrace behind Terrace 2 (y = 12.0, z = -238..-262)
	_add_static_box(_hillside_root, Vector3(490.0, 12.24, 24.0), Vector3(0.0, 6.12, -250.0), _sidewalk_mat, "town_grass")
	_add_mesh_box(_hillside_root, Vector3(488.0, 0.08, 22.0), Vector3(0.0, 12.28, -250.0), _grass_mat, false)

	# 5 Hilltop houses overlooking the entire town!
	var t2_houses: Array[float] = [-174.0, -87.0, 0.0, 87.0, 174.0]
	for idx in range(t2_houses.size()):
		var hx: float = t2_houses[idx]
		var hpos := Vector3(hx, 12.28, -249.5)
		var ppos := Vector3(hx, 12.0, -233.5)
		_build_low_poly_house(hpos, 0.0, wall_palette[(idx + 2) % wall_palette.size()], roof_palette[(idx + 1) % roof_palette.size()])
		for tx_off in [-14.0, 14.0]:
			var tpos := Vector3(hx + tx_off, 12.28, -250.0)
			h_trunks.append(Transform3D(Basis.IDENTITY, tpos + Vector3(0.0, 0.95, 0.0)))
			h_crowns.append(Transform3D(Basis.IDENTITY, tpos + Vector3(0.0, 3.1, 0.0)))

		var hid: String = "hill_t2_%d" % idx
		var dz := _spawn_zone({
			"type": "dropoff",
			"id": hid,
			"title": "DELIVER MAIL",
			"color": Color(0.20, 0.92, 0.45),
			"size": Vector3(7.5, 4.5, 9.5),
			"cooldown": 0.40,
			"has_arch": false,
			"has_beacon": true,
		}, ppos, PI * 0.5)
		dz.set_zone_active(false)
		house_dropoffs.append({
			"id": hid,
			"zone": dz,
			"house_pos": hpos + Vector3(0.0, 2.5, 0.0),
			"pad_pos": ppos,
		})

	# Guardrails boxing the hillside sides & north crest
	_add_static_box(_hillside_root, Vector3(492.0, 1.4, 1.4), Vector3(0.0, 12.9, -261.0), rail_mat)
	_add_mesh_box(_hillside_root, Vector3(492.0, 0.22, 1.5), Vector3(0.0, 13.65, -261.0), accent_mat, false)
	for sx in [-245.0, 245.0]:
		_add_static_box(_hillside_root, Vector3(1.4, 1.4, 48.0), Vector3(sx, 6.7, -170.0), rail_mat)
		_add_static_box(_hillside_root, Vector3(1.4, 1.4, 70.0), Vector3(sx, 12.7, -226.0), rail_mat)

	# Batch hillside road dashes & trees into 3 MultiMeshes
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.32, 0.03, 4.2)
	_spawn_multimesh(dash_mesh, _line_mat, h_dashes, false)
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.32
	trunk_mesh.height = 1.9
	trunk_mesh.radial_segments = 6
	_spawn_multimesh(trunk_mesh, _trunk_mat, h_trunks, false)
	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.15
	crown_mesh.bottom_radius = 1.65
	crown_mesh.height = 3.2
	crown_mesh.radial_segments = 7
	_spawn_multimesh(crown_mesh, _leaf_mats[0], h_crowns, true)


func _build_drift_track() -> void:
	# Dedicated 1.5x Drift & Speed Test Track east of town (x = 246..560, z = -150..+150)
	var track_asphalt := _mat(Color(0.16, 0.18, 0.22), 0.88)
	var kerb_red := _mat(Color(0.88, 0.20, 0.18), 0.65)
	var kerb_white := _mat(Color(0.94, 0.94, 0.94), 0.65)
	var wall_mat := _mat(Color(0.78, 0.80, 0.84), 0.70)
	var accent_mat := _mat(Color(0.92, 0.32, 0.24), 0.60)

	_add_static_box(self, Vector3(314.0, 0.5, 300.0), Vector3(403.0, -0.25, 0.0), track_asphalt)

	# Infield grass islands shaping a flowing ~30m-wide circuit + S-chicane + central skidpad
	_add_static_box(self, Vector3(210.0, 0.04, 42.0), Vector3(394.0, 0.02, -74.0), _grass_mat, "town_grass")
	_add_static_box(self, Vector3(210.0, 0.04, 42.0), Vector3(394.0, 0.02, 74.0), _grass_mat, "town_grass")
	_add_static_box(self, Vector3(60.0, 0.04, 86.0), Vector3(528.0, 0.02, 0.0), _grass_mat, "town_grass")
	_add_static_box(self, Vector3(48.0, 0.8, 72.0), Vector3(532.0, 0.4, 0.0), _grass_mat, "town_grass")

	var kerbs: Array[Dictionary] = [
		{"pos": Vector3(289.0, 0.03, -95.0), "size": Vector3(26.0, 0.04, 2.5)},
		{"pos": Vector3(499.0, 0.03, -95.0), "size": Vector3(26.0, 0.04, 2.5)},
		{"pos": Vector3(289.0, 0.03, 95.0),  "size": Vector3(26.0, 0.04, 2.5)},
		{"pos": Vector3(499.0, 0.03, 95.0),  "size": Vector3(26.0, 0.04, 2.5)},
		{"pos": Vector3(497.0, 0.03, -44.0), "size": Vector3(2.6, 0.04, 32.0)},
		{"pos": Vector3(497.0, 0.03, 44.0),  "size": Vector3(2.6, 0.04, 32.0)},
		{"pos": Vector3(454.0, 0.03, 0.0),   "size": Vector3(2.6, 0.04, 46.0)},
	]
	for idx in range(kerbs.size()):
		var k: Dictionary = kerbs[idx]
		var sz: Vector3 = k["size"]
		var kp: Vector3 = k["pos"]
		var along_x: bool = sz.x > sz.z
		var segs: int = 6
		for s in range(segs):
			var mat: Material = kerb_red if (s % 2 == 0) else kerb_white
			if along_x:
				var sw: float = sz.x / float(segs)
				var sx: float = kp.x - sz.x * 0.5 + sw * (float(s) + 0.5)
				_add_mesh_box(self, Vector3(sw, sz.y, sz.z), Vector3(sx, kp.y, kp.z), mat, false)
			else:
				var sd: float = sz.z / float(segs)
				var sz_p: float = kp.z - sz.z * 0.5 + sd * (float(s) + 0.5)
				_add_mesh_box(self, Vector3(sz.x, sz.y, sd), Vector3(kp.x, kp.y, sz_p), mat, false)

	# Skidpad concentric drift rings at (364, 0, 0)
	var skid_center := Vector3(364.0, 0.025, 0.0)
	for ring_r in [16.0, 34.0]:
		var seg_count: int = 28
		for s in range(seg_count):
			var a: float = (float(s) / float(seg_count)) * TAU
			var rp: Vector3 = skid_center + Vector3(cos(a) * ring_r, 0.0, sin(a) * ring_r)
			var dash := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.5, 0.03, 2.8)
			dash.mesh = bm
			dash.position = rp
			dash.rotation.y = -a
			dash.material_override = _line_mat if ring_r < 24.0 else kerb_white
			dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(dash)

	_add_mesh_box(self, Vector3(1.4, 1.6, 1.4), skid_center + Vector3(0.0, 0.8, 0.0), kerb_red, false)

	# Dashed racing centerlines along the long North & South straights
	var rot_h := Basis(Vector3.UP, PI * 0.5)
	var x_cur: float = 280.0
	while x_cur <= 525.0:
		_dash_xforms.append(Transform3D(rot_h, Vector3(x_cur, 0.02, -122.0)))
		_dash_xforms.append(Transform3D(rot_h, Vector3(x_cur, 0.02, 122.0)))
		x_cur += 12.0

	# Pit Entry overhead gantry sign at x = 252, z = 0
	for sz in [-14.0, 14.0]:
		_add_static_box(self, Vector3(0.8, 6.2, 0.8), Vector3(252.0, 3.1, sz), wall_mat)
	_add_mesh_box(self, Vector3(1.0, 1.2, 29.0), Vector3(252.0, 6.4, 0.0), accent_mat, false)
	var sign_lbl := Label3D.new()
	sign_lbl.text = "DRIFT TEST TRACK"
	sign_lbl.font_size = 76
	sign_lbl.outline_size = 16
	sign_lbl.modulate = Color(1.0, 0.90, 0.28)
	sign_lbl.pixel_size = 0.018
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.position = Vector3(252.0, 9.2, 0.0)
	add_child(sign_lbl)

	# Outer guardrails enclosing the East Drift Track
	_add_static_box(self, Vector3(314.0, 1.3, 1.4), Vector3(403.0, 0.65, -149.0), wall_mat)
	_add_mesh_box(self, Vector3(314.0, 0.22, 1.5), Vector3(403.0, 1.35, -149.0), accent_mat, false)
	_add_static_box(self, Vector3(314.0, 1.3, 1.4), Vector3(403.0, 0.65, 149.0), wall_mat)
	_add_mesh_box(self, Vector3(314.0, 0.22, 1.5), Vector3(403.0, 1.35, 149.0), accent_mat, false)
	_add_static_box(self, Vector3(1.4, 1.3, 300.0), Vector3(559.0, 0.65, 0.0), wall_mat)
	_add_mesh_box(self, Vector3(1.5, 0.22, 300.0), Vector3(559.0, 1.35, 0.0), accent_mat, false)

	GameState.register_map_zone({
		"type": "landmark",
		"id": "drift_track",
		"name": "Drift Test Track",
		"short": "TRACK",
		"pos": Vector3(295.0, 0.0, 0.0),
		"color": Color(0.96, 0.36, 0.26),
	})


func _build_dirt_road_and_quarry() -> void:
	# Long 1.5x winding packed-dirt road heading West from town to the Trailer Store & Stone Quarry!
	var dirt_mat := _mat(Color(0.54, 0.39, 0.24), 0.95)
	var dirt_edge_mat := _mat(Color(0.42, 0.30, 0.18), 0.96)
	var rock_mat := _mat(Color(0.50, 0.52, 0.56), 0.92)
	var rock_dark := _mat(Color(0.38, 0.40, 0.44), 0.94)
	var wood_mat := _mat(Color(0.46, 0.30, 0.16), 0.88)
	var barn_red := _mat(Color(0.76, 0.24, 0.20), 0.72)
	var crane_yellow := _mat(Color(0.95, 0.76, 0.14), 0.45)

	_add_static_box(self, Vector3(490.0, 0.5, 340.0), Vector3(-490.0, -0.25, 0.0), _grass_mat, "wild_grass")

	var road_w: float = 20.0
	for i in range(DIRT_ROAD_POINTS.size() - 1):
		var p0: Vector2 = DIRT_ROAD_POINTS[i]
		var p1: Vector2 = DIRT_ROAD_POINTS[i + 1]
		var mid: Vector2 = (p0 + p1) * 0.5
		var diff: Vector2 = p1 - p0
		var seg_len: float = diff.length() + road_w * 0.55
		var yaw: float = atan2(-diff.x, -diff.y)

		var seg_node := Node3D.new()
		seg_node.position = Vector3(mid.x, 0.0, mid.y)
		seg_node.rotation.y = yaw
		add_child(seg_node)
		_add_mesh_box(seg_node, Vector3(road_w + 3.0, 0.02, seg_len), Vector3(0.0, 0.01, 0.0), dirt_edge_mat, false)
		_add_static_box(seg_node, Vector3(road_w, 0.04, seg_len), Vector3(0.0, 0.02, 0.0), dirt_mat, "dirt")

		var side_n := Vector2(-diff.y, diff.x).normalized()
		for side in [-1.0, 1.0]:
			var prop_p: Vector2 = mid + side_n * side * _rng.randf_range(20.0, 34.0)
			if prop_p.x < -340.0 and prop_p.x > -615.0:
				_add_tree(self, Vector3(prop_p.x, 0.0, prop_p.y), _rng.randf_range(1.2, 1.8))

	# West entrance wooden gantry sign at x = -252, z = 0
	for sz in [-14.0, 14.0]:
		_add_static_box(self, Vector3(0.8, 6.2, 0.8), Vector3(-252.0, 3.1, sz), wood_mat)
	_add_mesh_box(self, Vector3(1.0, 1.1, 29.0), Vector3(-252.0, 6.3, 0.0), wood_mat, false)
	var gate_lbl := Label3D.new()
	gate_lbl.text = "TRAILER STORE & QUARRY"
	gate_lbl.font_size = 74
	gate_lbl.outline_size = 16
	gate_lbl.modulate = Color(1.0, 0.86, 0.42)
	gate_lbl.pixel_size = 0.018
	gate_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	gate_lbl.position = Vector3(-252.0, 9.0, 0.0)
	add_child(gate_lbl)

	# --- TRAILER STORE right along the dirt road outside town (x = -308, z = -26) ---
	var store_center := Vector3(-308.0, 0.0, -26.0)
	_add_static_box(self, Vector3(48.0, 0.04, 30.0), store_center + Vector3(0.0, 0.02, 4.0), dirt_mat, "dirt")
	_add_static_box(self, Vector3(24.0, 5.8, 10.0), store_center + Vector3(0.0, 2.9, -10.0), barn_red)
	_add_mesh_box(self, Vector3(25.0, 0.8, 11.0), store_center + Vector3(0.0, 6.1, -10.0), wood_mat, false)
	var store_lbl := Label3D.new()
	store_lbl.text = "TRAILER STORE"
	store_lbl.font_size = 72
	store_lbl.outline_size = 16
	store_lbl.modulate = Color(0.55, 1.0, 0.65)
	store_lbl.pixel_size = 0.017
	store_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	store_lbl.position = store_center + Vector3(0.0, 9.2, -10.0)
	add_child(store_lbl)

	var buy_pos := Vector3(-294.0, 0.0, -15.0)
	_spawn_zone({
		"type": "buy_trailer",
		"id": "buy_trailer",
		"title": "BUY TRAILER\n$10",
		"color": Color(0.24, 0.95, 0.48),
		"size": Vector3(7.5, 4.5, 7.5),
		"cooldown": 1.1,
		"has_arch": true,
		"has_beacon": true,
	}, buy_pos, PI * 0.5)
	GameState.register_map_zone({
		"type": "buy_trailer",
		"id": "buy_trailer",
		"name": "Trailer Store (Buy $10)",
		"short": "TRAILERS",
		"pos": buy_pos,
		"color": Color(0.24, 0.95, 0.48),
	})

	var sell_pos := Vector3(-322.0, 0.0, -15.0)
	_spawn_zone({
		"type": "sell_trailer",
		"id": "sell_trailer",
		"title": "SELL TRAILER\n+$10",
		"color": Color(0.98, 0.66, 0.20),
		"size": Vector3(7.5, 4.5, 7.5),
		"cooldown": 1.1,
		"has_arch": true,
		"has_beacon": false,
	}, sell_pos, PI * 0.5)

	# --- STONE QUARRY at the end of the winding dirt road (x = -660, z = -34) ---
	var q_center := Vector3(-660.0, 0.0, -34.0)
	_add_static_box(self, Vector3(78.0, 0.04, 72.0), q_center + Vector3(0.0, 0.02, 0.0), dirt_edge_mat, "dirt")

	_add_static_box(self, Vector3(16.0, 14.0, 76.0), q_center + Vector3(-38.0, 7.0, 0.0), rock_dark)
	_add_static_box(self, Vector3(12.0, 7.0, 66.0), q_center + Vector3(-26.0, 3.5, 0.0), rock_mat)
	_add_static_box(self, Vector3(72.0, 12.0, 14.0), q_center + Vector3(-4.0, 6.0, -38.0), rock_dark)
	_add_static_box(self, Vector3(66.0, 9.0, 14.0), q_center + Vector3(-6.0, 4.5, 38.0), rock_mat)

	_add_static_box(self, Vector3(4.5, 12.0, 4.5), q_center + Vector3(-16.0, 6.0, -18.0), crane_yellow)
	_add_mesh_box(self, Vector3(16.0, 1.5, 1.5), q_center + Vector3(-8.0, 12.2, -18.0), crane_yellow, false)
	for b_off in [Vector3(-14.0, 1.6, 16.0), Vector3(-9.0, 1.2, 20.0), Vector3(-17.0, 2.2, 20.0)]:
		_add_static_box(self, Vector3(5.0, 3.4, 5.0), q_center + b_off, rock_mat)

	var q_lbl := Label3D.new()
	q_lbl.text = "STONE QUARRY"
	q_lbl.font_size = 86
	q_lbl.outline_size = 18
	q_lbl.modulate = Color(0.98, 0.88, 0.45)
	q_lbl.pixel_size = 0.022
	q_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	q_lbl.position = q_center + Vector3(-10.0, 16.5, 0.0)
	add_child(q_lbl)

	var stone_pos := q_center + Vector3(5.0, 0.0, 0.0)
	_spawn_zone({
		"type": "stone_pickup",
		"id": "quarry_stone",
		"title": "STONE QUARRY\nPICKUP STONE",
		"color": Color(0.84, 0.74, 0.42),
		"size": Vector3(12.0, 4.8, 15.0),
		"cooldown": 0.55,
		"has_arch": true,
		"has_beacon": true,
	}, stone_pos)

	GameState.register_map_zone({
		"type": "stone_pickup",
		"id": "quarry_stone",
		"name": "Stone Quarry (Pickup Stone)",
		"short": "QUARRY",
		"pos": stone_pos,
		"color": Color(0.84, 0.74, 0.42),
	})


func _build_perimeter() -> void:
	var wall_mat := _mat(Color(0.78, 0.80, 0.84), 0.7)
	var stripe_mat := _mat(Color(0.92, 0.32, 0.24), 0.6)
	var half_x: float = TOWN_MAX_X - 1.0
	var half_z: float = WORLD_MAX_Z - 1.0
	var len_x: float = TOWN_MAX_X - TOWN_MIN_X

	# South guardrail
	_add_static_box(self, Vector3(len_x, 1.3, 1.4), Vector3(0.0, 0.65, half_z), wall_mat)
	_add_mesh_box(self, Vector3(len_x, 0.22, 1.5), Vector3(0.0, 1.35, half_z), stripe_mat, false)

	# West & East guardrails split cleanly around z = -16..+16 entrances
	_add_static_box(self, Vector3(1.4, 1.3, 134.0), Vector3(-half_x, 0.65, -83.0), wall_mat)
	_add_static_box(self, Vector3(1.4, 1.3, 134.0), Vector3(-half_x, 0.65, 83.0), wall_mat)
	_add_mesh_box(self, Vector3(1.5, 0.22, 134.0), Vector3(-half_x, 1.35, -83.0), stripe_mat, false)
	_add_mesh_box(self, Vector3(1.5, 0.22, 134.0), Vector3(-half_x, 1.35, 83.0), stripe_mat, false)

	_add_static_box(self, Vector3(1.4, 1.3, 134.0), Vector3(half_x, 0.65, -83.0), wall_mat)
	_add_static_box(self, Vector3(1.4, 1.3, 134.0), Vector3(half_x, 0.65, 83.0), wall_mat)
	_add_mesh_box(self, Vector3(1.5, 0.22, 134.0), Vector3(half_x, 1.35, -83.0), stripe_mat, false)
	_add_mesh_box(self, Vector3(1.5, 0.22, 134.0), Vector3(half_x, 1.35, 83.0), stripe_mat, false)

	# Temporary North guardrail removed when the Hillside Terrace Expansion is built!
	_north_guardrail_root = Node3D.new()
	_north_guardrail_root.name = "NorthGuardrail"
	add_child(_north_guardrail_root)
	_add_static_box(_north_guardrail_root, Vector3(len_x, 1.3, 1.4), Vector3(0.0, 0.65, -147.0), wall_mat)
	_add_mesh_box(_north_guardrail_root, Vector3(len_x, 0.22, 1.5), Vector3(0.0, 1.35, -147.0), stripe_mat, false)

	# Scenic distant mountains strictly outside the rectangular town + hillside bounds (batched!)
	var box_cx: float = (WORLD_MIN_X + WORLD_MAX_X) * 0.5
	var box_cz: float = (WORLD_MIN_Z + WORLD_MAX_Z) * 0.5
	var box_hx: float = (WORLD_MAX_X - WORLD_MIN_X) * 0.5
	var box_hz: float = (WORLD_MAX_Z - WORLD_MIN_Z) * 0.5

	for i in range(30):
		var ang: float = (float(i) / 30.0) * TAU + _rng.randf_range(-0.07, 0.07)
		var dx: float = cos(ang)
		var dz: float = sin(ang)
		var rad: float = _rng.randf_range(22.0, 42.0)
		var h: float = _rng.randf_range(16.0, 38.0)

		# Ray-to-AABB distance along (dx, dz) guarantees wide clearance even on corners!
		var tx: float = (box_hx + rad + 36.0) / maxf(0.001, absf(dx))
		var tz: float = (box_hz + rad + 36.0) / maxf(0.001, absf(dz))
		var dist: float = minf(tx, tz) + _rng.randf_range(8.0, 46.0)
		var pos := Vector3(box_cx + dx * dist, h * 0.5 - 0.5, box_cz + dz * dist)
		var b := Basis.IDENTITY.scaled(Vector3(rad, h, rad))
		_hill_xforms.append(Transform3D(b, pos))
		# Snow/rock cap on taller mountains
		if h > 22.0:
			var cap_h: float = h * 0.28
			var cap_rad: float = rad * 0.50
			var cap_pos := Vector3(box_cx + dx * dist, h - cap_h * 0.5 - 0.45, box_cz + dz * dist)
			_hill_cap_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(cap_rad, cap_h, cap_rad)), cap_pos))

	for i in range(52):
		var ang: float = _rng.randf_range(0.0, TAU)
		var dx: float = cos(ang)
		var dz: float = sin(ang)
		var tx: float = (box_hx + 10.0) / maxf(0.001, absf(dx))
		var tz: float = (box_hz + 10.0) / maxf(0.001, absf(dz))
		var dist: float = minf(tx, tz) + _rng.randf_range(2.0, 22.0)
		_add_tree(self, Vector3(box_cx + dx * dist, 0.0, box_cz + dz * dist), _rng.randf_range(1.1, 1.8))


func _build_all_blocks() -> void:
	for gx in range(4):
		for gz in range(4):
			if gx == 2 and gz == 3:
				continue # Merged into the 2-block City Hall Civic Campus!
			var center := Vector3(BLOCK_CENTERS_X[gx], 0.0, BLOCK_CENTERS_Z[gz])
			if gx == 1 and gz == 1:
				_build_post_office_block(center)
			elif gx == 2 and gz == 1:
				_build_upgrade_alley_block(center)
			elif gx == 1 and gz == 2:
				_build_dealership_block(center)
			elif gx == 2 and gz == 2:
				# Spans both (2, 2) and (2, 3), centered across z = 68 to break the grid!
				_build_city_hall_block(Vector3(BLOCK_CENTERS_X[2], 0.0, 68.0))
			else:
				_build_residential_block(center, gx, gz)


func _build_post_office_block(center: Vector3) -> void:
	# Paved open lot so the drive-thru lane is silky smooth at full speed
	var lot_mat := _mat(Color(0.32, 0.35, 0.40), 0.85)
	_add_mesh_box(self, Vector3(BLOCK_SIZE_X, 0.04, BLOCK_SIZE_Z), center + Vector3(0.0, 0.02, 0.0), lot_mat, false)

	# Post Office HQ building on the west side of the long block
	var wall_mat := _mat(Color(0.18, 0.44, 0.84), 0.65)
	var trim_mat := _mat(Color(0.98, 0.80, 0.16), 0.45)
	var roof_mat := _mat(Color(0.14, 0.30, 0.60), 0.70)
	var bpos: Vector3 = center + Vector3(-14.0, 0.0, -3.5)

	_add_static_box(self, Vector3(20.0, 7.5, 16.0), bpos + Vector3(0.0, 3.75, 0.0), wall_mat)
	_add_mesh_box(self, Vector3(20.6, 0.9, 16.6), bpos + Vector3(0.0, 7.8, 0.0), trim_mat, false)
	_add_mesh_box(self, Vector3(19.0, 1.2, 15.0), bpos + Vector3(0.0, 8.6, 0.0), roof_mat, false)

	# Big floating building sign
	var sign_lbl := Label3D.new()
	sign_lbl.text = "POST OFFICE HQ"
	sign_lbl.font_size = 76
	sign_lbl.outline_size = 16
	sign_lbl.modulate = Color(1.0, 0.88, 0.25)
	sign_lbl.pixel_size = 0.018
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.position = bpos + Vector3(0.0, 11.4, 0.0)
	add_child(sign_lbl)

	# Open full-speed drive-thru lane running straight North-South through East side of the block!
	var lane_pos: Vector3 = center + Vector3(16.0, 0.0, 0.0)
	GameState.post_office_pos = lane_pos

	# Overhead blue drive-thru canopy (pillars safely outside the 11m lane)
	_add_mesh_box(self, Vector3(12.5, 0.55, 16.0), lane_pos + Vector3(0.0, 5.4, 0.0), wall_mat, false)
	_add_mesh_box(self, Vector3(12.8, 0.22, 16.3), lane_pos + Vector3(0.0, 5.75, 0.0), trim_mat, false)
	for sz in [-7.2, 7.2]:
		_add_static_box(self, Vector3(0.7, 5.4, 0.7), lane_pos + Vector3(5.6, 2.7, sz), trim_mat)

	post_office_zone = _spawn_zone({
		"type": "pickup",
		"id": "post_office",
		"title": "POST OFFICE\nPICKUP MAIL",
		"color": Color(0.20, 0.66, 1.0),
		"size": Vector3(8.5, 4.5, 14.0),
		"cooldown": 0.45,
		"has_arch": false,
		"has_beacon": true,
	}, lane_pos)

	GameState.register_map_zone({
		"type": "pickup",
		"id": "post_office",
		"name": "Post Office HQ",
		"pos": lane_pos,
		"color": Color(0.20, 0.66, 1.0),
	})

	# Post Office Mail Supply upgrade pad right next to the mail pickup!
	var mail_cfg: Dictionary = GameConfig.CAR_UPGRADES["mail_supply"]
	var mail_upg_pos: Vector3 = center + Vector3(1.0, 0.0, 10.5)
	_spawn_zone({
		"type": "car_upgrade",
		"id": "mail_supply",
		"title": mail_cfg["short"],
		"color": mail_cfg["color"],
		"size": Vector3(6.8, 4.5, 6.8),
		"cooldown": 0.90,
		"has_arch": true,
		"has_beacon": true,
	}, mail_upg_pos, PI * 0.5)

	GameState.register_map_zone({
		"type": "car_upgrade",
		"id": "mail_supply",
		"name": mail_cfg["name"],
		"short": mail_cfg["short"],
		"pos": mail_upg_pos,
		"color": mail_cfg["color"],
	})


func _build_upgrade_alley_block(center: Vector3) -> void:
	# Wide smooth asphalt garage apron — 3 spacious drive-thru lanes along North edge, 3 along South edge
	var lot_mat := _mat(Color(0.28, 0.30, 0.35), 0.85)
	_add_mesh_box(self, Vector3(BLOCK_SIZE_X, 0.04, BLOCK_SIZE_Z), center + Vector3(0.0, 0.02, 0.0), lot_mat, false)

	# Central sleek Auto Garage building (narrow in Z so both North & South aprons are super wide!)
	var wall_mat := _mat(Color(0.86, 0.38, 0.16), 0.62)
	var dark_mat := _mat(Color(0.18, 0.20, 0.24), 0.70)
	_add_static_box(self, Vector3(44.0, 5.6, 8.0), center + Vector3(0.0, 2.8, 0.0), wall_mat)
	_add_mesh_box(self, Vector3(44.8, 0.7, 8.6), center + Vector3(0.0, 5.8, 0.0), dark_mat, false)

	var sign_lbl := Label3D.new()
	sign_lbl.text = "AUTO UPGRADE ALLEY"
	sign_lbl.font_size = 72
	sign_lbl.outline_size = 16
	sign_lbl.modulate = Color(1.0, 0.72, 0.28)
	sign_lbl.pixel_size = 0.017
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.position = center + Vector3(0.0, 9.2, 0.0)
	add_child(sign_lbl)

	# 7 Drive-Thru Car Upgrade Pads: 4 on North strip, 3 on South strip of the 96m block!
	var north_x: Array[float] = [-34.0, -11.5, 11.5, 34.0]
	var south_x: Array[float] = [-28.0, 0.0, 28.0]
	for idx in range(GameConfig.GARAGE_UPGRADE_ORDER.size()):
		var upg_id: String = GameConfig.GARAGE_UPGRADE_ORDER[idx]
		var cfg: Dictionary = GameConfig.CAR_UPGRADES[upg_id]
		var is_north: bool = idx < 4
		var row_z: float = -16.0 if is_north else 16.0
		var col_x: float = north_x[idx] if is_north else south_x[idx - 4]
		var pos: Vector3 = center + Vector3(col_x, 0.0, row_z)

		_spawn_zone({
			"type": "car_upgrade",
			"id": upg_id,
			"title": cfg["short"],
			"color": cfg["color"],
			"size": Vector3(6.8, 4.5, 6.2),
			"cooldown": 0.90,
			"has_arch": true,
			"has_beacon": true,
		}, pos, PI * 0.5)

		GameState.register_map_zone({
			"type": "car_upgrade",
			"id": upg_id,
			"name": cfg["name"],
			"short": cfg["short"],
			"pos": pos,
			"color": cfg["color"],
		})


func _build_dealership_block(center: Vector3) -> void:
	# Paved open motor pool lot with 3 wide drive-thru vehicle bays
	var lot_mat := _mat(Color(0.30, 0.33, 0.38), 0.85)
	_add_mesh_box(self, Vector3(BLOCK_SIZE_X, 0.04, BLOCK_SIZE_Z), center + Vector3(0.0, 0.02, 0.0), lot_mat, false)

	var sign_lbl := Label3D.new()
	sign_lbl.text = "MOTOR DEALERSHIP"
	sign_lbl.font_size = 72
	sign_lbl.outline_size = 16
	sign_lbl.modulate = Color(0.55, 0.92, 1.0)
	sign_lbl.pixel_size = 0.017
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.position = center + Vector3(-20.0, 9.0, 0.0)
	add_child(sign_lbl)

	# Showroom office on west side
	_add_static_box(self, Vector3(12.0, 5.2, 24.0), center + Vector3(-22.0, 2.6, 0.0), _mat(Color(0.20, 0.64, 0.78), 0.55))

	var z_slots: Array[float] = [-10.0, 0.0, 10.0]
	for idx in range(GameConfig.VEHICLE_ORDER.size()):
		var vid: String = GameConfig.VEHICLE_ORDER[idx]
		var cfg: Dictionary = GameConfig.VEHICLES[vid]
		var pad_pos: Vector3 = center + Vector3(16.0, 0.0, z_slots[idx])

		_spawn_zone({
			"type": "vehicle_bay",
			"id": vid,
			"title": cfg["name"],
			"color": cfg["color"],
			"size": Vector3(7.5, 4.5, 6.8),
			"cooldown": 1.15,
			"has_arch": true,
			"has_beacon": true,
		}, pad_pos)

		# Rotating showroom preview pedestal right next to the bay (clear of driving path)
		var ped_pos: Vector3 = center + Vector3(2.0, 0.0, z_slots[idx])
		_add_static_box(self, Vector3(4.2, 0.55, 4.2), ped_pos + Vector3(0.0, 0.275, 0.0), _mat(Color(0.84, 0.86, 0.90), 0.45))
		var preview := _build_mini_car_preview(cfg)
		preview.position = ped_pos + Vector3(0.0, 0.62, 0.0)
		add_child(preview)
		_showroom_cars.append(preview)

		GameState.register_map_zone({
			"type": "vehicle_bay",
			"id": vid,
			"name": cfg["name"],
			"pos": pad_pos,
			"color": cfg["color"],
		})


func _build_city_hall_block(center: Vector3) -> void:
	# Grand 2-block Civic Campus (64m x 80m) spanning across the old z=48 street to break up the grid!
	var campus_w: float = BLOCK_SIZE_X
	var campus_d: float = BLOCK_SIZE_Z * 2.0 + ROAD_WIDTH # 80m!
	var plaza_mat := _mat(Color(0.68, 0.72, 0.76), 0.80)
	_add_mesh_box(self, Vector3(campus_w, 0.06, campus_d), center + Vector3(0.0, 0.03, 0.0), plaza_mat, false)

	# Landscaped civic park lawns flanking the grand building
	_add_static_box(self, Vector3(16.0, 0.24, 52.0), center + Vector3(-22.0, 0.12, 0.0), _sidewalk_mat, "town_grass")
	_add_mesh_box(self, Vector3(14.0, 0.06, 50.0), center + Vector3(-22.0, 0.26, 0.0), _grass_mat, false)
	_add_static_box(self, Vector3(16.0, 0.24, 52.0), center + Vector3(22.0, 0.12, 0.0), _sidewalk_mat, "town_grass")
	_add_mesh_box(self, Vector3(14.0, 0.06, 50.0), center + Vector3(22.0, 0.26, 0.0), _grass_mat, false)
	for sx in [-22.0, 22.0]:
		for sz in [-18.0, 0.0, 18.0]:
			_add_tree(self, center + Vector3(sx, 0.26, sz), 1.35)

	# Grand City Hall building straddling z = 48 (physically closes straight-through traffic!)
	var marble := _mat(Color(0.92, 0.92, 0.90), 0.58)
	var gold := _mat(Color(0.95, 0.78, 0.22), 0.30, 0.35)
	_add_static_box(self, Vector3(24.0, 8.0, 26.0), center + Vector3(0.0, 4.0, 0.0), marble)
	_add_mesh_box(self, Vector3(25.2, 0.8, 27.2), center + Vector3(0.0, 8.2, 0.0), gold, false)
	_add_static_box(self, Vector3(11.0, 6.0, 11.0), center + Vector3(0.0, 11.4, 0.0), marble)
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 5.2
	sph.height = 6.2
	sph.radial_segments = 14
	sph.rings = 7
	dome.mesh = sph
	dome.position = center + Vector3(0.0, 15.6, 0.0)
	dome.material_override = gold
	add_child(dome)

	var sign_lbl := Label3D.new()
	sign_lbl.text = "CITY HALL CAMPUS\nIMPROVEMENTS"
	sign_lbl.font_size = 76
	sign_lbl.outline_size = 16
	sign_lbl.modulate = Color(1.0, 0.92, 0.45)
	sign_lbl.pixel_size = 0.018
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.position = center + Vector3(0.0, 21.0, 0.0)
	add_child(sign_lbl)

	# 5 City Improvement Drive-Thru Pads cleanly placed on the North & South civic aprons of the 96x116m campus
	var slots: Array[Dictionary] = [
		{"offset": Vector3(-30.0, 0.0, -48.0), "yaw": PI * 0.5}, # Town Lv.2
		{"offset": Vector3(0.0, 0.0, -48.0),   "yaw": PI * 0.5}, # Town Lv.3
		{"offset": Vector3(30.0, 0.0, -48.0),  "yaw": PI * 0.5}, # Hillside
		{"offset": Vector3(-22.0, 0.0, 48.0),  "yaw": PI * 0.5}, # Express Mail
		{"offset": Vector3(22.0, 0.0, 48.0),   "yaw": PI * 0.5}, # Stunt Ramps
	]
	for idx in range(GameConfig.CITY_IMPROVEMENT_ORDER.size()):
		var cid: String = GameConfig.CITY_IMPROVEMENT_ORDER[idx]
		var cfg: Dictionary = GameConfig.CITY_IMPROVEMENTS[cid]
		var pos: Vector3 = center + Vector3(slots[idx]["offset"])

		_spawn_zone({
			"type": "city_upgrade",
			"id": cid,
			"title": cfg["short"],
			"color": cfg["color"],
			"size": Vector3(7.0, 4.5, 6.8),
			"cooldown": 1.1,
			"has_arch": true,
			"has_beacon": true,
		}, pos, float(slots[idx]["yaw"]))

		GameState.register_map_zone({
			"type": "city_upgrade",
			"id": cid,
			"name": cfg["name"],
			"short": cfg["short"],
			"pos": pos,
			"color": cfg["color"],
		})


func _build_residential_block(center: Vector3, gx: int, gz: int) -> void:
	# Long rectangular 64m x 32m residential block + raised sidewalk curb
	_add_static_box(self, Vector3(BLOCK_SIZE_X, 0.24, BLOCK_SIZE_Z), center + Vector3(0.0, 0.12, 0.0), _sidewalk_mat, "town_grass")
	_add_mesh_box(self, Vector3(BLOCK_SIZE_X - 2.4, 0.06, BLOCK_SIZE_Z - 2.4), center + Vector3(0.0, 0.26, 0.0), _grass_mat, false)

	var wall_palette: Array[Color] = [
		Color(0.95, 0.90, 0.80),
		Color(0.92, 0.82, 0.72),
		Color(0.84, 0.90, 0.94),
		Color(0.94, 0.86, 0.88),
		Color(0.88, 0.94, 0.84),
		Color(0.96, 0.92, 0.76),
	]
	var roof_palette: Array[Color] = [
		Color(0.76, 0.28, 0.24),
		Color(0.24, 0.44, 0.68),
		Color(0.78, 0.48, 0.20),
		Color(0.32, 0.56, 0.42),
		Color(0.56, 0.34, 0.58),
	]

	# Place 3 houses along the long 96m blocks facing North/South streets cleanly!
	var x_slots: Array[float] = [-30.0, 0.0, 30.0]
	for slot in range(3):
		var road_side: float = -1.0 if (gz == 0 or gz == 1) else 1.0
		if (gx + gz + slot) % 2 == 1:
			road_side = -road_side
		var hx: float = x_slots[slot]
		var house_pos: Vector3 = center + Vector3(hx, 0.26, road_side * 12.0)
		var pad_pos: Vector3 = center + Vector3(hx, 0.0, road_side * 29.5) # Flush in road curb lane!
		var pad_yaw: float = PI * 0.5
		var house_yaw: float = 0.0 if road_side > 0.0 else PI

		var wcol: Color = wall_palette[_rng.randi() % wall_palette.size()]
		var rcol: Color = roof_palette[_rng.randi() % roof_palette.size()]
		_build_low_poly_house(house_pos, house_yaw, wcol, rcol)

		var hid: String = "house_%d_%d_%d" % [gx, gz, slot]
		var dz := _spawn_zone({
			"type": "dropoff",
			"id": hid,
			"title": "DELIVER MAIL",
			"color": Color(0.20, 0.92, 0.45),
			"size": Vector3(6.8, 4.2, 8.8),
			"cooldown": 0.40,
			"has_arch": false,
			"has_beacon": true,
		}, pad_pos, pad_yaw)
		dz.set_zone_active(false)

		house_dropoffs.append({
			"id": hid,
			"zone": dz,
			"house_pos": house_pos + Vector3(0.0, 2.5, 0.0),
			"pad_pos": pad_pos,
		})

	# Add charming low-poly yard trees along the spacious block
	for t in range(4):
		var tx: float = _rng.randf_range(-27.0, 27.0)
		var tz: float = _rng.randf_range(-11.0, 11.0)
		if absf(tz) > 4.0 and (absf(tx) < 7.0 or absf(absf(tx) - 20.0) < 7.0):
			continue
		_add_tree(self, center + Vector3(tx, 0.26, tz), _rng.randf_range(0.85, 1.35))

	# Streetlamps on corners of long 96x48m residential blocks
	for corner in [Vector3(-46.5, 0.24, -22.5), Vector3(46.5, 0.24, 22.5)]:
		var lp: Vector3 = center + corner
		_lamp_pole_xforms.append(Transform3D(Basis.IDENTITY, lp + Vector3(0.0, 2.5, 0.0)))
		_lamp_head_xforms.append(Transform3D(Basis.IDENTITY, lp + Vector3(0.0, 5.05, 0.0)))


func _build_clouds() -> void:
	# Stylized low-poly fluffy clouds batched into a single MultiMesh that gently drifts across the sky
	_clouds_root = Node3D.new()
	_clouds_root.name = "Clouds"
	add_child(_clouds_root)

	var puff_xforms: Array[Transform3D] = []
	for i in range(22):
		var cx: float = _rng.randf_range(-240.0, 240.0)
		var cy: float = _rng.randf_range(56.0, 86.0)
		var cz: float = _rng.randf_range(-260.0, 190.0)
		var puffs: int = _rng.randi_range(3, 5)
		for p in range(puffs):
			var ox: float = _rng.randf_range(-11.0, 11.0)
			var oy: float = _rng.randf_range(-1.8, 2.8)
			var oz: float = _rng.randf_range(-6.0, 6.0)
			var sx: float = _rng.randf_range(12.0, 24.0)
			var sy: float = _rng.randf_range(3.5, 6.8)
			var sz: float = _rng.randf_range(8.5, 16.0)
			puff_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(sx, sy, sz)), Vector3(cx + ox, cy + oy, cz + oz)))

	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.albedo_color = Color(0.98, 0.99, 1.0, 0.92)
	cloud_mat.roughness = 1.0
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = puff_xforms.size()
	for i in range(puff_xforms.size()):
		mm.set_instance_transform(i, puff_xforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = cloud_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clouds_root.add_child(mmi)


func _build_low_poly_house(pos: Vector3, yaw: float, wall_col: Color, roof_col: Color) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)

	var w: float = _rng.randf_range(8.5, 10.6)
	var h: float = _rng.randf_range(4.2, 5.8)
	var d: float = _rng.randf_range(7.8, 9.5)

	var wall_mat := _mat(wall_col, 0.78)
	var roof_mat := _mat(roof_col, 0.72)
	var door_mat := _mat(Color(0.45, 0.26, 0.14), 0.75)
	var win_mat := _mat(Color(0.58, 0.80, 0.94), 0.22, 0.15)
	var post_mat := _mat(Color(0.20, 0.48, 0.88), 0.5)

	# House body (static collider so crashes feel chunky!)
	_add_static_box(root, Vector3(w, h, d), Vector3(0.0, h * 0.5, 0.0), wall_mat)

	# Pitched prism roof
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(w + 1.0, 2.7, d + 0.9)
	roof.mesh = prism
	roof.position = Vector3(0.0, h + 1.35, 0.0)
	roof.material_override = roof_mat
	root.add_child(roof)

	# Front door & glowing cozy windows
	_add_mesh_box(root, Vector3(1.5, 2.5, 0.15), Vector3(0.0, 1.25, d * 0.5 + 0.05), door_mat, false)
	for wx in [-w * 0.30, w * 0.30]:
		_add_mesh_box(root, Vector3(1.5, 1.4, 0.14), Vector3(wx, h * 0.58, d * 0.5 + 0.05), win_mat, false)

	# Cute curb mailbox right at the front yard edge
	_add_mesh_box(root, Vector3(0.18, 1.2, 0.18), Vector3(2.2, 0.6, d * 0.5 + 1.8), _trunk_mat, false)
	_add_mesh_box(root, Vector3(0.42, 0.38, 0.68), Vector3(2.2, 1.28, d * 0.5 + 1.8), post_mat, false)


func _build_city_improvement_placeholders() -> void:
	_hillside_root = Node3D.new()
	_hillside_root.name = "CityHillside"
	add_child(_hillside_root)

	_pizza_root = Node3D.new()
	_pizza_root.name = "CityPizzaParlor"
	add_child(_pizza_root)

	_express_root = Node3D.new()
	_express_root.name = "CityExpress"
	add_child(_express_root)

	_stunt_root = Node3D.new()
	_stunt_root.name = "CityStunts"
	add_child(_stunt_root)


func _on_city_improved(improvement_id: String) -> void:
	match improvement_id:
		"town_level_2":
			_construct_pizza_parlor()
		"hillside":
			_build_terraced_hillside()
		"express_mail":
			_construct_express_tower()
		"stunt_ramps":
			_construct_stunt_ramps()


func _construct_pizza_parlor() -> void:
	if _pizza_root.get_child_count() > 0:
		return
	# Iconic Pizza Parlor on the SW corner of the Post Office block, opening straight onto central boulevard z = 0!
	var p_pos := Vector3(-92.0, 0.0, -22.0)
	var wall_mat := _mat(Color(0.95, 0.90, 0.80), 0.72)
	var red_mat := _mat(Color(0.88, 0.20, 0.18), 0.55)
	var green_mat := _mat(Color(0.18, 0.68, 0.30), 0.55)

	_add_static_box(_pizza_root, Vector3(14.0, 5.5, 10.0), p_pos + Vector3(0.0, 2.75, -10.0), wall_mat)
	_add_mesh_box(_pizza_root, Vector3(14.6, 0.8, 10.6), p_pos + Vector3(0.0, 5.8, -10.0), red_mat, false)
	_add_mesh_box(_pizza_root, Vector3(14.6, 0.45, 2.4), p_pos + Vector3(0.0, 3.8, -4.2), green_mat, false)

	var sign_lbl := Label3D.new()
	sign_lbl.text = "PIZZA PARLOR"
	sign_lbl.font_size = 72
	sign_lbl.outline_size = 16
	sign_lbl.modulate = Color(1.0, 0.42, 0.26)
	sign_lbl.pixel_size = 0.017
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.position = p_pos + Vector3(0.0, 9.2, -10.0)
	_pizza_root.add_child(sign_lbl)

	var pad_pos := p_pos + Vector3(0.0, 0.0, 6.0)
	var dz := DriveThruZone.new()
	dz.position = pad_pos
	dz.rotation.y = PI * 0.5
	_pizza_root.add_child(dz)
	dz.setup({
		"type": "pizza_pickup",
		"id": "pizza_parlor",
		"title": "PIZZA PARLOR\nHOT PIZZA DELIVERY",
		"color": Color(0.96, 0.32, 0.22),
		"size": Vector3(8.5, 4.5, 8.5),
		"cooldown": 0.60,
		"has_arch": true,
		"has_beacon": true,
	})
	dz.triggered.connect(func(z: DriveThruZone, c: CarController) -> void: zone_triggered.emit(z, c))

	GameState.register_map_zone({
		"type": "pizza_pickup",
		"id": "pizza_parlor",
		"name": "Pizza Parlor (Timed Delivery)",
		"short": "PIZZA",
		"pos": pad_pos,
		"color": Color(0.96, 0.32, 0.22),
	})


func _construct_express_tower() -> void:
	if _express_root.get_child_count() > 0:
		return
	# Golden Express Dispatch Tower atop the Post Office HQ
	var gold := _mat(Color(1.0, 0.84, 0.18), 0.25, 0.4, Color(1.0, 0.78, 0.12), 1.1)
	var base := Vector3(-72.0, 9.2, -37.5)
	_add_mesh_box(_express_root, Vector3(1.6, 8.5, 1.6), base + Vector3(0.0, 4.25, 0.0), gold, false)
	_add_mesh_box(_express_root, Vector3(5.2, 0.7, 0.7), base + Vector3(0.0, 8.2, 0.0), gold, false)
	var beacon := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.2
	beacon.mesh = sph
	beacon.position = base + Vector3(0.0, 9.4, 0.0)
	beacon.material_override = gold
	_express_root.add_child(beacon)


func _construct_stunt_ramps() -> void:
	if _stunt_root.get_child_count() > 0:
		return
	var ramp_mat := _mat(Color(0.96, 0.34, 0.66), 0.45, 0.1, Color(0.96, 0.34, 0.66), 0.35)
	# 4 Stunt launch ramps + floating golden rings on the 4 outer avenues
	var stunts: Array[Dictionary] = [
		{"ramp_pos": Vector3(-174.0, 0.0, -136.0), "yaw": -PI * 0.5, "ring_pos": Vector3(-156.0, 4.8, -136.0)},
		{"ramp_pos": Vector3(174.0, 0.0, 136.0),   "yaw": PI * 0.5,  "ring_pos": Vector3(156.0, 4.8, 136.0)},
		{"ramp_pos": Vector3(-232.0, 0.0, 102.0),  "yaw": 0.0,       "ring_pos": Vector3(-232.0, 4.8, 84.0)},
		{"ramp_pos": Vector3(232.0, 0.0, -102.0),  "yaw": PI,        "ring_pos": Vector3(232.0, 4.8, -84.0)},
	]
	for idx in range(stunts.size()):
		var st: Dictionary = stunts[idx]
		_add_ramp_wedge(_stunt_root, 6.2, 11.5, 3.0, st["ramp_pos"], float(st["yaw"]), ramp_mat)
		var ring := DriveThruZone.new()
		ring.position = st["ring_pos"]
		ring.rotation.y = float(st["yaw"])
		_stunt_root.add_child(ring)
		ring.setup({
			"type": "stunt_ring",
			"id": "stunt_%d" % idx,
			"title": "+$35 STUNT!",
			"color": Color(1.0, 0.84, 0.16),
			"size": Vector3(6.8, 6.8, 3.5),
			"cooldown": 2.0,
			"has_arch": false,
			"has_beacon": false,
		})
		ring.triggered.connect(func(z: DriveThruZone, c: CarController) -> void: zone_triggered.emit(z, c))


func _add_ramp_curbs(
	parent: Node3D,
	width: float,
	length: float,
	height: float,
	pos: Vector3,
	yaw: float,
	mat: Material
) -> void:
	var slope_len: float = sqrt(length * length + height * height)
	var pitch: float = atan2(height, length)
	var holder := Node3D.new()
	holder.position = pos + Vector3(0.0, height * 0.5, 0.0)
	holder.rotation.y = yaw
	parent.add_child(holder)

	for sx in [-1.0, 1.0]:
		var curb := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.45, 0.55, slope_len)
		curb.mesh = bm
		curb.position = Vector3(sx * (width * 0.5 - 0.22), 0.22, 0.0)
		curb.rotation.x = pitch
		curb.material_override = mat
		holder.add_child(curb)

	# Sloped center guide stripe
	var stripe := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(0.32, 0.04, slope_len * 0.88)
	stripe.mesh = sbm
	stripe.position = Vector3(0.0, 0.04, 0.0)
	stripe.rotation.x = pitch
	stripe.material_override = _line_mat
	stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(stripe)


func _add_ramp_wedge(
	parent: Node3D,
	width: float,
	length: float,
	height: float,
	pos: Vector3,
	yaw: float,
	mat: Material
) -> void:
	# Wedge rises cleanly from +Z (y=0) to -Z (y=height) in local space
	var hw: float = width * 0.5
	var hl: float = length * 0.5
	var verts := PackedVector3Array([
		Vector3(-hw, 0.0, hl),      # 0: bottom front-left (low entry)
		Vector3(hw, 0.0, hl),       # 1: bottom front-right
		Vector3(-hw, 0.0, -hl),     # 2: bottom back-left
		Vector3(hw, 0.0, -hl),      # 3: bottom back-right
		Vector3(-hw, height, -hl),  # 4: top back-left (high exit)
		Vector3(hw, height, -hl),   # 5: top back-right
	])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Godot front faces are clockwise -> outward normal is (c - a).cross(b - a)
	var add_tri := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		var n: Vector3 = (c - a).cross(b - a).normalized()
		st.set_normal(n)
		st.add_vertex(a)
		st.set_normal(n)
		st.add_vertex(b)
		st.set_normal(n)
		st.add_vertex(c)

	# Slope top face (outward +Y/+Z)
	add_tri.call(verts[0], verts[4], verts[5])
	add_tri.call(verts[0], verts[5], verts[1])
	# Back vertical face (outward -Z)
	add_tri.call(verts[2], verts[3], verts[5])
	add_tri.call(verts[2], verts[5], verts[4])
	# Left side (outward -X)
	add_tri.call(verts[0], verts[2], verts[4])
	# Right side (outward +X)
	add_tri.call(verts[1], verts[5], verts[3])
	# Bottom (outward -Y)
	add_tri.call(verts[0], verts[1], verts[3])
	add_tri.call(verts[0], verts[3], verts[2])

	var mesh: ArrayMesh = st.commit()

	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = yaw
	parent.add_child(body)

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)

	var col := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = verts
	col.shape = shape
	body.add_child(col)


func _build_mini_car_preview(cfg: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3(0.68, 0.68, 0.68)
	var bmat := _mat(cfg["color"], 0.35, 0.15)
	var amat := _mat(cfg["accent"], 0.3, 0.2)
	var csize: Vector3 = cfg["chassis_size"]
	var cab: Vector3 = cfg["cabin_size"]
	var coff: Vector3 = cfg["cabin_offset"]
	_add_mesh_box(root, csize, Vector3(0.0, csize.y * 0.5 + 0.35, 0.0), bmat, false)
	_add_mesh_box(root, cab, coff + Vector3(0.0, 0.35, 0.0), bmat, false)
	_add_mesh_box(root, Vector3(csize.x * 0.4, 0.12, csize.z * 0.9), Vector3(0.0, csize.y + 0.38, 0.0), amat, false)
	return root


func _spawn_zone(params: Dictionary, pos: Vector3, yaw: float = 0.0) -> DriveThruZone:
	var dz := DriveThruZone.new()
	dz.position = pos
	dz.rotation.y = yaw
	add_child(dz)
	dz.setup(params)
	dz.triggered.connect(func(z: DriveThruZone, c: CarController) -> void: zone_triggered.emit(z, c))
	return dz


func _add_tree(_parent: Node3D, pos: Vector3, scale_f: float) -> void:
	var s := Basis.IDENTITY.scaled(Vector3.ONE * scale_f)
	_tree_trunk_xforms.append(Transform3D(s, pos + Vector3(0.0, 0.95 * scale_f, 0.0)))
	var mat_idx: int = _rng.randi() % _leaf_mats.size()
	_tree_crown_xforms[mat_idx].append(Transform3D(s, pos + Vector3(0.0, 3.1 * scale_f, 0.0)))


func _finalize_batched_multimeshes() -> void:
	# Batches ~1,100 road lines, crosswalks, trees, and hills into just 7 draw calls for WebGL2!
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.32, 0.03, 4.2)
	_spawn_multimesh(dash_mesh, _line_mat, _dash_xforms, false)

	var cw_mesh := BoxMesh.new()
	cw_mesh.size = Vector3(0.9, 0.03, 2.2)
	_spawn_multimesh(cw_mesh, _mat(Color(0.86, 0.88, 0.92), 0.80), _crosswalk_xforms, false)

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.32
	trunk_mesh.height = 1.9
	trunk_mesh.radial_segments = 6
	_spawn_multimesh(trunk_mesh, _trunk_mat, _tree_trunk_xforms, false)

	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.15
	crown_mesh.bottom_radius = 1.65
	crown_mesh.height = 3.2
	crown_mesh.radial_segments = 7
	for idx in range(_leaf_mats.size()):
		_spawn_multimesh(crown_mesh, _leaf_mats[idx], _tree_crown_xforms[idx], true)

	var hill_mesh := CylinderMesh.new()
	hill_mesh.top_radius = 0.28
	hill_mesh.bottom_radius = 1.0
	hill_mesh.height = 1.0
	hill_mesh.radial_segments = 7
	_spawn_multimesh(hill_mesh, _mat(Color(0.22, 0.46, 0.26), 0.94), _hill_xforms, false)
	_spawn_multimesh(hill_mesh, _mat(Color(0.88, 0.92, 0.96), 0.88), _hill_cap_xforms, false)

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.10
	pole_mesh.bottom_radius = 0.14
	pole_mesh.height = 5.0
	pole_mesh.radial_segments = 6
	_spawn_multimesh(pole_mesh, _mat(Color(0.24, 0.27, 0.32), 0.75), _lamp_pole_xforms, false)

	var lamp_mesh := BoxMesh.new()
	lamp_mesh.size = Vector3(0.55, 0.32, 0.55)
	_spawn_multimesh(lamp_mesh, _mat(Color(1.0, 0.95, 0.78), 0.3, 0.0, Color(1.0, 0.92, 0.68), 0.9), _lamp_head_xforms, false)


func _spawn_multimesh(mesh: Mesh, mat: Material, xforms: Array, cast_shadows: bool) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if not cast_shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _add_static_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, surface_type: String = "asphalt") -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = pos
	sb.set_meta("surface", surface_type)
	parent.add_child(sb)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)

	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	return sb


func _add_mesh_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, cast_shadow_flag: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	if not cast_shadow_flag:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _mat(
	col: Color,
	roughness: float = 0.7,
	metallic: float = 0.0,
	em_col: Color = Color.BLACK,
	em_energy: float = 0.0
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	if em_energy > 0.0:
		m.emission_enabled = true
		m.emission = em_col
		m.emission_energy_multiplier = em_energy
	return m
